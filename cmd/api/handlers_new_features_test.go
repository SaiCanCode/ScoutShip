package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/feedback"
	"github.com/SaiCanCode/scoutship/internal/interests"
	"github.com/SaiCanCode/scoutship/internal/postings"
)

// --- Tests for GET /me and PATCH /me/interests ---

func TestGetMe(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ir := interests.NewRepository(pool)
	handler := handleMe(ir)

	code, body := callHandler(t, handler, "GET", "/me", userID, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Fatalf("GET /me: expected 200, got %d: %s", code, body)
	}

	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if m["id"] != float64(userID) {
		t.Errorf("id = %v, want %d", m["id"], userID)
	}
	if m["role"] != "user" {
		t.Errorf("role = %q, want %q", m["role"], "user")
	}
}

func TestPatchMeInterestsValid(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ir := interests.NewRepository(pool)
	handler := handleMeInterests(ir)

	reqBody := map[string]any{
		"types":  []string{"internship", "full_time"},
		"fields": []string{"software_engineering", "data_ai"},
	}
	code, body := callHandlerWithBody(t, handler, "PATCH", "/me/interests",
		userID, auth.RoleUser, false, reqBody)
	if code != http.StatusOK {
		t.Fatalf("PATCH /me/interests: expected 200, got %d: %s", code, body)
	}

	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	types, _ := m["interested_types"].([]any)
	fields, _ := m["interested_fields"].([]any)
	if len(types) != 2 {
		t.Errorf("interested_types len = %d, want 2", len(types))
	}
	if len(fields) != 2 {
		t.Errorf("interested_fields len = %d, want 2", len(fields))
	}
}

func TestPatchMeInterestsInvalidType(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ir := interests.NewRepository(pool)
	handler := handleMeInterests(ir)

	reqBody := map[string]any{
		"types":  []string{"contractor"}, // not in taxonomy
		"fields": []string{"software_engineering"},
	}
	code, _ := callHandlerWithBody(t, handler, "PATCH", "/me/interests",
		userID, auth.RoleUser, false, reqBody)
	if code != http.StatusBadRequest {
		t.Errorf("invalid type: expected 400, got %d", code)
	}
}

func TestPatchMeInterestsInvalidField(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ir := interests.NewRepository(pool)
	handler := handleMeInterests(ir)

	reqBody := map[string]any{
		"types":  []string{"internship"},
		"fields": []string{"rocket_science"}, // not in taxonomy
	}
	code, _ := callHandlerWithBody(t, handler, "PATCH", "/me/interests",
		userID, auth.RoleUser, false, reqBody)
	if code != http.StatusBadRequest {
		t.Errorf("invalid field: expected 400, got %d", code)
	}
}

// --- Tests for saved-searches CRUD ---

func TestListSavedSearches(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	// Create two saved searches directly in the DB.
	ctx := context.Background()
	_, err := pool.Exec(ctx, `
		INSERT INTO saved_searches (user_id, role_query, location_query, frequency)
		VALUES ($1, 'engineer', 'lagos', 'daily'),
		       ($1, 'designer', 'nairobi', 'weekly')
	`, userID)
	if err != nil {
		t.Fatalf("inserting test saved searches: %v", err)
	}

	handler := handleListSavedSearches(pool)
	code, body := callHandler(t, handler, "GET", "/saved-searches", userID, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Fatalf("GET /saved-searches: expected 200, got %d: %s", code, body)
	}

	var arr []any
	if err := json.Unmarshal([]byte(body), &arr); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if len(arr) != 2 {
		t.Errorf("saved searches count = %d, want 2", len(arr))
	}
}

func TestPatchSavedSearchNotFoundForNotOwned(t *testing.T) {
	pool := setUpTestSchema(t)

	ownerID := insertTestUser(t, pool, auth.RoleUser, false)
	otherID := insertTestUser(t, pool, auth.RoleUser, false)

	// Create a saved search owned by ownerID.
	ctx := context.Background()
	var searchID int64
	err := pool.QueryRow(ctx, `
		INSERT INTO saved_searches (user_id, role_query, frequency)
		VALUES ($1, 'engineer', 'daily') RETURNING id
	`, ownerID).Scan(&searchID)
	if err != nil {
		t.Fatalf("inserting test saved search: %v", err)
	}

	handler := handlePatchSavedSearch(pool)

	// otherID tries to patch ownerID's search — should get 404.
	reqBody := map[string]any{"frequency": "weekly"}
	code, _ := callHandlerWithBody(t, handler, "PATCH",
		fmt.Sprintf("/saved-searches/%d", searchID),
		otherID, auth.RoleUser, false, reqBody)
	if code != http.StatusNotFound {
		t.Errorf("patch not-owned: expected 404, got %d", code)
	}
}

