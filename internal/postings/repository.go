package postings

import (
	"context"
	"encoding/base64"
	"errors"
	"strings"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// ErrNotFound is returned when a posting id doesn't exist (e.g.
// MarkReposted on a stale/invalid id) so handlers can return 404.
var ErrNotFound = errors.New("posting not found")

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// Upsert inserts a posting or silently no-ops if the fingerprint already
// exists (ON CONFLICT DO NOTHING) â€” this is the dedup boundary discussed
// earlier: multiple sources can surface the same job, only the first
// write wins.
func (r *Repository) Upsert(ctx context.Context, p Posting) (int64, error) {
	const q = `
		INSERT INTO postings
			(source_id, external_ref, fingerprint, title, company_name,
			 location, location_type, skill_tags, description, deadline,
			 posted_at, review_status, field, opportunity_type)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14)
		ON CONFLICT (fingerprint) DO NOTHING
		RETURNING id
	`
	var id int64
	err := r.pool.QueryRow(ctx, q,
		p.SourceID, p.ExternalRef, p.Fingerprint, p.Title, p.CompanyName,
		p.Location, p.LocationType, p.SkillTags, p.Description, p.Deadline,
		p.PostedAt, p.ReviewStatus, p.Field, p.OpportunityType,
	).Scan(&id)
	return id, err
}

// SearchOptions carries the optional, orthogonal filters for GET /postings.
// Empty strings mean "not specified"; zero limit means use the default.
type SearchOptions struct {
	Type   string // exact match on opportunity_type
	Field  string // exact match on field
	Limit  int    // 0 → default (20), capped at 100
	Cursor string // base64 of "created_at|id" for keyset pagination
}

// decodeCursor splits a base64 cursor into its created_at and id parts.
// Returns empty strings for an invalid or missing cursor.
func decodeCursor(cursor string) (createdAt, id string) {
	if cursor == "" {
		return "", ""
	}
	raw, err := base64.StdEncoding.DecodeString(cursor)
	if err != nil {
		return "", ""
	}
	parts := strings.SplitN(string(raw), "|", 2)
	if len(parts) != 2 {
		return "", ""
	}
	return parts[0], parts[1]
}

func (r *Repository) Search(ctx context.Context, roleQuery, locationQuery string, skillTags []string, opts SearchOptions) ([]Posting, error) {
	limit := opts.Limit
	if limit <= 0 {
		limit = 20
	}
	if limit > 100 {
		limit = 100
	}

	// nil skillTags is sent as NULL by pgx, which breaks cardinality(NULL) = 0.
	// Normalise to an empty slice so pgx sends '{}' instead.
	if skillTags == nil {
		skillTags = []string{}
	}

	cursorCreatedAt, cursorID := decodeCursor(opts.Cursor)

	const q = `
		SELECT id, source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline,
		       posted_at, review_status, scam_flag_count, created_at,
		       field, opportunity_type
		FROM postings
		WHERE review_status IN ('auto_approved','approved')
		  AND ($1 = '' OR title ILIKE '%' || $1 || '%')
		  AND ($2 = '' OR location ILIKE '%' || $2 || '%')
		  AND (cardinality($3::text[]) = 0 OR skill_tags && $3)
		  AND ($4 = '' OR opportunity_type = $4)
		  AND ($5 = '' OR field = $5)
		  AND ($6 = '' OR (created_at, id) < (NULLIF($6, '')::timestamptz, NULLIF($7, '')::bigint))
		ORDER BY created_at DESC, id DESC
		LIMIT $8
	`
	rows, err := r.pool.Query(ctx, q,
		roleQuery, locationQuery, skillTags,
		opts.Type, opts.Field,
		cursorCreatedAt, cursorID,
		limit,
	)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []Posting
	for rows.Next() {
		var p Posting
		if err := rows.Scan(
			&p.ID, &p.SourceID, &p.ExternalRef, &p.Fingerprint, &p.Title,
			&p.CompanyName, &p.Location, &p.LocationType, &p.SkillTags,
			&p.Description, &p.Deadline, &p.PostedAt, &p.ReviewStatus,
			&p.ScamFlagCount, &p.CreatedAt,
			&p.Field, &p.OpportunityType,
		); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}

// MarkReposted stamps who bumped a posting back into circulation and
// when. Following Upsert's pattern: returns the underlying DB error
// and lets the handler decide what the client sees. A nonexistent
// posting id yields RowsAffected == 0 with no error — the handler
// maps that to 404.
func (r *Repository) MarkReposted(ctx context.Context, postingID, userID int64) error {
	const q = `
		UPDATE postings
		SET reposted_by = $1, reposted_at = now()
		WHERE id = $2
	`
	tag, err := r.pool.Exec(ctx, q, userID, postingID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

// FindByID fetches one posting by id (any review status). The repost
// handler uses it to distinguish "posting doesn't exist" from "not
// repostable" — stamping a rejected posting would leak it back into
// circulation.
func (r *Repository) FindByID(ctx context.Context, id int64) (*Posting, error) {
	const q = `
		SELECT id, source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline,
		       posted_at, review_status, scam_flag_count, created_at,
		       field, opportunity_type
		FROM postings
		WHERE id = $1
	`
	var p Posting
	err := r.pool.QueryRow(ctx, q, id).Scan(
		&p.ID, &p.SourceID, &p.ExternalRef, &p.Fingerprint, &p.Title,
		&p.CompanyName, &p.Location, &p.LocationType, &p.SkillTags,
		&p.Description, &p.Deadline, &p.PostedAt, &p.ReviewStatus,
		&p.ScamFlagCount, &p.CreatedAt,
		&p.Field, &p.OpportunityType,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return &p, nil
}

// FindByFingerprint looks up a posting by its dedup fingerprint.
// Used by approve: Upsert's ON CONFLICT DO NOTHING returns no id when
// the fingerprint already exists, so the caller pre-checks to learn
// which existing row "won".
func (r *Repository) FindByFingerprint(ctx context.Context, fingerprint string) (*Posting, error) {
	const q = `
		SELECT id, source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline,
		       posted_at, review_status, scam_flag_count, created_at,
		       field, opportunity_type
		FROM postings
		WHERE fingerprint = $1
	`
	var p Posting
	err := r.pool.QueryRow(ctx, q, fingerprint).Scan(
		&p.ID, &p.SourceID, &p.ExternalRef, &p.Fingerprint, &p.Title,
		&p.CompanyName, &p.Location, &p.LocationType, &p.SkillTags,
		&p.Description, &p.Deadline, &p.PostedAt, &p.ReviewStatus,
		&p.ScamFlagCount, &p.CreatedAt,
		&p.Field, &p.OpportunityType,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return &p, nil
}

// CrowdSubmissionSourceID resolves the singleton sources row of type
// 'crowd_submission', creating it on first use so approve works on a
// freshly migrated database without a manual seed step. Idempotent:
// two concurrent first-approvals can race the insert; ON CONFLICT
// makes the loser re-read the winner's row.
func (r *Repository) CrowdSubmissionSourceID(ctx context.Context) (int64, error) {
	const sourceName = "Crowd submissions"
	const q = `
		INSERT INTO sources (name, source_type, is_active)
		VALUES ($1, $2, TRUE)
		ON CONFLICT DO NOTHING
		RETURNING id
	`
	var id int64
	err := r.pool.QueryRow(ctx, q, sourceName, SourceTypeCrowdSubmission).Scan(&id)
	if errors.Is(err, pgx.ErrNoRows) {
		// Row already existed (conflict path) — fetch it.
		err = r.pool.QueryRow(ctx,
			`SELECT id FROM sources WHERE source_type = $1 ORDER BY id LIMIT 1`,
			SourceTypeCrowdSubmission,
		).Scan(&id)
	}
	return id, err
}

// ForInterests returns approved postings matching ANY of the user's
// selected fields OR ANY of their selected types — broad, not narrow.
// A user interested in "Mobile Development" + "Internship" should see
// mobile internships AND other mobile roles AND other internships, not
// only the intersection of both.
//
// If both fields and types are empty (a user skipped onboarding), this
// falls back to the general feed rather than returning nothing — an
// empty personalization input degrades to "show everything," not
// "show nothing."
func (r *Repository) ForInterests(ctx context.Context, fields, types []string, limit int) ([]Posting, error) {
	if len(fields) == 0 && len(types) == 0 {
		// Empty personalization degrades to the general feed. Pass an
		// empty (non-nil) slice so the cardinality check in Search
		// matches everything.
		return r.Search(ctx, "", "", []string{}, SearchOptions{})
	}

	const q = `
		SELECT id, source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline,
		       posted_at, review_status, scam_flag_count, created_at,
		       field, opportunity_type
		FROM postings
		WHERE review_status IN ('auto_approved','approved')
		  AND (field = ANY($1) OR opportunity_type = ANY($2))
		ORDER BY posted_at DESC NULLS LAST
		LIMIT $3
	`
	rows, err := r.pool.Query(ctx, q, fields, types, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []Posting
	for rows.Next() {
		var p Posting
		if err := rows.Scan(
			&p.ID, &p.SourceID, &p.ExternalRef, &p.Fingerprint, &p.Title,
			&p.CompanyName, &p.Location, &p.LocationType, &p.SkillTags,
			&p.Description, &p.Deadline, &p.PostedAt, &p.ReviewStatus,
			&p.ScamFlagCount, &p.CreatedAt,
			&p.Field, &p.OpportunityType,
		); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}
