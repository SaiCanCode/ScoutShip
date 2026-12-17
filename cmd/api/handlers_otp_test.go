package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/mail"
	"github.com/jackc/pgx/v5/pgxpool"
)

var otpHandlerTestDSN string

func otpHandlerTestDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if otpHandlerTestDSN == "" {
		otpHandlerTestDSN = os.Getenv("DATABASE_TEST_URL")
		if otpHandlerTestDSN == "" {
			otpHandlerTestDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_test?sslmode=disable"
		}
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, otpHandlerTestDSN)
	if err != nil {
		t.Skipf("test database unavailable (%s): %v", otpHandlerTestDSN, err)
	}
	t.Cleanup(func() { pool.Close() })
	return pool
}

// recordingSender captures sent emails instead of delivering them.
type recordingSender struct {
	sent []mailSend
}

type mailSend struct {
	to, subject, body string
}

func (r *recordingSender) Send(to, subject, body string) error {
	r.sent = append(r.sent, mailSend{to: to, subject: subject, body: body})
	return nil
}

func TestSendOTC(t *testing.T) {
	pool := otpHandlerTestDB(t)
	ctx := context.Background()

	// Seed a user.
	if _, err := pool.Exec(ctx, `INSERT INTO users (email, role, can_repost) VALUES ('otp-api@example.test', 'user', FALSE) ON CONFLICT DO NOTHING`); err != nil {
		t.Fatalf("seed user: %v", err)
	}

	store := auth.NewOTPStore(pool)
	sender := &recordingSender{}

	handler := handleSendOTC(pool, store, sender)

	// Valid request.
	req := httptest.NewRequest("POST", "/auth/send-code", strings.NewReader(`{"email":"otp-api@example.test"}`))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusAccepted {
		t.Fatalf("send-code: expected 202, got %d", w.Code)
	}

	// Email should have been sent (recorded).
	if len(sender.sent) != 1 {
		t.Fatalf("expected 1 email sent, got %d", len(sender.sent))
	}
	if sender.sent[0].to != "otp-api@example.test" {
		t.Fatalf("email sent to %q, want otp-api@example.test", sender.sent[0].to)
	}

	// Invalid email.
	req = httptest.NewRequest("POST", "/auth/send-code", strings.NewReader(`{"email":"not-an-email"}`))
	req.Header.Set("Content-Type", "application/json")
	w = httptest.NewRecorder()
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest {
		t.Fatalf("send-code invalid email: expected 400, got %d", w.Code)
	}

	// Missing email.
	req = httptest.NewRequest("POST", "/auth/send-code", strings.NewReader(`{}`))
	req.Header.Set("Content-Type", "application/json")
	w = httptest.NewRecorder()
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest {
		t.Fatalf("send-code missing email: expected 400, got %d", w.Code)
	}
}

func TestVerifyOTC(t *testing.T) {
	pool := otpHandlerTestDB(t)
	ctx := context.Background()

	store := auth.NewOTPStore(pool)
	authn := auth.NewAuthenticator("test-secret-key-for-testing-only")

	handler := handleVerifyOTC(pool, store, authn)
	email := "otp-verify@example.test"

	// Seed the user first.
	if _, err := pool.Exec(ctx, `INSERT INTO users (email, role, can_repost) VALUES ($1, 'user', FALSE) ON CONFLICT DO NOTHING`, email); err != nil {
		t.Fatalf("seed user: %v", err)
	}

	// Create a valid code.
	code := "1234AB"
	hash, err := auth.HashCode(code)
	if err != nil {
		t.Fatalf("HashCode: %v", err)
	}
	if _, err := store.Create(ctx, email, hash, time.Now().Add(auth.OTPExpiry)); err != nil {
		t.Fatalf("Create: %v", err)
	}

	// Valid code.
	req := httptest.NewRequest("POST", "/auth/verify-code", strings.NewReader(`{"email":"`+email+`","code":"1234AB"}`))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("verify-code: expected 200, got %d", w.Code)
	}

	// Response should contain a token.
	var resp struct {
		Token string `json:"token"`
	}
	if err := json.NewDecoder(w.Body).Decode(&resp); err != nil {
		t.Fatalf("decode response: %v", err)
	}
	if resp.Token == "" {
		t.Fatal("response should contain a token")
	}

	// Code should now be used — verify again returns 401.
	w = httptest.NewRecorder()
	req = httptest.NewRequest("POST", "/auth/verify-code", strings.NewReader(`{"email":"`+email+`","code":"1234AB"}`))
	req.Header.Set("Content-Type", "application/json")
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("verify-code reused code: expected 401, got %d", w.Code)
	}

	// Invalid code format.
	w = httptest.NewRecorder()
	req = httptest.NewRequest("POST", "/auth/verify-code", strings.NewReader(`{"email":"`+email+`","code":"bad"}`))
	req.Header.Set("Content-Type", "application/json")
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest {
		t.Fatalf("verify-code invalid format: expected 400, got %d", w.Code)
	}

	// Wrong code (valid format, wrong value).
	w = httptest.NewRecorder()
	req = httptest.NewRequest("POST", "/auth/verify-code", strings.NewReader(`{"email":"`+email+`","code":"0000AB"}`))
	req.Header.Set("Content-Type", "application/json")
	handler.ServeHTTP(w, req)
	if w.Code != http.StatusUnauthorized {
		t.Fatalf("verify-code wrong code: expected 401, got %d", w.Code)
	}
}

func TestMailNoSender(t *testing.T) {
	sender := mail.NoSender{}
	if err := sender.Send("test@example.test", "subject", "body"); err != nil {
		t.Fatalf("NoSender.Send should not error: %v", err)
	}
}
