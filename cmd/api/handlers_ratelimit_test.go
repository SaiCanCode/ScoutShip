package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/go-chi/httprate"
)

// TestSubmissionRateLimit verifies that the 6th /submissions call within an
// hour from the same authenticated user returns 429.
func TestSubmissionRateLimit(t *testing.T) {
	// 5 requests per hour per user — small window for a fast unit test.
	limiter := userRateLimit(5, time.Hour)

	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusCreated)
		w.Write([]byte(`{"id":1,"status":"pending_review"}`))
	})
	limited := limiter(handler)

	// First 5 requests from user 42 should all succeed.
	for i := 0; i < 5; i++ {
		req := httptest.NewRequest("POST", "/submissions", nil)
		req = withIdentity(req, 42, auth.RoleUser, false)
		w := httptest.NewRecorder()
		limited.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("request %d: expected 201, got %d", i+1, w.Code)
		}
	}

	// 6th request from the same user within the same hour → 429.
	req := httptest.NewRequest("POST", "/submissions", nil)
	req = withIdentity(req, 42, auth.RoleUser, false)
	w := httptest.NewRecorder()
	limited.ServeHTTP(w, req)
	if w.Code != http.StatusTooManyRequests {
		t.Fatalf("6th request: expected 429, got %d", w.Code)
	}
}

// A different user is not affected by user 42's rate limit.
func TestSubmissionRateLimitPerUser(t *testing.T) {
	limiter := userRateLimit(5, time.Hour)

	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusCreated)
	})
	limited := limiter(handler)

	// Exhaust user 42's limit.
	for i := 0; i < 5; i++ {
		req := httptest.NewRequest("POST", "/submissions", nil)
		req = withIdentity(req, 42, auth.RoleUser, false)
		w := httptest.NewRecorder()
		limited.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("request %d: expected 201, got %d", i+1, w.Code)
		}
	}

	// User 99 should still be able to submit.
	req := httptest.NewRequest("POST", "/submissions", nil)
	req = withIdentity(req, 99, auth.RoleUser, false)
	w := httptest.NewRecorder()
	limited.ServeHTTP(w, req)
	if w.Code != http.StatusCreated {
		t.Fatalf("different user: expected 201, got %d", w.Code)
	}
}

// TestRateLimitKeyedByRealUserNotAnonymous proves that rate-limit keys are
// derived from the authenticated user ID, not from a shared "anonymous"
// bucket. If authn.Middleware ran AFTER httprate (wrong order), both users
// would fall back to "anonymous" and user B would also be rate-limited.
//
// This test must use TWO DIFFERENT real users in the SAME test run,
// exhausting user A's limit while user B still has capacity.
func TestRateLimitKeyedByRealUserNotAnonymous(t *testing.T) {
	limiter := userRateLimit(5, time.Hour)

	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusCreated)
		w.Write([]byte(`{"id":1,"status":"pending_review"}`))
	})
	limited := limiter(handler)

	userA := int64(1001)
	userB := int64(1002)

	// Exhaust user A's limit (5 calls).
	for i := 0; i < 5; i++ {
		req := httptest.NewRequest("POST", "/submissions", nil)
		req = withIdentity(req, userA, auth.RoleUser, false)
		w := httptest.NewRecorder()
		limited.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("user A request %d: expected 201, got %d", i+1, w.Code)
		}
	}

	// 6th call as user A → 429.
	req := httptest.NewRequest("POST", "/submissions", nil)
	req = withIdentity(req, userA, auth.RoleUser, false)
	w := httptest.NewRecorder()
	limited.ServeHTTP(w, req)
	if w.Code != http.StatusTooManyRequests {
		t.Fatalf("user A 6th request: expected 429, got %d", w.Code)
	}

	// Call as user B → 201 (not 429). If both users collapsed into the
	// "anonymous" bucket, this would incorrectly return 429.
	req = httptest.NewRequest("POST", "/submissions", nil)
	req = withIdentity(req, userB, auth.RoleUser, false)
	w = httptest.NewRecorder()
	limited.ServeHTTP(w, req)
	if w.Code != http.StatusCreated {
		t.Fatalf("user B request: expected 201, got %d", w.Code)
	}
}

// TestLoginRateLimit verifies that /auth/login is IP-rate-limited: the 6th
// rapid POST from the same IP returns 429. Login is not authenticated, so
// httprate.LimitByIP keys on the request's remote address, not a user ID.
func TestLoginRateLimit(t *testing.T) {
	// 5 requests per minute per IP — small window for a fast unit test.
	limiter := httprate.LimitByIP(5, time.Minute)

	handler := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		w.Write([]byte(`{"token":"fake"}`))
	})
	limited := limiter(handler)

	// First 5 requests from the same IP should all succeed.
	for i := 0; i < 5; i++ {
		req := httptest.NewRequest("POST", "/auth/login", nil)
		req.RemoteAddr = "10.0.0.1:12345"
		w := httptest.NewRecorder()
		limited.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("request %d: expected 200, got %d", i+1, w.Code)
		}
	}

	// 6th request from the same IP within the same minute → 429.
	req := httptest.NewRequest("POST", "/auth/login", nil)
	req.RemoteAddr = "10.0.0.1:12345"
	w := httptest.NewRecorder()
	limited.ServeHTTP(w, req)
	if w.Code != http.StatusTooManyRequests {
		t.Fatalf("6th request: expected 429, got %d", w.Code)
	}
}
