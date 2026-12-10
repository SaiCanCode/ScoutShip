// Package interests persists a user's selected opportunity interests
// (types and fields) on the users table.
package interests

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

type Repository struct {
	pool *pgxpool.Pool
}

func NewRepository(pool *pgxpool.Pool) *Repository {
	return &Repository{pool: pool}
}

// Get fetches the caller's interests and profile fields from the users table.
func (r *Repository) Get(ctx context.Context, userID int64) (*UserInterests, error) {
	const q = `
		SELECT id, email, role, can_repost, interested_types, interested_fields, updated_at
		FROM users
		WHERE id = $1
	`
	var i UserInterests
	err := r.pool.QueryRow(ctx, q, userID).Scan(
		&i.ID, &i.Email, &i.Role, &i.CanRepost,
		&i.InterestedTypes, &i.InterestedFields, &i.UpdatedAt,
	)
	if err == pgx.ErrNoRows {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	return &i, nil
}

// Set replaces the caller's interested_types and interested_fields.
// Both slices are validated against the taxonomy by the caller before
// this method is invoked; the SQL CHECK constraint is the backstop.
func (r *Repository) Set(ctx context.Context, userID int64, types_, fields []string) error {
	const q = `
		UPDATE users
		SET interested_types = $1, interested_fields = $2, updated_at = now()
		WHERE id = $3
	`
	tag, err := r.pool.Exec(ctx, q, types_, fields, userID)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

var ErrNotFound = &notFoundError{}

type notFoundError struct{}

func (e *notFoundError) Error() string { return "interests not found" }
