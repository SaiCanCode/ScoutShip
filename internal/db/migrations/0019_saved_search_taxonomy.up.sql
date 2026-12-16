-- +goose Up
-- Alerts let a person save a search by field, type and location. The
-- columns mirror the taxonomy vocabulary used by postings so a saved
-- alert can be matched exactly instead of by free-text role query.
ALTER TABLE saved_searches
    ADD COLUMN field TEXT,
    ADD COLUMN opportunity_type TEXT;

ALTER TABLE saved_searches ADD CONSTRAINT saved_searches_field_check
    CHECK (field IS NULL OR field IN ('software_engineering','mobile_development','data_ai','agriculture','oil_gas','finance','marketing','other'));
ALTER TABLE saved_searches ADD CONSTRAINT saved_searches_opportunity_type_check
    CHECK (opportunity_type IS NULL OR opportunity_type IN ('internship','graduate_trainee','full_time','scholarship'));

-- +goose Down
ALTER TABLE saved_searches DROP CONSTRAINT saved_searches_opportunity_type_check;
ALTER TABLE saved_searches DROP CONSTRAINT saved_searches_field_check;
ALTER TABLE saved_searches DROP COLUMN opportunity_type;
ALTER TABLE saved_searches DROP COLUMN field;
