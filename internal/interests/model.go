// Package interests persists a user's selected opportunity interests
// (types and fields) on the users table. Mirrors the postings/submissions
// package structure: one model.go plus one repository.go.
package interests

import "time"

// UserInterests is a read-only snapshot of a caller's stored interests.
type UserInterests struct {
	ID             int64
	Email          string
	Role           string
	CanRepost      bool
	InterestedTypes []string
	InterestedFields []string
	UpdatedAt      time.Time
}
