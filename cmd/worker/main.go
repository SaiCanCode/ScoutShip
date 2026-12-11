package main

import (
	"context"
	"fmt"
	"log"
	"strings"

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

	jobbermanClient := jobberman.New(jobberman.Config{
		ApifyActorRunURL: cfg.JobbermanActorURL,
		ApifyToken:       cfg.ApifyToken,
		SourceID:         1, // seeded source row for Jobberman — see internal/db/seed.sql
	})

	scrapeJob := func() {
		log.Println("scrape job: starting")
		results, err := jobbermanClient.Fetch(ctx)
		if err != nil {
			log.Printf("scrape job: jobberman fetch failed: %v", err)
			return
		}
		var inserted int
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
		log.Printf("scrape job: done, %d new postings out of %d fetched", inserted, len(results))

		matched, err := alertsRepo.EnqueueMatches(ctx)
		if err != nil {
			log.Printf("scrape job: enqueue matches failed: %v", err)
			return
		}
		log.Printf("scrape job: enqueued %d alert matches", matched)
	}

	dispatchJob := func() {
		log.Println("dispatch job: starting")
		due, err := alertsRepo.FetchDue(ctx, 100)
		if err != nil {
			log.Printf("dispatch job: fetch due failed: %v", err)
			return
		}
		for _, a := range due {
			subject := fmt.Sprintf("New opportunity: %s at %s", a.PostingTitle, a.CompanyName)
			body := fmt.Sprintf("%s\n%s\n\n%s", a.PostingTitle, a.Location, a.ExternalRef)
			// TODO: wire real Mailer implementation (Resend/SendGrid) here.
			_ = subject
			_ = body
			if err := alertsRepo.MarkSent(ctx, a.AlertID); err != nil {
				log.Printf("dispatch job: mark sent failed for alert %d: %v", a.AlertID, err)
			}
		}
		log.Printf("dispatch job: processed %d alerts", len(due))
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
