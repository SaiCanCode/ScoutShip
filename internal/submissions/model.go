// Package submissions handles crowd submissions — the raw
// text/screenshot a user forwards before review. Mirrors the postings
// package structure (model + Repository over *pgxpool.Pool).
package submissions

import (
	"encoding/json"
	"time"
)

type Status string

const (
	// StatusPendingReview matches migration 0003's CHECK constraint
	// exactly (pending_review / approved / rejected).
	StatusPendingReview Status = "pending_review"
	StatusApproved      Status = "approved"
	StatusRejected      Status = "rejected"
)

type Submission struct {
	ID                int64
	SubmittedByUserID *int64
	RawText           string
	ImagePath         *string
	ParsedPostingID   *int64
	Status            Status
	ImagePhash        *string
	// ParsedFields holds the frozen vision.ExtractedFields JSON
	// captured at submission time (migration 0005). Null for
	// text-only submissions where Gemini never ran. json.RawMessage
	// (not map) keeps bytes verbatim — approve passes them straight
	// to the parser without re-serialization drift.
	ParsedFields json.RawMessage
	ReviewedBy   *int64
	ReviewedAt   *time.Time
	CreatedAt    time.Time
	// Note is the submitter's own note, stored separately from raw_text
	// and surfaced to reviewers alongside it (migration 0016).
	Note *string
	// SubmittedByEmail is the submitter's address, joined in from the
	// users table by ListPending. It is nil for an anonymous submission
	// and is only populated by the review-queue query — the other
	// queries do not join users.
	SubmittedByEmail *string
}
