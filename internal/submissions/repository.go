package submissions

import (
	"context"
	"errors"

	"github.com/SaiCanCode/scoutship/internal/phash"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// ErrNotFound is returned when a submission id doesn't exist, so the
// handlers can return 404 rather than a bare 500.
var ErrNotFound = errors.New("submission not found")

// ErrAlreadyReviewed means the submission exists but was not in
// pending_review state — someone reviewed it first (or it was never
// pending). Handlers map this to 409.
var ErrAlreadyReviewed = errors.New("submission already reviewed")

// Create inserts a submission and returns its id. Status is ALWAYS
// forced to pending_review regardless of what the caller passed in —
// never trust a caller-supplied status on create.
func (r *Repository) Create(ctx context.Context, s Submission) (int64, error) {
	const q = `
		INSERT INTO submissions
			(submitted_by_user_id, raw_text, image_path, parsed_fields,
			 status, image_phash, note)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
		RETURNING id
	`
	var id int64
	err := r.pool.QueryRow(ctx, q,
		s.SubmittedByUserID, s.RawText, s.ImagePath, s.ParsedFields,
		StatusPendingReview, s.ImagePhash, s.Note,
	).Scan(&id)
	return id, err
}

// FindNearDuplicate returns the first submission whose stored phash is
// within threshold Hamming distance of the given hash, or nil if none
// match. Distance is computed in Go, not SQL — Postgres has no native
// popcount over text hashes — and the migration-0002 partial index
// keeps the candidate set bounded. Candidates are checked in id ASC
// order so duplicate_of always points at the original.
func (r *Repository) FindNearDuplicate(ctx context.Context, hash string, threshold int) (*Submission, error) {
	const q = `
		SELECT id, submitted_by_user_id, raw_text, image_path,
		       parsed_fields, parsed_posting_id, status, image_phash,
		       reviewed_by, reviewed_at, created_at, note
		FROM submissions
		WHERE image_phash IS NOT NULL
		ORDER BY id ASC
	`
	rows, err := r.pool.Query(ctx, q)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var s Submission
		if err := scanSubmission(rows, &s); err != nil {
			return nil, err
		}
		if s.ImagePhash == nil {
			// Defensive: the WHERE clause filters these out already.
			continue
		}
		d, err := phash.Distance(*s.ImagePhash, hash)
		if err != nil {
			// Corrupt/unparseable stored hash: skip this candidate
			// rather than failing the whole lookup for one bad row.
			continue
		}
		if d <= threshold {
			return &s, nil
		}
	}
	return nil, rows.Err()
}

// ListPending returns submissions awaiting review, oldest first so a
// reviewer works down the backlog in submission order.
//
// The submitter's email is joined in so the review queue can show who sent
// each submission without a second round trip per card.
func (r *Repository) ListPending(ctx context.Context, limit int) ([]Submission, error) {
	const q = `
		SELECT s.id, s.submitted_by_user_id, s.raw_text, s.image_path,
		       s.parsed_fields, s.parsed_posting_id, s.status, s.image_phash,
		       s.reviewed_by, s.reviewed_at, s.created_at, s.note,
		       u.email
		FROM submissions s
		LEFT JOIN users u ON u.id = s.submitted_by_user_id
		WHERE s.status = $1
		ORDER BY s.created_at ASC
		LIMIT $2
	`
	rows, err := r.pool.Query(ctx, q, StatusPendingReview, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []Submission
	for rows.Next() {
		var s Submission
		if err := scanSubmissionInto(rows, &s, &s.SubmittedByEmail); err != nil {
			return nil, err
		}
		out = append(out, s)
	}
	return out, rows.Err()
}

// Find fetches one submission by id, any status. The approve handler
// uses it to read the frozen parsed fields before building the
// postings row.
func (r *Repository) Find(ctx context.Context, id int64) (*Submission, error) {
	const q = `
		SELECT id, submitted_by_user_id, raw_text, image_path,
		       parsed_fields, parsed_posting_id, status, image_phash,
		       reviewed_by, reviewed_at, created_at, note
		FROM submissions
		WHERE id = $1
	`
	var s Submission
	err := r.pool.QueryRow(ctx, q, id).Scan(
		&s.ID, &s.SubmittedByUserID, &s.RawText, &s.ImagePath,
		&s.ParsedFields, &s.ParsedPostingID, &s.Status, &s.ImagePhash,
		&s.ReviewedBy, &s.ReviewedAt, &s.CreatedAt, &s.Note,
	)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return &s, nil
}

// Approve flips a pending submission to approved, stamping the
// reviewer. The `AND status = 'pending_review'` guard makes double-
// approving, or approving something already rejected, a no-op that
// reports ErrAlreadyReviewed instead of silently overwriting a prior
// decision.
func (r *Repository) Approve(ctx context.Context, id, reviewerID int64) error {
	return r.review(ctx, id, reviewerID, StatusApproved)
}

// Reject mirrors Approve with status = 'rejected'.
func (r *Repository) Reject(ctx context.Context, id, reviewerID int64) error {
	return r.review(ctx, id, reviewerID, StatusRejected)
}

func (r *Repository) review(ctx context.Context, id, reviewerID int64, to Status) error {
	const q = `
		UPDATE submissions
		SET status = $1, reviewed_by = $2, reviewed_at = now()
		WHERE id = $3 AND status = 'pending_review'
	`
	tag, err := r.pool.Exec(ctx, q, to, reviewerID, id)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		// Distinguish "no such submission" (404) from "not pending
		// anymore" (409) so the handler returns the right code.
		var exists bool
		err := r.pool.QueryRow(ctx,
			`SELECT EXISTS(SELECT 1 FROM submissions WHERE id = $1)`, id,
		).Scan(&exists)
		if err != nil {
			return err
		}
		if !exists {
			return ErrNotFound
		}
		return ErrAlreadyReviewed
	}
	return nil
}

// SetParsedPostingID links a submission to the postings row created
// from it — called by the approve handler after Upsert succeeds. Also
// keeps submissions.parsed_posting_id meaningful for text-only rows
// approved without Gemini fields.
func (r *Repository) SetParsedPostingID(ctx context.Context, submissionID, postingID int64) error {
	const q = `UPDATE submissions SET parsed_posting_id = $1 WHERE id = $2`
	_, err := r.pool.Exec(ctx, q, postingID, submissionID)
	return err
}

// scanSubmission scans one row in the canonical column order shared
// by FindNearDuplicate, ListPending, and Find.
func scanSubmission(rows pgx.Rows, s *Submission) error {
	return scanSubmissionInto(rows, s)
}

// scanSubmissionInto scans the canonical submission columns and then any
// extra destinations the query appended. ListPending uses the extra slot
// for the joined submitter email, so the column order stays in one place.
func scanSubmissionInto(rows pgx.Rows, s *Submission, extra ...any) error {
	dest := []any{
		&s.ID, &s.SubmittedByUserID, &s.RawText, &s.ImagePath,
		&s.ParsedFields, &s.ParsedPostingID, &s.Status, &s.ImagePhash,
		&s.ReviewedBy, &s.ReviewedAt, &s.CreatedAt, &s.Note,
	}
	dest = append(dest, extra...)
	return rows.Scan(dest...)
}
