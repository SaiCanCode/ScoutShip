// Package feedback handles user-submitted feedback messages.
// Mirrors the postings/submissions package structure.
package feedback

import "time"

// Feedback is one user-submitted message.
type Feedback struct {
	ID        int64
	UserID    int64
	Message   string
	CreatedAt time.Time
}
