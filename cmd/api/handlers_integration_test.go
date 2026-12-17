package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/SaiCanCode/scoutship/internal/submissions"
	"github.com/go-chi/chi/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

var testDBDSN string

// testDB returns a pool to the test database, skipping if unavailable.
func testDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if testDBDSN == "" {
		testDBDSN = os.Getenv("DATABASE_TEST_URL")
		if testDBDSN == "" {
			testDBDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_test?sslmode=disable"
		}
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, testDBDSN)
	if err != nil {
		t.Skipf("test database unavailable (%s): %v", testDBDSN, err)
	}
	t.Cleanup(func() { pool.Close() })
	return pool
}

// loadMigration reads a migration .up.sql file and executes its statements
// against the given pool. Stops at the "-- +goose Down" marker.
// Strips comments first so semicolons inside them don't break the split.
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
	// Strip goose directive lines and SQL comments so semicolons inside
	// comments don't split statements prematurely.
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

// setUpTestSchema creates the scoutship_test database and runs all migrations.
func setUpTestSchema(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if testDBDSN == "" {
		testDBDSN = os.Getenv("DATABASE_TEST_URL")
		if testDBDSN == "" {
			testDBDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_test?sslmode=disable"
		}
	}
	adminDSN := strings.Replace(testDBDSN, "/scoutship_test?", "/postgres?", 1)
	ctx := context.Background()
	adminPool, err := pgxpool.New(ctx, adminDSN)
	if err != nil {
		t.Skipf("cannot connect to admin database: %v", err)
	}

	// Terminate existing connections to the test DB so we can drop it.
	_, _ = adminPool.Exec(ctx, `
		SELECT pg_terminate_backend(pid)
		FROM pg_stat_activity
		WHERE datname = 'scoutship_test' AND pid <> pg_backend_pid()
	`)
	_, _ = adminPool.Exec(ctx, "DROP DATABASE IF EXISTS scoutship_test")
	if _, err := adminPool.Exec(ctx, "CREATE DATABASE scoutship_test"); err != nil {
		adminPool.Close()
		t.Fatalf("creating test database: %v", err)
	}
	adminPool.Close()

	pool := testDB(t)
	migrations := []string{
		"0001_init.up.sql",
		"0002_roles_and_review.up.sql",
		"0003_fix_submission_status.up.sql",
		"0004_submission_image_path.up.sql",
		"0005_submission_parsed_fields.up.sql",
		"0007_taxonomy.up.sql",
		"0008_user_password.up.sql",
		"0009_password_hash.up.sql",
		"0010_drop_magic_links.up.sql",
		"0011_remove_password.up.sql",
		"0015_user_interests.up.sql",
		"0016_submission_note.up.sql",
		"0017_feedback.up.sql",
		"0018_saved_search_created_at.up.sql",
		"0019_saved_search_taxonomy.up.sql",
		"0020_saved_search_paused.up.sql",
		"0021_pending_alert_uniqueness.up.sql",
		"0022_alert_delivery_and_digest.up.sql",
		"0023_email_otp.up.sql",
	}
	migrationDir := filepath.Join(moduleRoot(), "internal", "db", "migrations")
	for _, m := range migrations {
		loadMigration(t, pool, filepath.Join(migrationDir, m))
	}
	return pool
}

// moduleRoot finds the directory containing go.mod by walking up from cwd.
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

// insertTestUser inserts a user and returns its id.
func insertTestUser(t *testing.T, pool *pgxpool.Pool, role auth.Role, canRepost bool) int64 {
	t.Helper()
	ctx := context.Background()
	var id int64
	err := pool.QueryRow(ctx,
		`INSERT INTO users (email, role, can_repost) VALUES ($1, $2, $3) RETURNING id`,
		fmt.Sprintf("test-%d@example.com", time.Now().UnixNano()), role, canRepost,
	).Scan(&id)
	if err != nil {
		t.Fatalf("inserting test user: %v", err)
	}
	return id
}

