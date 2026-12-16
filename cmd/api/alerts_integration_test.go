package main

import (
	"context"
	"testing"
	"time"

	"github.com/SaiCanCode/scoutship/internal/alerts"
	"github.com/jackc/pgx/v5/pgxpool"
)

// These tests exercise the real EnqueueMatches / FetchDue / dispatch state
// machine against a real schema. They skip when no test database is
// reachable (see testDB), which is why the pipeline also has a manual
// verification checklist.

func alertTestUser(t *testing.T, pool *pgxpool.Pool) (userID, sourceID int64) {
	t.Helper()
	ctx := context.Background()
	if err := pool.QueryRow(ctx,
		`INSERT INTO users (email) VALUES ('alerts-it@example.test') RETURNING id`,
	).Scan(&userID); err != nil {
		t.Fatalf("insert user: %v", err)
	}
	if err := pool.QueryRow(ctx,
		`INSERT INTO sources (name, source_type) VALUES ('test-source', 'aggregator_scrape') RETURNING id`,
	).Scan(&sourceID); err != nil {
		t.Fatalf("insert source: %v", err)
	}
	return userID, sourceID
}

// resetPipeline clears everything the previous subtest left behind, so each
// case sees only the postings it inserts. Without this, a new saved search
// has a NULL watermark, so every posting from earlier subtests is "new" to it
// and the due counts are that case's rows plus all the earlier ones.
func resetPipeline(t *testing.T, pool *pgxpool.Pool) {
	t.Helper()
	ctx := context.Background()
	for _, stmt := range []string{
		`DELETE FROM pending_alerts`,
		`UPDATE saved_searches SET is_active = FALSE`,
		`DELETE FROM postings`,
	} {
		if _, err := pool.Exec(ctx, stmt); err != nil {
			t.Fatalf("resetting pipeline (%s): %v", stmt, err)
		}
	}
}

func newSearch(t *testing.T, pool *pgxpool.Pool, userID int64, field, frequency string, windowDays *int) int64 {
	t.Helper()
	var id int64
	err := pool.QueryRow(context.Background(), `
		INSERT INTO saved_searches (user_id, field, frequency, deadline_window_days, is_active)
		VALUES ($1, $2, $3, $4, TRUE)
		RETURNING id`, userID, field, frequency, windowDays).Scan(&id)
	if err != nil {
		t.Fatalf("insert saved search: %v", err)
	}
	return id
}

func insertPosting(t *testing.T, pool *pgxpool.Pool, sourceID int64, fingerprint, title string, deadline *time.Time, created time.Time) int64 {
	t.Helper()
	var id int64
	err := pool.QueryRow(context.Background(), `
		INSERT INTO postings
			(source_id, fingerprint, title, company_name, location, review_status, field, deadline, created_at)
		VALUES ($1, $2, $3, 'Acme', 'Lagos', 'auto_approved', 'software_engineering', $4, $5)
		RETURNING id`, sourceID, fingerprint, title, deadline, created).Scan(&id)
	if err != nil {
		t.Fatalf("insert posting %q: %v", title, err)
	}
	return id
}

func date(t time.Time) *time.Time { return &t }