func TestDeleteSavedSearchNotFoundForNotOwned(t *testing.T) {
	pool := setUpTestSchema(t)

	ownerID := insertTestUser(t, pool, auth.RoleUser, false)
	otherID := insertTestUser(t, pool, auth.RoleUser, false)

	ctx := context.Background()
	var searchID int64
	err := pool.QueryRow(ctx, `
		INSERT INTO saved_searches (user_id, role_query, frequency)
		VALUES ($1, 'engineer', 'daily') RETURNING id
	`, ownerID).Scan(&searchID)
	if err != nil {
		t.Fatalf("inserting test saved search: %v", err)
	}

	handler := handleDeleteSavedSearch(pool)

	// otherID tries to delete ownerID's search — should get 404.
	code, _ := callHandler(t, handler, "DELETE",
		fmt.Sprintf("/saved-searches/%d", searchID),
		otherID, auth.RoleUser, false)
	if code != http.StatusNotFound {
		t.Errorf("delete not-owned: expected 404, got %d", code)
	}
}

func TestDeleteSavedSearchOwned(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ctx := context.Background()
	var searchID int64
	err := pool.QueryRow(ctx, `
		INSERT INTO saved_searches (user_id, role_query, frequency)
		VALUES ($1, 'engineer', 'daily') RETURNING id
	`, userID).Scan(&searchID)
	if err != nil {
		t.Fatalf("inserting test saved search: %v", err)
	}

	handler := handleDeleteSavedSearch(pool)
	code, _ := callHandler(t, handler, "DELETE",
		fmt.Sprintf("/saved-searches/%d", searchID),
		userID, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Errorf("delete owned: expected 200, got %d", code)
	}

	// The row is deactivated rather than removed so Undo can restore it.
	// What matters to the person is that it is no longer listed.
	var active bool
	err = pool.QueryRow(ctx,
		`SELECT is_active FROM saved_searches WHERE id = $1`, searchID).Scan(&active)
	if err != nil {
		t.Fatalf("checking deletion: %v", err)
	}
	if active {
		t.Error("saved search is still active after delete")
	}

	// It must not appear in the list any more.
	listHandler := handleListSavedSearches(pool)
	code, body := callHandler(t, listHandler, "GET", "/saved-searches",
		userID, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Fatalf("GET /saved-searches: expected 200, got %d: %s", code, body)
	}
	if strings.Contains(body, fmt.Sprintf("%d", searchID)) {
		t.Errorf("deleted saved search still appears in the list: %s", body)
	}
}

// TestRestoreDeletedSavedSearch covers the Undo action in the delete toast:
// a deactivated search can be brought back with its id and settings.
func TestRestoreDeletedSavedSearch(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	ctx := context.Background()
	var searchID int64
	err := pool.QueryRow(ctx, `
		INSERT INTO saved_searches (user_id, field, opportunity_type, frequency)
		VALUES ($1, 'software_engineering', 'internship', 'daily') RETURNING id
	`, userID).Scan(&searchID)
	if err != nil {
		t.Fatalf("inserting test saved search: %v", err)
	}

	deleteHandler := handleDeleteSavedSearch(pool)
	code, _ := callHandler(t, deleteHandler, "DELETE",
		fmt.Sprintf("/saved-searches/%d", searchID),
		userID, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Fatalf("delete: expected 200, got %d", code)
	}

	patchHandler := handlePatchSavedSearch(pool)
	code, body := callHandlerWithBody(t, patchHandler, "PATCH",
		fmt.Sprintf("/saved-searches/%d", searchID),
		userID, auth.RoleUser, false,
		map[string]any{"is_active": true})
	if code != http.StatusOK {
		t.Fatalf("restore: expected 200, got %d: %s", code, body)
	}

	var active bool
	err = pool.QueryRow(ctx,
		`SELECT is_active FROM saved_searches WHERE id = $1`, searchID).Scan(&active)
	if err != nil {
		t.Fatalf("checking restore: %v", err)
	}
	if !active {
		t.Error("saved search was not restored")
	}
}

// --- Tests for feedback ---

func TestCreateFeedback(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	fr := feedback.NewRepository(pool)
	handler := handleCreateFeedback(fr)

	reqBody := map[string]any{"message": "The app is great!"}
	code, body := callHandlerWithBody(t, handler, "POST", "/feedback",
		userID, auth.RoleUser, false, reqBody)
	if code != http.StatusCreated {
		t.Fatalf("POST /feedback: expected 201, got %d: %s", code, body)
	}

	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if _, ok := m["id"]; !ok {
		t.Error("response missing id field")
	}
}

func TestCreateFeedbackEmptyMessage(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)

	fr := feedback.NewRepository(pool)
	handler := handleCreateFeedback(fr)

	reqBody := map[string]any{"message": "   "}
	code, _ := callHandlerWithBody(t, handler, "POST", "/feedback",
		userID, auth.RoleUser, false, reqBody)
	if code != http.StatusBadRequest {
		t.Errorf("empty message: expected 400, got %d", code)
	}
}

