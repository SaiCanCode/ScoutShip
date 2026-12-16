-- +goose Up
-- Gemini's structured extraction (title/company/location/deadline/skill
-- tags) is captured once at submission time and frozen here, so the
-- approve flow builds the postings row from exactly what the reviewer
-- saw — no second Gemini call, no drift. Null for text-only submissions
-- where Gemini never ran.
ALTER TABLE submissions ADD COLUMN parsed_fields JSONB;

-- +goose Down
ALTER TABLE submissions DROP COLUMN parsed_fields;
