package alerts

import (
	"context"
	"fmt"
	"time"

	"github.com/SaiCanCode/scoutship/internal/taxonomy"
	"github.com/jackc/pgx/v5/pgxpool"
)

// MaxSendAttempts is the dead-letter threshold. Once a row has failed this
// many times it leaves the due queue, so one bad address cannot block every
// alert behind it. The row is kept (not deleted) so the failure is visible.
const MaxSendAttempts = 5

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// EnqueueMatches finds postings created since each saved search was last
// checked that match it, and writes one row per match into pending_alerts.
// This runs after a scrape cycle completes, not inside it, so scraping and
// alerting stay independently retryable.
//
// `since` is the moment the scrape began, captured by the caller before the
// fetch. It becomes the new matching watermark. Using the job start rather
// than the time of the update means a posting inserted while the scrape was
// running is not skipped: its created_at is after `since`, so the next run
// still sees it. The unique constraint makes that overlap harmless.
func (r *Repository) EnqueueMatches(ctx context.Context, since time.Time) (int64, error) {
	// A saved search matches a posting when every criterion the person set
	// is satisfied:
	//   - field and opportunity_type are exact taxonomy matches;
	//   - role_query and location_query are case-insensitive substring
	//     matches on the title and location;
	//   - skill_tags overlap when set.
	// A NULL or empty criterion means "any".
	//
	// Three properties matter here:
	//
	//  1. Dedupe. pending_alerts has UNIQUE (saved_search_id, posting_id)
	//     (migration 0021), so ON CONFLICT DO NOTHING has a real arbiter.
	//     Without one the clause is a no-op and every scrape re-inserts
	//     every match.
	//
	//  2. Deadlines. A posting whose deadline has passed is never enqueued,
	//     and deadline_window_days narrows the window further when the
	//     person set one. Without this, a saved search would email people
	//     about roles they can no longer apply for.
	//
	//  3. The watermark is a MATCHING clock, not a delivery clock.
	//     last_alerted_at answers "what have we considered for this search?";
	//     saved_searches.last_digest_at answers "when did we last email
	//     them?". Do not conflate them: if a send fails, the matching clock
	//     has already moved, and building send logic on it would close the
	//     window permanently. sent_at on pending_alerts is the only truth
	//     about delivery.
	//
	// Paused searches are skipped entirely (paused is a frequency value, not
	// is_active = FALSE, because the Alerts screen still lists them - see
	// migration 0020). A paused search keeps its old watermark, so resuming
	// it does not silently lose the period it was off; the deadline filter
	// stops it from resurfacing stale roles.
	const q = `
		WITH due AS (
			SELECT id
			FROM saved_searches
			WHERE is_active = TRUE
			  AND COALESCE(frequency, 'daily') <> 'paused'
		),
		matched AS (
			INSERT INTO pending_alerts (saved_search_id, posting_id)
			SELECT s.id, p.id
			FROM saved_searches s
			JOIN due d ON d.id = s.id
			JOIN postings p ON
				(s.field IS NULL OR p.field = s.field)
				AND (s.opportunity_type IS NULL OR p.opportunity_type = s.opportunity_type)
				AND (s.role_query IS NULL OR s.role_query = '' OR p.title ILIKE '%' || s.role_query || '%')
				AND (s.location_query IS NULL OR s.location_query = '' OR p.location ILIKE '%' || s.location_query || '%')
				AND (s.skill_tags IS NULL OR cardinality(s.skill_tags) = 0 OR p.skill_tags && s.skill_tags)
				AND p.review_status IN ('auto_approved','approved')
				AND p.created_at > COALESCE(s.last_alerted_at, '1970-01-01'::timestamptz)
				AND (p.deadline IS NULL OR p.deadline >= now()::date)
				AND (
					s.deadline_window_days IS NULL
					OR p.deadline IS NULL
					OR p.deadline <= (now() + make_interval(days => s.deadline_window_days))::date
				)
			ON CONFLICT (saved_search_id, posting_id) DO NOTHING
			RETURNING 1
		),
		advanced AS (
			UPDATE saved_searches s
			SET last_alerted_at = $1
			FROM due d
			WHERE s.id = d.id
			RETURNING 1
		)
		SELECT (SELECT count(*) FROM matched)::bigint
	`
	var count int64
	if err := r.pool.QueryRow(ctx, q, since).Scan(&count); err != nil {
		return 0, fmt.Errorf("enqueueing matches: %w", err)
	}
	return count, nil
}