func TestListFeedbackReviewer(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)
	reviewerID := insertTestUser(t, pool, auth.RoleReviewer, false)

	ctx := context.Background()
	_, err := pool.Exec(ctx, `
		INSERT INTO feedback (user_id, message) VALUES ($1, 'good app'), ($1, 'needs work')
	`, userID)
	if err != nil {
		t.Fatalf("inserting test feedback: %v", err)
	}

	fr := feedback.NewRepository(pool)
	handler := handleListFeedback(fr)

	code, body := callHandler(t, handler, "GET", "/admin/feedback",
		reviewerID, auth.RoleReviewer, false)
	if code != http.StatusOK {
		t.Fatalf("GET /admin/feedback: expected 200, got %d: %s", code, body)
	}

	var arr []any
	if err := json.Unmarshal([]byte(body), &arr); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if len(arr) != 2 {
		t.Errorf("feedback count = %d, want 2", len(arr))
	}
}

// --- Tests for extended /postings ---

func TestGetPostingByID(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")

	ctx := context.Background()
	var postingID int64
	var reviewStatus string
	err := pool.QueryRow(ctx, `
		INSERT INTO postings (source_id, external_ref, fingerprint, title, company_name,
		       location, review_status, field, opportunity_type, deadline, posted_at)
		VALUES ($1, 'https://example.com/job/1', 'fp1', 'Software Engineer', 'TestCo',
		       'Lagos', 'approved', 'software_engineering', 'full_time', '2026-12-31', now())
		RETURNING id, review_status
	`, sourceID).Scan(&postingID, &reviewStatus)
	if err != nil {
		t.Fatalf("inserting test posting: %v", err)
	}
	t.Logf("inserted posting id=%d review_status=%s", postingID, reviewStatus)

	pr := postings.NewRepository(pool)
	p, err := pr.FindByID(ctx, postingID)
	if err != nil {
		t.Logf("FindByID error: %v", err)
	} else {
		t.Logf("FindByID result: id=%d title=%s review_status=%s", p.ID, p.Title, p.ReviewStatus)
	}

	handler := handleGetPosting(pr)

	code, body := callHandler(t, handler, "GET",
		fmt.Sprintf("/postings/%d", postingID), 0, auth.RoleUser, false)
	if code != http.StatusOK {
		t.Fatalf("GET /postings/{id}: expected 200, got %d: %s", code, body)
	}

	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if m["title"] != "Software Engineer" {
		t.Errorf("title = %q, want %q", m["title"], "Software Engineer")
	}
	if m["field"] != "software_engineering" {
		t.Errorf("field = %q, want %q", m["field"], "software_engineering")
	}
}

func TestGetPostingByIDNotFound(t *testing.T) {
	pool := setUpTestSchema(t)

	pr := postings.NewRepository(pool)
	handler := handleGetPosting(pr)

	code, _ := callHandler(t, handler, "GET", "/postings/999999", 0, auth.RoleUser, false)
	if code != http.StatusNotFound {
		t.Errorf("nonexistent posting: expected 404, got %d", code)
	}
}

func TestSearchPostingsWithTypeAndField(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")

	ctx := context.Background()
	// Insert two postings with different types/fields.
	_, err := pool.Exec(ctx, `
		INSERT INTO postings (source_id, external_ref, fingerprint, title, company_name,
		       location, review_status, field, opportunity_type)
		VALUES ($1, 'https://example.com/job/1', 'fp1', 'Software Engineer', 'TestCo',
		       'Lagos', 'approved', 'software_engineering', 'internship'),
		       ($1, 'https://example.com/job/2', 'fp2', 'Nurse', 'HealthCo',
		       'Abuja', 'approved', 'other', 'full_time')
	`, sourceID)
	if err != nil {
		t.Fatalf("inserting test postings: %v", err)
	}

	pr := postings.NewRepository(pool)
	handler := handleSearchPostings(pr)

	// Filter by type=internship → should return 1 result.
	req := httptest.NewRequest("GET", "/postings?type=internship", nil)
	req = withIdentity(req, 0, auth.RoleUser, false)
	w := httptest.NewRecorder()
	handler(w, req)
	t.Logf("search type=internship: status=%d body=%s", w.Code, w.Body.String())
	if w.Code != http.StatusOK {
		t.Fatalf("search type=internship: expected 200, got %d", w.Code)
	}
	var arr []any
	if err := json.Unmarshal(w.Body.Bytes(), &arr); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if len(arr) != 1 {
		t.Errorf("type=internship count = %d, want 1", len(arr))
	}

	// Filter by field=other → should return 1 result.
	req = httptest.NewRequest("GET", "/postings?field=other", nil)
	req = withIdentity(req, 0, auth.RoleUser, false)
	w = httptest.NewRecorder()
	handler(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("search field=other: expected 200, got %d", w.Code)
	}
	if err := json.Unmarshal(w.Body.Bytes(), &arr); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	if len(arr) != 1 {
		t.Errorf("field=other count = %d, want 1", len(arr))
	}
}
