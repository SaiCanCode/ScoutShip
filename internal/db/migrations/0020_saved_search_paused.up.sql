-- +goose Up
-- An alert can be paused. The list endpoint still returns paused alerts so
-- the person can switch them back on, so pausing is a frequency value
-- rather than the is_active flag (which filters the list).
ALTER TABLE saved_searches
    DROP CONSTRAINT saved_searches_frequency_check;
ALTER TABLE saved_searches
    ADD CONSTRAINT saved_searches_frequency_check
    CHECK (frequency IN ('daily','weekly','paused'));

-- +goose Down
ALTER TABLE saved_searches
    DROP CONSTRAINT saved_searches_frequency_check;
ALTER TABLE saved_searches
    ADD CONSTRAINT saved_searches_frequency_check
    CHECK (frequency IN ('daily','weekly'));