// insertTestSubmission inserts a pending_review submission and returns its id.
func insertTestSubmission(t *testing.T, pool *pgxpool.Pool, userID int64) int64 {
	t.Helper()
	ctx := context.Background()
	parsedFields := `{"title":"Software Engineer","company":"TestCo","location":"Remote","deadline":"2026-12-31","skill_tags":["go"],"summary":"A test opportunity."}`
	var id int64
	err := pool.QueryRow(ctx,
		`INSERT INTO submissions (submitted_by_user_id, raw_text, image_path, parsed_fields, status, image_phash)
		 VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
		userID, "Software Engineer at TestCo", nil, parsedFields, "pending_review", nil,
	).Scan(&id)
	if err != nil {
		t.Fatalf("inserting test submission: %v", err)
	}
	return id
}

// routeCtx sets a chi URL parameter on the request so handlers can read
// chi.URLParam(req, "id").
func routeCtx(req *http.Request, key, value string) *http.Request {
	rctx := chi.NewRouteContext()
	rctx.URLParams.Add(key, value)
	return req.WithContext(context.WithValue(req.Context(), chi.RouteCtxKey, rctx))
}

// withIdentity injects auth claims into a request context.
func withIdentity(req *http.Request, userID int64, role auth.Role, canRepost bool) *http.Request {
	return req.WithContext(auth.WithTestIdentity(req.Context(), userID, role, canRepost))
}

// callHandler invokes an http.HandlerFunc and returns (statusCode, bodyString).
// Sets the chi route context so chi.URLParam(req, "id") works.
func callHandler(t *testing.T, h http.HandlerFunc, method, path string, userID int64, role auth.Role, canRepost bool) (int, string) {
	t.Helper()
	req := httptest.NewRequest(method, path, nil)
	req = withIdentity(req, userID, role, canRepost)
	if id := extractIDFromPath(path); id != "" {
		req = routeCtx(req, "id", id)
	}
	w := httptest.NewRecorder()
	h(w, req)
	return w.Code, w.Body.String()
}

func parseIDFromBody(t *testing.T, body string) int64 {
	t.Helper()
	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response body %q: %v", body, err)
	}
	id, ok := m["posting_id"].(float64)
	if !ok {
		t.Fatalf("posting_id not found in response: %s", body)
	}
	return int64(id)
}

// --- Test A: double-approve guard ---

func TestApproveTwiceReturns4xx(t *testing.T) {
	pool := setUpTestSchema(t)

	userID := insertTestUser(t, pool, auth.RoleUser, false)
	subID := insertTestSubmission(t, pool, userID)

	subRepo := submissions.NewRepository(pool)
	postRepo := postings.NewRepository(pool)
	approve := handleApproveSubmission(subRepo, postRepo)

	// First approve should succeed.
	code, body := callHandler(t, approve, "POST",
		fmt.Sprintf("/admin/submissions/%d/approve", subID),
		userID, auth.RoleReviewer, false)
	if code != http.StatusOK {
		t.Fatalf("first approve: expected 200, got %d: %s", code, body)
	}

	// Second approve should be refused (4xx, not 500).
	code, _ = callHandler(t, approve, "POST",
		fmt.Sprintf("/admin/submissions/%d/approve", subID),
		userID, auth.RoleReviewer, false)
	if code < 400 || code >= 500 {
		t.Fatalf("second approve: expected 4xx, got %d", code)
	}
}

// --- Test B: last-admin demote guard ---

func TestDemoteLastAdminRefused(t *testing.T) {
	pool := setUpTestSchema(t)

	// Only admin in the system.
	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)

	updateRole := handleUpdateUserRole(pool)

	// Attempt to demote the last admin — should be refused.
	req := httptest.NewRequest("PATCH", fmt.Sprintf("/admin/users/%d/role", adminID),
		strings.NewReader(`{"role":"user"}`))
	req.Header.Set("Content-Type", "application/json")
	req = withIdentity(req, adminID, auth.RoleAdmin, true)
	w := httptest.NewRecorder()
	updateRole(w, req)
	code := w.Code

	if code < 400 || code >= 500 {
		t.Fatalf("demoting last admin: expected 4xx, got %d", code)
	}

	// Create a second admin, then demotion should succeed.
	_ = insertTestUser(t, pool, auth.RoleAdmin, false)

	req = httptest.NewRequest("PATCH", fmt.Sprintf("/admin/users/%d/role", adminID),
		strings.NewReader(`{"role":"user"}`))
	req.Header.Set("Content-Type", "application/json")
	req = withIdentity(req, adminID, auth.RoleAdmin, true)
	req = routeCtx(req, "id", fmt.Sprintf("%d", adminID))
	w = httptest.NewRecorder()
	updateRole(w, req)
	code = w.Code
	t.Logf("demote non-last admin response: %d %s", code, w.Body.String())

	if code != http.StatusOK {
		t.Fatalf("demoting non-last admin: expected 200, got %d", code)
	}
}

// --- Test C: dedup-conflict merge on approve ---

func TestApproveMergesWithExistingPosting(t *testing.T) {
	pool := setUpTestSchema(t)

	// Seed a source row for the seeded posting.
	sourceID := insertTestSource(t, pool, "crowd_submission")

	// Seed a posting whose fingerprint the crowd submission will match.
	ctx := context.Background()
	seedTitle := "Software Engineer"
	seedCompany := "TestCo"
	seedLocation := "Remote"
	seedFingerprint := postings.Fingerprint(seedCompany, seedTitle, seedLocation)
	var seedPostingID int64
	err := pool.QueryRow(ctx,
		`INSERT INTO postings (source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline, posted_at,
		       review_status)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		 RETURNING id`,
		sourceID, "https://example.com/job/1", seedFingerprint, seedTitle, seedCompany,
		seedLocation, "unspecified", []string{"go"}, "A seeded opportunity.", nil, nil,
		"auto_approved",
	).Scan(&seedPostingID)
	if err != nil {
		t.Fatalf("seeding posting: %v", err)
	}

	// Create a user and a submission whose parsed fields produce the same
	// fingerprint (same company/title/location).
	userID := insertTestUser(t, pool, auth.RoleUser, false)
	parsedFields := fmt.Sprintf(
		`{"title":"%s","company":"%s","location":"%s","deadline":"2026-12-31","skill_tags":["go"],"summary":"A crowd submission."}`,
		seedTitle, seedCompany, seedLocation,
	)
	var subID int64
	err = pool.QueryRow(ctx,
		`INSERT INTO submissions (submitted_by_user_id, raw_text, image_path, parsed_fields, status, image_phash)
		 VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
		userID, "Software Engineer at TestCo Remote", nil, parsedFields, "pending_review", nil,
	).Scan(&subID)
	if err != nil {
		t.Fatalf("inserting test submission: %v", err)
	}

	subRepo := submissions.NewRepository(pool)
	postRepo := postings.NewRepository(pool)
	approve := handleApproveSubmission(subRepo, postRepo)

	code, body := callHandlerWithBody(t, approve, "POST",
		fmt.Sprintf("/admin/submissions/%d/approve", subID),
		userID, auth.RoleReviewer, false,
		nil,
	)
	if code != http.StatusOK {
		t.Fatalf("approve: expected 200, got %d: %s", code, body)
	}

	// Response must point at the existing posting, not a 500.
	var m map[string]any
	if err := json.Unmarshal([]byte(body), &m); err != nil {
		t.Fatalf("parsing response body %q: %v", body, err)
	}
	postingID, ok := m["posting_id"].(float64)
	if !ok {
		t.Fatalf("posting_id not found in response: %s", body)
	}
	if int64(postingID) != seedPostingID {
		t.Fatalf("posting_id = %d, want seeded posting %d", int64(postingID), seedPostingID)
	}
	if m["note"] != "merged with existing posting" {
		t.Fatalf("note = %v, want 'merged with existing posting'", m["note"])
	}
}

