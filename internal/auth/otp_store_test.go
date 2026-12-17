package auth

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

var otpStoreTestDSN string

func otpStoreTestDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if otpStoreTestDSN == "" {
		otpStoreTestDSN = os.Getenv("DATABASE_TEST_URL")
		if otpStoreTestDSN == "" {
			otpStoreTestDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_auth_test?sslmode=disable"
		}
	}
	ctx := context.Background()
	adminDSN := strings.Replace(otpStoreTestDSN, "/scoutship_auth_test?", "/postgres?", 1)
	adminPool, err := pgxpool.New(ctx, adminDSN)
	if err != nil {
		t.Skipf("cannot connect to admin database: %v", err)
	}

	_, _ = adminPool.Exec(ctx, `
		SELECT pg_terminate_backend(pid)
		FROM pg_stat_activity
		WHERE datname = 'scoutship_auth_test' AND pid <> pg_backend_pid()
	`)
	_, _ = adminPool.Exec(ctx, "DROP DATABASE IF EXISTS scoutship_auth_test")
	if _, err := adminPool.Exec(ctx, "CREATE DATABASE scoutship_auth_test"); err != nil {
		adminPool.Close()
		t.Fatalf("creating test database: %v", err)
	}
	adminPool.Close()

	pool, err := pgxpool.New(ctx, otpStoreTestDSN)
	if err != nil {
		t.Skipf("test database unavailable (%s): %v", otpStoreTestDSN, err)
	}
	t.Cleanup(func() { pool.Close() })

	// Apply migration 0023.
	_, _ = pool.Exec(ctx, `DROP TABLE IF EXISTS otp_codes`)
	migrationDir := filepath.Join(moduleRoot(), "internal", "db", "migrations")
	loadMigration(t, pool, filepath.Join(migrationDir, "0023_email_otp.up.sql"))

	return pool
}

func moduleRoot() string {
	dir, err := os.Getwd()
	if err != nil {
		panic(err)
	}
	for {
		if _, err := os.Stat(filepath.Join(dir, "go.mod")); err == nil {
			return dir
		}
		parent := filepath.Dir(dir)
		if parent == dir {
			return dir
		}
		dir = parent
	}
}

func loadMigration(t *testing.T, pool *pgxpool.Pool, path string) {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("reading migration %s: %v", path, err)
	}
	content := string(data)
	downMarker := "-- +goose Down"
	if idx := strings.Index(content, downMarker); idx >= 0 {
		content = content[:idx]
	}
	content = strings.Replace(content, "-- +goose Up", "", 1)
	var cleaned strings.Builder
	for _, line := range strings.Split(content, "\n") {
		trimmed := strings.TrimSpace(line)
		if strings.HasPrefix(trimmed, "--") {
			continue
		}
		cleaned.WriteString(line)
		cleaned.WriteString("\n")
	}
	content = cleaned.String()
	for _, stmt := range strings.Split(content, ";") {
		stmt = strings.TrimSpace(stmt)
		if stmt == "" {
			continue
		}
		if _, err := pool.Exec(context.Background(), stmt); err != nil {
			display := stmt
			if len(display) > 80 {
				display = display[:80]
			}
			t.Fatalf("executing migration %s statement %q: %v", path, display, err)
		}
	}
}

func TestOTPStoreCreateConsume(t *testing.T) {
	pool := otpStoreTestDB(t)
	ctx := context.Background()
	store := NewOTPStore(pool)

	email := "otp-store-test@example.test"
	code := "9K4JV2"
	hash, err := HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}

	expiresAt := time.Now().Add(OTPExpiry)
	id, err := store.Create(ctx, email, hash, expiresAt)
	if err != nil {
		t.Fatalf("Create: %v", err)
	}
	if id == 0 {
		t.Fatal("Create returned id 0")
	}

	ok, err := store.Consume(ctx, email, code)
	if err != nil {
		t.Fatalf("Consume: %v", err)
	}
	if !ok {
		t.Fatal("Consume should return true for valid code")
	}

	// Code should now be used — Consume again returns false.
	ok, _ = store.Consume(ctx, email, code)
	if ok {
		t.Fatal("Consume should return false for already-used code")
	}
}

func TestOTPStoreExpiredCode(t *testing.T) {
	pool := otpStoreTestDB(t)
	ctx := context.Background()
	store := NewOTPStore(pool)

	email := "otp-expired-test@example.test"
	code := "A3B7C1"
	hash, err := HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}

	// Expired code.
	expiresAt := time.Now().Add(-OTPExpiry)
	_, err = store.Create(ctx, email, hash, expiresAt)
	if err != nil {
		t.Fatalf("Create: %v", err)
	}

	ok, err := store.Consume(ctx, email, code)
	if err != nil {
		t.Fatalf("Consume: %v", err)
	}
	if ok {
		t.Fatal("Consume should return false for expired code")
	}
}

func TestOTPStoreWrongCode(t *testing.T) {
	pool := otpStoreTestDB(t)
	ctx := context.Background()
	store := NewOTPStore(pool)

	email := "otp-wrong-test@example.test"
	code := "9K4JV2"
	hash, err := HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}

	expiresAt := time.Now().Add(OTPExpiry)
	if _, err := store.Create(ctx, email, hash, expiresAt); err != nil {
		t.Fatalf("Create: %v", err)
	}

	ok, err := store.Consume(ctx, email, "000000")
	if err != nil {
		t.Fatalf("Consume: %v", err)
	}
	if ok {
		t.Fatal("Consume should return false for wrong code")
	}
}

func TestOTPStoreLockout(t *testing.T) {
	pool := otpStoreTestDB(t)
	ctx := context.Background()
	store := NewOTPStore(pool)

	email := "otp-lockout-test@example.test"
	code := "K9M2N8"
	hash, err := HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}

	expiresAt := time.Now().Add(OTPExpiry)
	if _, err := store.Create(ctx, email, hash, expiresAt); err != nil {
		t.Fatalf("Create: %v", err)
	}

	// Fail OTPMaxAttempts times.
	for i := 0; i < OTPMaxAttempts; i++ {
		if err := store.MarkAttempt(ctx, email); err != nil {
			t.Fatalf("MarkAttempt: %v", err)
		}
	}

	locked, err := store.IsLocked(ctx, email)
	if err != nil {
		t.Fatalf("IsLocked: %v", err)
	}
	if !locked {
		t.Fatal("email should be locked after max attempts")
	}

	remaining, err := store.LockoutRemaining(ctx, email)
	if err != nil {
		t.Fatalf("LockoutRemaining: %v", err)
	}
	if remaining <= 0 {
		t.Fatal("lockout remaining should be positive")
	}
}

func TestOTPStoreCleanupExpired(t *testing.T) {
	pool := otpStoreTestDB(t)
	ctx := context.Background()
	store := NewOTPStore(pool)

	email := "otp-cleanup-test@example.test"
	hash, err := HashCode("9K4JV2")
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}

	// Insert an expired code.
	expiredAt := time.Now().Add(-time.Hour)
	if _, err := store.Create(ctx, email, hash, expiredAt); err != nil {
		t.Fatalf("Create: %v", err)
	}

	if err := store.CleanupExpired(ctx); err != nil {
		t.Fatalf("CleanupExpired: %v", err)
	}

	// Verify it's gone.
	var count int
	pool.QueryRow(ctx, `SELECT count(*) FROM otp_codes WHERE email = $1`, email).Scan(&count)
	if count != 0 {
		t.Fatalf("after cleanup, expected 0 rows, got %d", count)
	}
}