func TestAlertsPipeline(t *testing.T) {
	pool := setUpTestSchema(t)
	ctx := context.Background()
	repo := alerts.NewRepository(pool)
	userID, sourceID := alertTestUser(t, pool)

	t.Run("enqueue dedupes and advances the matching watermark", func(t *testing.T) {
		resetPipeline(t, pool)
		searchID := newSearch(t, pool, userID, "software_engineering", "daily", nil)

		insertPosting(t, pool, sourceID, "dedupe-1", "Backend Engineer", date(time.Now().AddDate(0, 0, 10)), time.Now().Add(-2*time.Hour))
		insertPosting(t, pool, sourceID, "dedupe-2", "Platform Engineer", date(time.Now().AddDate(0, 0, 10)), time.Now().Add(-time.Hour))

		since := time.Now().UTC()
		n, err := repo.EnqueueMatches(ctx, since)
		if err != nil {
			t.Fatalf("enqueue 1: %v", err)
		}
		if n != 2 {
			t.Fatalf("enqueue 1 = %d, want 2", n)
		}

		n, err = repo.EnqueueMatches(ctx, since)
		if err != nil {
			t.Fatalf("enqueue 2: %v", err)
		}
		if n != 0 {
			t.Fatalf("enqueue 2 = %d, want 0 (duplicates)", n)
		}

		var total int
		if err := pool.QueryRow(ctx,
			`SELECT count(*) FROM pending_alerts WHERE saved_search_id = $1`, searchID,
		).Scan(&total); err != nil {
			t.Fatal(err)
		}
		if total != 2 {
			t.Fatalf("pending rows = %d, want 2", total)
		}

		var watermarkSet bool
		if err := pool.QueryRow(ctx,
			`SELECT last_alerted_at = $1::timestamptz FROM saved_searches WHERE id = $2`,
			since, searchID,
		).Scan(&watermarkSet); err != nil {
			t.Fatal(err)
		}
		if !watermarkSet {
			t.Fatal("last_alerted_at did not advance to the job-start watermark")
		}
	})

	t.Run("expired postings and deadline window are filtered", func(t *testing.T) {
		resetPipeline(t, pool)
		window := 7
		searchID := newSearch(t, pool, userID, "software_engineering", "daily", &window)

		insertPosting(t, pool, sourceID, "dl-expired", "Expired Role", date(time.Now().AddDate(0, 0, -1)), time.Now())
		insertPosting(t, pool, sourceID, "dl-far", "Far Deadline", date(time.Now().AddDate(0, 0, 30)), time.Now())
		insertPosting(t, pool, sourceID, "dl-inside", "Inside Window", date(time.Now().AddDate(0, 0, 3)), time.Now())

		n, err := repo.EnqueueMatches(ctx, time.Now().UTC())
		if err != nil {
			t.Fatalf("enqueue: %v", err)
		}
		if n != 1 {
			t.Fatalf("enqueued %d, want 1 (only the role inside the 7-day window)", n)
		}

		var title string
		if err := pool.QueryRow(ctx, `
			SELECT p.title FROM pending_alerts pa
			JOIN postings p ON p.id = pa.posting_id
			WHERE pa.saved_search_id = $1`, searchID).Scan(&title); err != nil {
			t.Fatal(err)
		}
		if title != "Inside Window" {
			t.Fatalf("enqueued %q, want Inside Window", title)
		}
	})

	t.Run("paused searches enqueue nothing", func(t *testing.T) {
		resetPipeline(t, pool)
		searchID := newSearch(t, pool, userID, "software_engineering", "paused", nil)
		insertPosting(t, pool, sourceID, "paused-1", "Paused Role", date(time.Now().AddDate(0, 0, 5)), time.Now())

		n, err := repo.EnqueueMatches(ctx, time.Now().UTC())
		if err != nil {
			t.Fatalf("enqueue: %v", err)
		}
		if n != 0 {
			t.Fatalf("paused search enqueued %d rows", n)
		}
		var count int
		pool.QueryRow(ctx, `SELECT count(*) FROM pending_alerts WHERE saved_search_id = $1`, searchID).Scan(&count)
		if count != 0 {
			t.Fatalf("paused search has %d pending rows", count)
		}
	})

	t.Run("failed sends retry with backoff then dead-letter", func(t *testing.T) {
		resetPipeline(t, pool)
		newSearch(t, pool, userID, "software_engineering", "daily", nil)
		insertPosting(t, pool, sourceID, "retry-1", "Retry Role", date(time.Now().AddDate(0, 0, 5)), time.Now())
		if _, err := repo.EnqueueMatches(ctx, time.Now().UTC()); err != nil {
			t.Fatalf("enqueue: %v", err)
		}

		due, err := repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if err != nil {
			t.Fatalf("fetch: %v", err)
		}
		if len(due) != 1 {
			t.Fatalf("due = %d, want 1", len(due))
		}
		alertID := due[0].AlertID

		if err := repo.MarkAttemptFailed(ctx, alertID, "smtp said no"); err != nil {
			t.Fatalf("mark failed: %v", err)
		}
		var attempts int
		var sentAt *time.Time
		var lastError *string
		if err := pool.QueryRow(ctx,
			`SELECT send_attempts, sent_at, last_error FROM pending_alerts WHERE id = $1`, alertID,
		).Scan(&attempts, &sentAt, &lastError); err != nil {
			t.Fatal(err)
		}
		if attempts != 1 || sentAt != nil || lastError == nil {
			t.Fatalf("after failure: attempts=%d sent=%v err=%v", attempts, sentAt, lastError)
		}

		// Inside the 1-minute backoff: not due.
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 0 {
			t.Fatalf("due during backoff = %d, want 0", len(due))
		}

		// Move the attempt back in time to simulate the backoff elapsing.
		if _, err := pool.Exec(ctx,
			`UPDATE pending_alerts SET last_attempt_at = now() - INTERVAL '2 minutes' WHERE id = $1`, alertID,
		); err != nil {
			t.Fatal(err)
		}
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 1 {
			t.Fatalf("due after backoff = %d, want 1", len(due))
		}

		// Four more failures reach the dead-letter threshold.
		for i := 0; i < 4; i++ {
			if err := repo.MarkAttemptFailed(ctx, alertID, "still failing"); err != nil {
				t.Fatal(err)
			}
		}
		var finalAttempts int
		pool.QueryRow(ctx, `SELECT send_attempts FROM pending_alerts WHERE id = $1`, alertID).Scan(&finalAttempts)
		if finalAttempts != alerts.MaxSendAttempts {
			t.Fatalf("attempts = %d, want %d", finalAttempts, alerts.MaxSendAttempts)
		}
		if _, err := pool.Exec(ctx,
			`UPDATE pending_alerts SET last_attempt_at = now() - INTERVAL '3 hours' WHERE id = $1`, alertID,
		); err != nil {
			t.Fatal(err)
		}
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 0 {
			t.Fatalf("dead-lettered row still due: %d", len(due))
		}
	})

	t.Run("digest clock advances only when the queue is clear", func(t *testing.T) {
		resetPipeline(t, pool)
		searchID := newSearch(t, pool, userID, "software_engineering", "daily", nil)
		insertPosting(t, pool, sourceID, "digest-1", "Digest One", date(time.Now().AddDate(0, 0, 5)), time.Now())
		insertPosting(t, pool, sourceID, "digest-2", "Digest Two", date(time.Now().AddDate(0, 0, 5)), time.Now())
		if _, err := repo.EnqueueMatches(ctx, time.Now().UTC()); err != nil {
			t.Fatal(err)
		}

		due, err := repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if err != nil {
			t.Fatal(err)
		}
		if len(due) != 2 {
			t.Fatalf("due = %d, want 2", len(due))
		}

		// One sent, one still pending: the send clock must not move.
		if err := repo.MarkSent(ctx, due[0].AlertID); err != nil {
			t.Fatal(err)
		}
		if err := repo.AdvanceDigests(ctx, []int64{searchID}, alerts.MaxSendAttempts); err != nil {
			t.Fatal(err)
		}
		var digestAt *time.Time
		pool.QueryRow(ctx, `SELECT last_digest_at FROM saved_searches WHERE id = $1`, searchID).Scan(&digestAt)
		if digestAt != nil {
			t.Fatal("last_digest_at advanced with a pending row")
		}

		// Queue clear: it moves, and the daily window then suppresses delivery.
		if err := repo.MarkSent(ctx, due[1].AlertID); err != nil {
			t.Fatal(err)
		}
		if err := repo.AdvanceDigests(ctx, []int64{searchID}, alerts.MaxSendAttempts); err != nil {
			t.Fatal(err)
		}
		pool.QueryRow(ctx, `SELECT last_digest_at FROM saved_searches WHERE id = $1`, searchID).Scan(&digestAt)
		if digestAt == nil {
			t.Fatal("last_digest_at did not advance after the queue cleared")
		}

		insertPosting(t, pool, sourceID, "digest-3", "Digest Three", date(time.Now().AddDate(0, 0, 5)), time.Now())
		if _, err := repo.EnqueueMatches(ctx, time.Now().UTC()); err != nil {
			t.Fatal(err)
		}
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 0 {
			t.Fatalf("daily digest delivered twice: %d due", len(due))
		}

		if _, err := pool.Exec(ctx,
			`UPDATE saved_searches SET last_digest_at = now() - INTERVAL '2 days' WHERE id = $1`, searchID,
		); err != nil {
			t.Fatal(err)
		}
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 1 {
			t.Fatalf("due after the daily window = %d, want 1", len(due))
		}
	})

	t.Run("weekly searches wait seven days", func(t *testing.T) {
		resetPipeline(t, pool)
		searchID := newSearch(t, pool, userID, "software_engineering", "weekly", nil)
		insertPosting(t, pool, sourceID, "weekly-1", "Weekly Role", date(time.Now().AddDate(0, 0, 5)), time.Now())
		if _, err := repo.EnqueueMatches(ctx, time.Now().UTC()); err != nil {
			t.Fatal(err)
		}

		if _, err := pool.Exec(ctx,
			`UPDATE saved_searches SET last_digest_at = now() - INTERVAL '2 days' WHERE id = $1`, searchID,
		); err != nil {
			t.Fatal(err)
		}
		due, _ := repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 0 {
			t.Fatalf("weekly search due after 2 days: %d", len(due))
		}

		if _, err := pool.Exec(ctx,
			`UPDATE saved_searches SET last_digest_at = now() - INTERVAL '8 days' WHERE id = $1`, searchID,
		); err != nil {
			t.Fatal(err)
		}
		due, _ = repo.FetchDue(ctx, 100, alerts.MaxSendAttempts)
		if len(due) != 1 {
			t.Fatalf("weekly search due after 8 days = %d, want 1", len(due))
		}
	})
}
