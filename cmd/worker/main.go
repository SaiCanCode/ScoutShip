package main

import (
	"context"
	"fmt"
	"log"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/alerts"
	"github.com/SaiCanCode/scoutship/internal/config"
	"github.com/SaiCanCode/scoutship/internal/db"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/SaiCanCode/scoutship/internal/scrapers/jobberman"
	"github.com/joho/godotenv"
	"github.com/robfig/cron/v3"
)

func main() {
	ctx := context.Background()

	_ = godotenv.Load() // see cmd/api/main.go — same reasoning

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	// Format-agnostic sanity check: see cmd/api/main.go — Google migrated
	// API keys off the "AIza" prefix, so only flag a missing/blank key.
	if strings.TrimSpace(cfg.GeminiAPIKey) == "" {
		log.Printf("WARN: GEMINI_API_KEY is empty — vision extraction will fail silently")
	}

	pool, err := db.New(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Fatalf("db connection failed: %v", err)
	}
	defer pool.Close()

	postingsRepo := postings.NewRepository(pool)
	alertsRepo := alerts.NewRepository(pool)

	// Stays nil until a provider (Resend/SendGrid) is wired. A nil mailer is
	// not a reason to pretend: dispatchJob refuses to mark anything sent
	// without one. See the comment there.
	var mailer alerts.Mailer

	jobbermanClient := jobberman.New(jobberman.Config{
		ApifyActorRunURL: cfg.JobbermanActorURL,
		ApifyToken:       cfg.ApifyToken,
		SourceID:         1, // seeded source row for Jobberman — see internal/db/seed.sql
	})

	scrapeJob := func() {
		log.Println("scrape job: starting")
		inserted, matched, err := runScrapeJob(ctx, jobbermanClient, postingsRepo, alertsRepo)
		if err != nil {
			log.Printf("scrape job: %v", err)
			return
		}
		log.Printf("scrape job: done, %d new postings, %d alert matches", inserted, matched)
	}

	dispatchJob := func() {
		log.Println("dispatch job: starting")
		sent, failed, err := dispatchOnce(ctx, alertsRepo, mailer, 100, alerts.MaxSendAttempts)
		if err != nil {
			log.Printf("dispatch job: %v", err)
			return
		}
		log.Printf("dispatch job: sent %d, failed %d", sent, failed)
	}

	c := cron.New()
	if _, err := c.AddFunc("0 6 * * *", scrapeJob); err != nil {
		log.Fatalf("scheduling scrape job: %v", err)
	}
	if _, err := c.AddFunc("*/30 * * * *", dispatchJob); err != nil {
		log.Fatalf("scheduling dispatch job: %v", err)
	}

	log.Println("worker starting, cron scheduled")
	c.Start()
	select {}
}

// runScrapeJob executes one scrape cycle: fetch listings via the Apify client,
// upsert postings into the database, then enqueue alert matches for saved
// searches. Extracted from main's scrapeJob closure so it can be tested
// end-to-end against a real database and a mock Apify server.
func runScrapeJob(ctx context.Context, client *jobberman.Client, postingsRepo *postings.Repository, alertsRepo *alerts.Repository) (inserted, matched int, err error) {
	// Captured before the fetch: the watermark becomes this instant, so
	// anything inserted while the scrape runs is still newer than it and
	// is picked up next time instead of being lost.
	jobStart := time.Now().UTC()

	results, err := client.Fetch(ctx)
	if err != nil {
		return 0, 0, fmt.Errorf("jobberman fetch: %w", err)
	}
	for _, p := range results {
		id, err := postingsRepo.Upsert(ctx, p)
		if err != nil {
			log.Printf("scrape job: upsert failed for %q: %v", p.Title, err)
			continue
		}
		if id != 0 {
			inserted++
		}
	}
	var matchedCount int64
	matchedCount, err = alertsRepo.EnqueueMatches(ctx, jobStart)
	if err != nil {
		return inserted, 0, fmt.Errorf("enqueue matches: %w", err)
	}
	return inserted, int(matchedCount), nil
}
