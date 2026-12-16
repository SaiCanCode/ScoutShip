-- +goose Up
-- Delivery bookkeeping. A failed send must be retryable without pretending
-- it succeeded, and it must eventually stop blocking the queue, so the row
-- needs its own attempt counter and a place to keep the provider's error.
ALTER TABLE pending_alerts
    ADD COLUMN send_attempts INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN last_error TEXT,
    ADD COLUMN last_attempt_at TIMESTAMPTZ;

-- The send-side clock, deliberately separate from saved_searches.
-- last_alerted_at. That column answers "what have we considered?", this one
-- answers "when did we last email them?". Conflating the two means a failed
-- send silently closes the matching window (migration 0021's comment).
ALTER TABLE saved_searches
    ADD COLUMN last_digest_at TIMESTAMPTZ;

-- FetchDue reads unsent rows for one search at a time, oldest first.
CREATE INDEX idx_pending_alerts_due
    ON pending_alerts (saved_search_id, created_at)
    WHERE sent_at IS NULL;

-- +goose Down
DROP INDEX IF EXISTS idx_pending_alerts_due;
ALTER TABLE saved_searches DROP COLUMN IF EXISTS last_digest_at;
ALTER TABLE pending_alerts
    DROP COLUMN IF EXISTS last_attempt_at,
    DROP COLUMN IF EXISTS last_error,
    DROP COLUMN IF EXISTS send_attempts;