// ValidField reports whether f is a field the taxonomy recognises. It lets
// callers validate user input before it reaches the database.
func ValidField(f string) bool { return taxonomy.IsValidField(f) }

// ValidOpportunityType reports whether t is a type the taxonomy recognises.
func ValidOpportunityType(t string) bool {
	return taxonomy.IsValidOpportunityType(t)
}

// DueAlert is one row ready to be emailed.
type DueAlert struct {
	AlertID       int64
	SavedSearchID int64
	UserEmail     string
	PostingTitle  string
	CompanyName   string
	Location      string
	ExternalRef   string
}

// FetchDue returns unsent alerts whose saved search is inside its digest
// window and whose row is not backing off or dead-lettered.
//
// The digest window is what makes `frequency` real: matches accumulate all
// week, but a weekly search is only handed to dispatch once seven days have
// passed since last_digest_at. Rows are ordered by user then search so a
// digest can be grouped without re-sorting, and so logs read sequentially.
func (r *Repository) FetchDue(ctx context.Context, limit, maxAttempts int) ([]DueAlert, error) {
	const q = `
		SELECT pa.id, pa.saved_search_id, u.email, p.title,
		       COALESCE(p.company_name, ''), COALESCE(p.location, ''),
		       COALESCE(p.external_ref, '')
		FROM pending_alerts pa
		JOIN saved_searches s ON s.id = pa.saved_search_id
		JOIN users u ON u.id = s.user_id
		JOIN postings p ON p.id = pa.posting_id
		WHERE pa.sent_at IS NULL
		  AND pa.send_attempts < $2
		  AND s.is_active = TRUE
		  AND COALESCE(s.frequency, 'daily') <> 'paused'
		  AND (
				s.last_digest_at IS NULL
				OR s.last_digest_at <= now() - CASE COALESCE(s.frequency, 'daily')
					WHEN 'weekly' THEN INTERVAL '7 days'
					ELSE INTERVAL '1 day'
				END
			  )
		  AND (
				pa.last_attempt_at IS NULL
				OR pa.last_attempt_at <= now() - CASE pa.send_attempts
					WHEN 0 THEN INTERVAL '0'
					WHEN 1 THEN INTERVAL '1 minute'
					WHEN 2 THEN INTERVAL '5 minutes'
					WHEN 3 THEN INTERVAL '15 minutes'
					ELSE INTERVAL '1 hour'
				END
			  )
		ORDER BY s.user_id, s.id, pa.created_at
		LIMIT $1
	`
	rows, err := r.pool.Query(ctx, q, limit, maxAttempts)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []DueAlert
	for rows.Next() {
		var a DueAlert
		if err := rows.Scan(&a.AlertID, &a.SavedSearchID, &a.UserEmail,
			&a.PostingTitle, &a.CompanyName, &a.Location, &a.ExternalRef); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

// MarkSent records a successful delivery. Clearing last_error keeps the row
// readable after a retry succeeds.
func (r *Repository) MarkSent(ctx context.Context, alertID int64) error {
	const q = `UPDATE pending_alerts SET sent_at = now(), last_error = NULL WHERE id = $1`
	_, err := r.pool.Exec(ctx, q, alertID)
	return err
}

// MarkAttemptFailed records a failed send without marking the row sent, so
// it stays in the queue and is retried after a backoff.
func (r *Repository) MarkAttemptFailed(ctx context.Context, alertID int64, reason string) error {
	const q = `
		UPDATE pending_alerts
		SET send_attempts = send_attempts + 1,
		    last_error = $2,
		    last_attempt_at = now()
		WHERE id = $1
	`
	_, err := r.pool.Exec(ctx, q, alertID, reason)
	return err
}

// AdvanceDigests moves the send clock for the given searches, but only where
// nothing is left pending. A search with a failed row keeps its old
// last_digest_at so the next tick can retry instead of skipping the rest of
// the window; dead-lettered rows do not count as pending, so one poisoned
// address cannot freeze a digest forever.
func (r *Repository) AdvanceDigests(ctx context.Context, searchIDs []int64, maxAttempts int) error {
	if len(searchIDs) == 0 {
		return nil
	}
	const q = `
		UPDATE saved_searches s
		SET last_digest_at = now()
		WHERE s.id = ANY($1)
		  AND NOT EXISTS (
				SELECT 1
				FROM pending_alerts pa
				WHERE pa.saved_search_id = s.id
				  AND pa.sent_at IS NULL
				  AND pa.send_attempts < $2
			  )
	`
	_, err := r.pool.Exec(ctx, q, searchIDs, maxAttempts)
	return err
}
