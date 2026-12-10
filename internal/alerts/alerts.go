package alerts

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5/pgxpool"
)

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// EnqueueMatches finds postings created since the given posting ID that
// match each active saved search, and writes one row per match into
// pending_alerts. This runs after a scrape cycle completes, not inside
// it â€” keeps scraping and alerting independently retryable.
func (r *Repository) EnqueueMatches(ctx context.Context) (int64, error) {
	const q = `
		INSERT INTO pending_alerts (saved_search_id, posting_id)
		SELECT s.id, p.id
		FROM saved_searches s
		JOIN postings p ON
			(s.role_query IS NULL OR s.role_query = '' OR p.title ILIKE '%' || s.role_query || '%')
			AND (s.location_query IS NULL OR s.location_query = '' OR p.location ILIKE '%' || s.location_query || '%')
			AND (s.skill_tags IS NULL OR cardinality(s.skill_tags) = 0 OR p.skill_tags && s.skill_tags)
			AND p.review_status IN ('auto_approved','approved')
			AND p.created_at > COALESCE(s.last_alerted_at, '1970-01-01'::timestamptz)
		WHERE s.is_active = TRUE
		ON CONFLICT DO NOTHING
		RETURNING 1
	`
	rows, err := r.pool.Query(ctx, q)
	if err != nil {
		return 0, fmt.Errorf("enqueueing matches: %w", err)
	}
	defer rows.Close()

	var count int64
	for rows.Next() {
		count++
	}
	return count, rows.Err()
}

// DueAlert is one row ready to be emailed.
type DueAlert struct {
	AlertID      int64
	UserEmail    string
	PostingTitle string
	CompanyName  string
	Location     string
	ExternalRef  string
}

func (r *Repository) FetchDue(ctx context.Context, limit int) ([]DueAlert, error) {
	const q = `
		SELECT pa.id, u.email, p.title, p.company_name, p.location, p.external_ref
		FROM pending_alerts pa
		JOIN saved_searches s ON s.id = pa.saved_search_id
		JOIN users u ON u.id = s.user_id
		JOIN postings p ON p.id = pa.posting_id
		WHERE pa.sent_at IS NULL
		LIMIT $1
	`
	rows, err := r.pool.Query(ctx, q, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []DueAlert
	for rows.Next() {
		var a DueAlert
		if err := rows.Scan(&a.AlertID, &a.UserEmail, &a.PostingTitle, &a.CompanyName, &a.Location, &a.ExternalRef); err != nil {
			return nil, err
		}
		out = append(out, a)
	}
	return out, rows.Err()
}

func (r *Repository) MarkSent(ctx context.Context, alertID int64) error {
	const q = `UPDATE pending_alerts SET sent_at = now() WHERE id = $1`
	_, err := r.pool.Exec(ctx, q, alertID)
	return err
}
