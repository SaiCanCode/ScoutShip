package main

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/SaiCanCode/scoutship/internal/alerts"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/SaiCanCode/scoutship/internal/scrapers/jobberman"
	"github.com/jackc/pgx/v5/pgxpool"
)

var workerTestDBDSN string

func workerTestDB(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if workerTestDBDSN == "" {
		workerTestDBDSN = os.Getenv("DATABASE_TEST_URL")
		if workerTestDBDSN == "" {
			workerTestDBDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_worker_test?sslmode=disable"
		}
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, workerTestDBDSN)
	if err != nil {
		t.Skipf("test database unavailable (%s): %v", workerTestDBDSN, err)
	}
	t.Cleanup(func() { pool.Close() })
	return pool
}

func workerLoadMigration(t *testing.T, pool *pgxpool.Pool, path string) {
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

func workerModuleRoot() string {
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

func workerSetUpTestSchema(t *testing.T) *pgxpool.Pool {
	t.Helper()
	if workerTestDBDSN == "" {
		workerTestDBDSN = os.Getenv("DATABASE_TEST_URL")
		if workerTestDBDSN == "" {
			workerTestDBDSN = "postgres://scoutship:localdev@localhost:5432/scoutship_worker_test?sslmode=disable"
		}
	}
	adminDSN := strings.Replace(workerTestDBDSN, "/scoutship_worker_test?", "/postgres?", 1)
	ctx := context.Background()
	adminPool, err := pgxpool.New(ctx, adminDSN)
	if err != nil {
		t.Skipf("cannot connect to admin database: %v", err)
	}

	_, _ = adminPool.Exec(ctx, `
		SELECT pg_terminate_backend(pid)
		FROM pg_stat_activity
		WHERE datname = 'scoutship_worker_test' AND pid <> pg_backend_pid()
	`)
	_, _ = adminPool.Exec(ctx, "DROP DATABASE IF EXISTS scoutship_worker_test")
	if _, err := adminPool.Exec(ctx, "CREATE DATABASE scoutship_worker_test"); err != nil {
		adminPool.Close()
		t.Fatalf("creating test database: %v", err)
	}
	adminPool.Close()

	pool := workerTestDB(t)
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
	}
	migrationDir := filepath.Join(workerModuleRoot(), "internal", "db", "migrations")
	for _, m := range migrations {
		workerLoadMigration(t, pool, filepath.Join(migrationDir, m))
	}
	return pool
}

// TestScrapeJobEndToEnd proves the actual chain main.go wires together:
// jobbermanClient.Fetch -> postingsRepo.Upsert -> alertsRepo.EnqueueMatches.
// It runs against a real test Postgres database and a mock Apify server.
func TestScrapeJobEndToEnd(t *testing.T) {
	pool := workerSetUpTestSchema(t)
	ctx := context.Background()

	postingsRepo := postings.NewRepository(pool)
	alertsRepo := alerts.NewRepository(pool)

	// Seed a user, source, and saved search for software_engineering.
	var userID, sourceID int64
	if err := pool.QueryRow(ctx,
		`INSERT INTO users (email) VALUES ('scrape-it@example.test') RETURNING id`,
	).Scan(&userID); err != nil {
		t.Fatalf("insert user: %v", err)
	}
	if err := pool.QueryRow(ctx,
		`INSERT INTO sources (name, source_type) VALUES ('test-source', 'aggregator_scrape') RETURNING id`,
	).Scan(&sourceID); err != nil {
		t.Fatalf("insert source: %v", err)
	}

	var searchID int64
	if err := pool.QueryRow(ctx, `
		INSERT INTO saved_searches (user_id, field, frequency, deadline_window_days, is_active)
		VALUES ($1, 'software_engineering', 'daily', NULL, TRUE)
		RETURNING id`, userID).Scan(&searchID); err != nil {
		t.Fatalf("insert saved search: %v", err)
	}

	// Mock Apify server returning two listings: one with a deadline and
	// skill_tags, one with no deadline and no skill_tags.
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode([]map[string]interface{}{
			{
				"title":           "Software Engineer",
				"company":         "TechCo",
				"location":        "Lagos",
				"description":     "<p>We are hiring Go developers.</p>",
				"url":             "https://example.test/job/1",
				"postedDate":      "2026-12-15",
				"deadline":        "2026-12-31",
				"category":        "software engineering",
				"jobType":         "full-time",
				"employmentType":  "permanent",
				"skills":          []string{"Go", "SQL"},
				"tags":            []string{"backend"},
			},
			{
				"title":           "Data Analyst",
				"company":         "DataCo",
				"location":        "Abuja (remote)",
				"description":     "<p>Analyze data.</p>",
				"url":             "https://example.test/job/2",
				"postedDate":      "2026-12-16",
				"deadline":        nil,
				"category":        "data",
				"jobType":         "internship",
				"employmentType":  nil,
				"skills":          nil,
				"tags":            nil,
			},
		})
	}))
	defer srv.Close()

	client := jobberman.New(jobberman.Config{
		ApifyActorRunURL: srv.URL,
		ApifyToken:       "test-token",
		SourceID:         sourceID,
	})

	// First run: both postings inserted, one alert match.
	inserted, matched, err := runScrapeJob(ctx, client, postingsRepo, alertsRepo)
	if err != nil {
		t.Fatalf("runScrapeJob: %v", err)
	}
	if inserted != 2 {
		t.Fatalf("first run inserted = %d, want 2", inserted)
	}
	if matched != 1 {
		t.Fatalf("first run matched = %d, want 1 (only Software Engineer matches software_engineering field)", matched)
	}

	// Verify posting 1: Software Engineer with deadline, skill_tags, onsite, full_time.
	p1, err := postingsRepo.FindByFingerprint(ctx, postings.Fingerprint("TechCo", "Software Engineer", "Lagos"))
	if err != nil {
		t.Fatalf("find posting 1: %v", err)
	}
	if p1.LocationType == nil || *p1.LocationType != postings.LocationOnsite {
		t.Fatalf("p1 location_type = %v, want onsite", p1.LocationType)
	}
	if len(p1.SkillTags) != 3 {
		t.Fatalf("p1 skill_tags = %v, want [Go SQL backend]", p1.SkillTags)
	}
	if p1.Deadline == nil {
		t.Fatal("p1 deadline is nil, want 2026-12-31")
	}
	if p1.PostedAt == nil {
		t.Fatal("p1 posted_at is nil")
	}
	if p1.OpportunityType == nil || *p1.OpportunityType != "full_time" {
		t.Fatalf("p1 opportunity_type = %v, want full_time", p1.OpportunityType)
	}

	// Verify posting 2: Data Analyst with nil deadline, no skill_tags, remote, contract.
	p2, err := postingsRepo.FindByFingerprint(ctx, postings.Fingerprint("DataCo", "Data Analyst", "Abuja (remote)"))
	if err != nil {
		t.Fatalf("find posting 2: %v", err)
	}
	if p2.LocationType == nil || *p2.LocationType != postings.LocationRemote {
		t.Fatalf("p2 location_type = %v, want remote", p2.LocationType)
	}
	if len(p2.SkillTags) != 0 {
		t.Fatalf("p2 skill_tags = %v, want empty", p2.SkillTags)
	}
	if p2.Deadline != nil {
		t.Fatal("p2 deadline is not nil, want nil")
	}
	if p2.OpportunityType == nil || *p2.OpportunityType != "internship" {
		t.Fatalf("p2 opportunity_type = %v, want internship", p2.OpportunityType)
	}

	// Verify pending_alerts row exists for the matching saved search.
	var pendingCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM pending_alerts WHERE saved_search_id = $1`, searchID).Scan(&pendingCount); err != nil {
		t.Fatal(err)
	}
	if pendingCount != 1 {
		t.Fatalf("first run pending_alerts = %d, want 1", pendingCount)
	}

	// Second run with same payload: fingerprint dedup + unique constraint dedup.
	inserted2, matched2, err := runScrapeJob(ctx, client, postingsRepo, alertsRepo)
	if err != nil {
		t.Fatalf("runScrapeJob second run: %v", err)
	}
	if inserted2 != 0 {
		t.Fatalf("second run inserted = %d, want 0 (fingerprint dedup)", inserted2)
	}
	if matched2 != 0 {
		t.Fatalf("second run matched = %d, want 0 (unique constraint dedup)", matched2)
	}

	if err := pool.QueryRow(ctx, `SELECT count(*) FROM pending_alerts WHERE saved_search_id = $1`, searchID).Scan(&pendingCount); err != nil {
		t.Fatal(err)
	}
	if pendingCount != 1 {
		t.Fatalf("second run pending_alerts = %d, want 1 (no duplicates)", pendingCount)
	}

	var postingCount int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM postings`).Scan(&postingCount); err != nil {
		t.Fatal(err)
	}
	if postingCount != 2 {
		t.Fatalf("postings = %d, want 2 (no duplicate postings)", postingCount)
	}
}
