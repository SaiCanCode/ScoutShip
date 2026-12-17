package auth

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

// OTPStore is the database-backed store for OTP codes.
type OTPStore struct {
	pool *pgxpool.Pool
}

// NewOTPStore creates an OTPStore backed by the given connection pool.
func NewOTPStore(pool *pgxpool.Pool) *OTPStore {
	return &OTPStore{pool: pool}
}

// Create inserts a new OTP code for the given email. Any existing unused
// unexpired codes for the same email are not invalidated here — Consume
// checks expiry and used_at, so stale codes are simply ignored.
func (s *OTPStore) Create(ctx context.Context, email, codeHash string, expiresAt time.Time) (int64, error) {
	var id int64
	err := s.pool.QueryRow(ctx, `
		INSERT INTO otp_codes (email, code_hash, expires_at)
		VALUES ($1, $2, $3)
		RETURNING id
	`, email, codeHash, expiresAt).Scan(&id)
	if err != nil {
		return 0, fmt.Errorf("create otp code: %w", err)
	}
	return id, nil
}

// Consume looks up an unused, unexpired code for the email and verifies the
// plaintext code against its hash. On success the code is marked used.
// Returns false if no matching code exists (missing, expired, or already
// used).
func (s *OTPStore) Consume(ctx context.Context, email, code string) (bool, error) {
	row := s.pool.QueryRow(ctx, `
		SELECT id, code_hash, used_at, expires_at
		FROM otp_codes
		WHERE email = $1
		  AND used_at IS NULL
		  AND expires_at > now()
		ORDER BY created_at DESC
		LIMIT 1
	`, email)

	var id int64
	var codeHash string
	var usedAt *time.Time
	var expiresAt time.Time
	if err := row.Scan(&id, &codeHash, &usedAt, &expiresAt); err != nil {
		return false, nil // no matching code — treat as invalid, not an error
	}

	if !CompareCode(code, codeHash) {
		return false, nil
	}

	if _, err := s.pool.Exec(ctx, `
		UPDATE otp_codes SET used_at = now() WHERE id = $1
	`, id); err != nil {
		return false, fmt.Errorf("mark otp used: %w", err)
	}
	return true, nil
}

// MarkAttempt increments the failed-attempt counter for the given email.
// When attempts reach OTPMaxAttempts, sets locked_until to now()+OTPLockout.
func (s *OTPStore) MarkAttempt(ctx context.Context, email string) error {
	_, err := s.pool.Exec(ctx, `
		UPDATE otp_codes
		SET attempts = attempts + 1,
		    locked_until = CASE
			WHEN attempts + 1 >= $2 THEN now() + $3 * interval '1 hour'
			ELSE locked_until
		END
		WHERE id = (
			SELECT id FROM otp_codes
			WHERE email = $1
			ORDER BY created_at DESC
			LIMIT 1
		)
	`, email, OTPMaxAttempts, OTPLockout.Hours())
	if err != nil {
		return fmt.Errorf("mark otp attempt: %w", err)
	}
	return nil
}

// IsLocked returns true if the given email currently has a locked OTP code
// (attempts >= max and locked_until in the future).
func (s *OTPStore) IsLocked(ctx context.Context, email string) (bool, error) {
	var locked bool
	err := s.pool.QueryRow(ctx, `
		SELECT EXISTS (
			SELECT 1 FROM otp_codes
			WHERE email = $1
			  AND attempts >= $2
			  AND locked_until > now()
		)
	`, email, OTPMaxAttempts).Scan(&locked)
	if err != nil {
		return false, fmt.Errorf("check otp lock: %w", err)
	}
	return locked, nil
}

// CleanupExpired deletes all expired OTP codes. Safe to call on every
// send-code request; the table stays small.
func (s *OTPStore) CleanupExpired(ctx context.Context) error {
	_, err := s.pool.Exec(ctx, `
		DELETE FROM otp_codes WHERE expires_at < now()
	`)
	if err != nil {
		return fmt.Errorf("cleanup expired otp codes: %w", err)
	}
	return nil
}

// LockoutRemaining returns how long until the lockout for the given email
// expires, or 0 if not locked.
func (s *OTPStore) LockoutRemaining(ctx context.Context, email string) (time.Duration, error) {
	var until *time.Time
	err := s.pool.QueryRow(ctx, `
		SELECT locked_until FROM otp_codes
		WHERE email = $1
		  AND attempts >= $2
		  AND locked_until > now()
		ORDER BY created_at DESC
		LIMIT 1
	`, email, OTPMaxAttempts).Scan(&until)
	if err != nil {
		return 0, nil // not locked
	}
	return time.Until(*until), nil
}
