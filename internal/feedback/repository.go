// Package feedback handles user-submitted feedback messages.
package feedback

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

// Create inserts a feedback message and returns its id.
func (r *Repository) Create(ctx context.Context, userID int64, message string) (int64, error) {
	const q = `
		INSERT INTO feedback (user_id, message)
		VALUES ($1, $2)
		RETURNING id
	`
	var id int64
	err := r.pool.QueryRow(ctx, q, userID, message).Scan(&id)
	return id, err
}

// List returns feedback rows newest first, limited to n.
func (r *Repository) List(ctx context.Context, limit int) ([]Feedback, error) {
	const q = `
		SELECT id, user_id, message, created_at
		FROM feedback
		ORDER BY created_at DESC
		LIMIT $1
	`
	rows, err := r.pool.Query(ctx, q, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var out []Feedback
	for rows.Next() {
		var f Feedback
		if err := rows.Scan(&f.ID, &f.UserID, &f.Message, &f.CreatedAt); err != nil {
			return nil, err
		}
		out = append(out, f)
	}
	return out, rows.Err()
}

var ErrNotFound = &notFoundError{}

type notFoundError struct{}

func (e *notFoundError) Error() string { return "feedback not found" }