// TestApproveWithTaxonomyOverride — the approve endpoint accepts optional
// field/opportunity_type overrides and persists them even when they differ
// from what Gemini originally extracted.
func TestApproveWithTaxonomyOverride(t *testing.T) {
	pool := setUpTestSchema(t)

	// Create a user and a submission whose Gemini-extracted field is
	// "data_ai" but the reviewer wants to override to "software_engineering".
	userID := insertTestUser(t, pool, auth.RoleUser, false)
	ctx := context.Background()
	parsedFields := `{"title":"Software Engineer","company":"TechCo","location":"Remote","deadline":"2026-12-31","skill_tags":["go"],"summary":"A role.","field":"data_ai","opportunity_type":"internship"}`
	var subID int64
	err := pool.QueryRow(ctx,
		`INSERT INTO submissions (submitted_by_user_id, raw_text, image_path, parsed_fields, status, image_phash)
		 VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
		userID, "Software Engineer at TechCo Remote", nil, parsedFields, "pending_review", nil,
	).Scan(&subID)
	if err != nil {
		t.Fatalf("inserting test submission: %v", err)
	}

	subRepo := submissions.NewRepository(pool)
	postRepo := postings.NewRepository(pool)
	approve := handleApproveSubmission(subRepo, postRepo)

	// Approve with a reviewer override: field=software_engineering,
	// opportunity_type=full_time (overriding Gemini's data_ai/internship).
	req := httptest.NewRequest("POST", fmt.Sprintf("/admin/submissions/%d/approve", subID),
		strings.NewReader(`{"field":"software_engineering","opportunity_type":"full_time"}`))
	req.Header.Set("Content-Type", "application/json")
	req = withIdentity(req, userID, auth.RoleReviewer, false)
	req = routeCtx(req, "id", fmt.Sprintf("%d", subID))
	w := httptest.NewRecorder()
	approve(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("approve with override: expected 200, got %d: %s", w.Code, w.Body.String())
	}

	// Verify the posting was created with the overridden values.
	var field, oppType *string
	err = pool.QueryRow(ctx, `
		SELECT field, opportunity_type FROM postings
		WHERE id = (SELECT parsed_posting_id FROM submissions WHERE id = $1)
	`, subID).Scan(&field, &oppType)
	if err != nil {
		t.Fatalf("querying posting field/type: %v", err)
	}
	if field == nil || *field != "software_engineering" {
		t.Fatalf("posting field = %v, want software_engineering (reviewer override)", field)
	}
	if oppType == nil || *oppType != "full_time" {
		t.Fatalf("posting opportunity_type = %v, want full_time (reviewer override)", oppType)
	}
}

func insertTestSource(t *testing.T, pool *pgxpool.Pool, sourceType string) int64 {
	t.Helper()
	ctx := context.Background()
	var id int64
	err := pool.QueryRow(ctx,
		`INSERT INTO sources (name, source_type, is_active) VALUES ($1, $2, TRUE) RETURNING id`,
		"Test Source", sourceType,
	).Scan(&id)
	if err != nil {
		t.Fatalf("inserting test source: %v", err)
	}
	return id
}

// callHandlerWithBody invokes an http.HandlerFunc with an optional JSON body.
// Sets the chi route context so chi.URLParam(req, "id") works.
func callHandlerWithBody(t *testing.T, h http.HandlerFunc, method, path string,
	userID int64, role auth.Role, canRepost bool, body interface{}) (int, string) {
	t.Helper()
	var req *http.Request
	if body != nil {
		b, _ := json.Marshal(body)
		req = httptest.NewRequest(method, path, strings.NewReader(string(b)))
		req.Header.Set("Content-Type", "application/json")
	} else {
		req = httptest.NewRequest(method, path, nil)
	}
	req = withIdentity(req, userID, role, canRepost)
	if id := extractIDFromPath(path); id != "" {
		req = routeCtx(req, "id", id)
	}
	w := httptest.NewRecorder()
	h(w, req)
	return w.Code, w.Body.String()
}

// extractIDFromPath pulls a numeric ID from paths like /admin/submissions/42/approve.
func extractIDFromPath(path string) string {
	parts := strings.Split(path, "/")
	for _, p := range parts {
		if _, err := strconv.ParseInt(p, 10, 64); err == nil && p != "" {
			return p
		}
	}
	return ""
}

// --- Test: ForInterests ---

func TestForInterestsEmptyDegradesToGeneralFeed(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")
	ctx := context.Background()

	// Seed postings with and without field/type set.
	seedPosting(t, pool, sourceID, "Mobile Dev Role", "TechCo", "Lagos", "mobile_development", "internship")
	seedPosting(t, pool, sourceID, "Finance Role", "BankCo", "Abuja", "finance", "full_time")
	seedPosting(t, pool, sourceID, "Untyped Role", "OtherCo", "Port Harcourt", "", "")

	postRepo := postings.NewRepository(pool)

	// Empty fields + types should return all approved postings (general feed).
	items, err := postRepo.ForInterests(ctx, nil, nil, 100)
	if err != nil {
		t.Fatalf("ForInterests(empty): %v", err)
	}
	if len(items) != 3 {
		t.Fatalf("ForInterests(empty) returned %d items, want 3", len(items))
	}
}

func TestForInterestsMatchesField(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")
	ctx := context.Background()

	seedPosting(t, pool, sourceID, "Mobile Dev Role", "TechCo", "Lagos", "mobile_development", "internship")
	seedPosting(t, pool, sourceID, "Finance Role", "BankCo", "Abuja", "finance", "full_time")
	seedPosting(t, pool, sourceID, "Data Role", "DataCo", "Port Harcourt", "data_ai", "scholarship")

	postRepo := postings.NewRepository(pool)

	items, err := postRepo.ForInterests(ctx, []string{"mobile_development"}, nil, 100)
	if err != nil {
		t.Fatalf("ForInterests(field): %v", err)
	}
	if len(items) != 1 {
		t.Fatalf("ForInterests(mobile_development) returned %d items, want 1", len(items))
	}
	if items[0].Field == nil || *items[0].Field != "mobile_development" {
		t.Fatalf("ForInterests(field) item field = %v, want mobile_development", items[0].Field)
	}
}

func TestForInterestsMatchesType(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")
	ctx := context.Background()

	seedPosting(t, pool, sourceID, "Mobile Internship", "TechCo", "Lagos", "mobile_development", "internship")
	seedPosting(t, pool, sourceID, "Finance Full-time", "BankCo", "Abuja", "finance", "full_time")

	postRepo := postings.NewRepository(pool)

	items, err := postRepo.ForInterests(ctx, nil, []string{"internship"}, 100)
	if err != nil {
		t.Fatalf("ForInterests(type): %v", err)
	}
	if len(items) != 1 {
		t.Fatalf("ForInterests(internship) returned %d items, want 1", len(items))
	}
	if items[0].OpportunityType == nil || *items[0].OpportunityType != "internship" {
		t.Fatalf("ForInterests(type) item type = %v, want internship", items[0].OpportunityType)
	}
}

func TestForInterestsBroadNotNarrow(t *testing.T) {
	pool := setUpTestSchema(t)

	sourceID := insertTestSource(t, pool, "aggregator_scrape")
	ctx := context.Background()

	// Mobile internship matches both field and type.
	seedPosting(t, pool, sourceID, "Mobile Internship", "TechCo", "Lagos", "mobile_development", "internship")
	// Mobile full-time matches field only.
	seedPosting(t, pool, sourceID, "Mobile Full-time", "TechCo", "Lagos", "mobile_development", "full_time")
	// Finance internship matches type only.
	seedPosting(t, pool, sourceID, "Finance Internship", "BankCo", "Abuja", "finance", "internship")
	// Data scholarship matches neither.
	seedPosting(t, pool, sourceID, "Data Scholarship", "DataCo", "Port Harcourt", "data_ai", "scholarship")

	postRepo := postings.NewRepository(pool)

	// Broad match: field=mobile_development OR type=internship → 3 items.
	items, err := postRepo.ForInterests(ctx, []string{"mobile_development"}, []string{"internship"}, 100)
	if err != nil {
		t.Fatalf("ForInterests(broad): %v", err)
	}
	if len(items) != 3 {
		t.Fatalf("ForInterests(broad) returned %d items, want 3 (mobile internship + mobile full-time + finance internship)", len(items))
	}
}

// seedPosting inserts a test posting with the given field/opportunity_type.
func seedPosting(t *testing.T, pool *pgxpool.Pool, sourceID int64, title, company, location, field, oppType string) int64 {
	t.Helper()
	ctx := context.Background()
	fingerprint := postings.Fingerprint(company, title, location)
	var f, ot *string
	if field != "" {
		f = &field
	}
	if oppType != "" {
		ot = &oppType
	}
	var id int64
	err := pool.QueryRow(ctx,
		`INSERT INTO postings (source_id, external_ref, fingerprint, title, company_name,
		       location, location_type, skill_tags, description, deadline, posted_at,
		       review_status, field, opportunity_type)
		 VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
		 RETURNING id`,
		sourceID, "https://example.com/job/"+title, fingerprint, title, company,
		location, "unspecified", []string{field}, "A test posting.", nil, nil,
		"approved", f, ot,
	).Scan(&id)
	if err != nil {
		t.Fatalf("seeding posting: %v", err)
	}
	return id
}
