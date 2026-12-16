-- +goose Up
-- One alert per (saved search, posting). Without this, EnqueueMatches'
-- ON CONFLICT DO NOTHING has no arbiter to conflict on, so every scrape
-- re-inserts every match. Safe to add now: the table is empty.
ALTER TABLE pending_alerts
    ADD CONSTRAINT pending_alerts_search_posting_key
    UNIQUE (saved_search_id, posting_id);

-- FetchDue only ever wants unsent rows, newest first. A partial index keeps
-- that scan cheap as the table grows.
CREATE INDEX idx_pending_alerts_unsent
    ON pending_alerts (created_at)
    WHERE sent_at IS NULL;

-- +goose Down
DROP INDEX IF EXISTS idx_pending_alerts_unsent;
ALTER TABLE pending_alerts
    DROP CONSTRAINT IF EXISTS pending_alerts_search_posting_key;
