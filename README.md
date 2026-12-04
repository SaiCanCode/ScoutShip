# opp-scout backend

Go + Postgres backend for opportunity scraping, matching, and alerting.

## Local setup

1. Start Postgres:
   ```
   docker compose up -d
   ```

2. Install goose (migration tool) if you don't have it:
   ```
   go install github.com/pressly/goose/v3/cmd/goose@latest
   ```

3. Run migrations:
   ```
   goose -dir internal/db/migrations postgres \
     "postgres://oppscout:localdev@localhost:5432/oppscout?sslmode=disable" up
   ```

4. Seed the sources table:
   ```
   psql postgres://oppscout:localdev@localhost:5432/oppscout -f internal/db/seed.sql
   ```

5. Copy env file and fill in real values:
   ```
   cp .env.example .env
   ```

6. Install deps:
   ```
   go mod tidy
   ```

7. Run the API:
   ```
   go run ./cmd/api
   ```

8. Run the worker (separate process, separate terminal):
   ```
   go run ./cmd/worker
   ```

## What's wired vs. stubbed

**Working:** Postgres schema, dedup via fingerprint hash + `ON CONFLICT DO NOTHING`,
`/postings` search endpoint, cron-scheduled scrape job, saved-search-to-posting
matching, alert enqueueing.

**Stubbed, not wired:** The Jobberman scraper expects an Apify actor run URL —
you still need to pick and pay for a specific actor and plug its token/URL
into `.env`. The mailer in `cmd/worker/main.go` does not actually send email
yet — `MarkSent` is called without a real `Mailer.Send` call, so alerts will
be marked sent without being delivered until you wire Resend or SendGrid.

## Next build steps, in order

1. Pick + pay for a Jobberman Apify actor, confirm its real JSON shape
   matches (or update) `internal/scrapers/jobberman/scraper.go`'s `apifyListing` struct
2. Wire a real `Mailer` implementation and call it in the worker's `dispatchJob`
3. Add `POST /saved-searches` and `POST /submissions` to the API
4. Add a second scraper source (MyJobMag) once Jobberman is confirmed working end-to-end
