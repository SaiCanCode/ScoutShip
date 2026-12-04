package postings

import (
	"context"

	"github.com/jackc/pgx/v5/pgxpool"
)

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
			 posted_at, review_status)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
		ON CONFLICT (fingerprint) DO NOTHING
		RETURNING id
	`
	var id int64
	err := r.pool.QueryRow(ctx, q,
		p.SourceID, p.ExternalRef, p.Fingerprint, p.Title, p.CompanyName,
		p.Location, p.LocationType, p.SkillTags, p.Description, p.Deadline,
		p.PostedAt, p.ReviewStatus,
	).Scan(&id)
	return id, err
}

func (r *Repository) Search(ctx context.Context, roleQuery, locationQuery string, skillTags []string) ([]Posting, error) {
	const q = `
		SELECT id, source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline,
		       posted_at, review_status, scam_flag_count, created_at
		FROM postings
		WHERE review_status IN ('auto_approved','approved')
		  AND ($1 = '' OR title ILIKE '%' || $1 || '%')
		  AND ($2 = '' OR location ILIKE '%' || $2 || '%')
		  AND (cardinality($3::text[]) = 0 OR skill_tags && $3)
		ORDER BY posted_at DESC NULLS LAST
		LIMIT 100
	`
	rows, err := r.pool.Query(ctx, q, roleQuery, locationQuery, skillTags)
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
		); err != nil {
			return nil, err
		}
		out = append(out, p)
	}
	return out, rows.Err()
}
