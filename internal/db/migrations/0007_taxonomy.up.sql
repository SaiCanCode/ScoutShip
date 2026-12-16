-- +goose Up
ALTER TABLE users
    ADD COLUMN interest_fields TEXT[] NOT NULL DEFAULT '{}',
    ADD COLUMN interest_types TEXT[] NOT NULL DEFAULT '{}';

ALTER TABLE users ADD CONSTRAINT users_interest_fields_check
    CHECK (interest_fields <@ ARRAY['software_engineering','mobile_development','data_ai','agriculture','oil_gas','finance','marketing','other']::text[]);
ALTER TABLE users ADD CONSTRAINT users_interest_types_check
    CHECK (interest_types <@ ARRAY['internship','graduate_trainee','full_time','scholarship']::text[]);

ALTER TABLE postings
    ADD COLUMN field TEXT,
    ADD COLUMN opportunity_type TEXT;

ALTER TABLE postings ADD CONSTRAINT postings_field_check
    CHECK (field IS NULL OR field IN ('software_engineering','mobile_development','data_ai','agriculture','oil_gas','finance','marketing','other'));
ALTER TABLE postings ADD CONSTRAINT postings_opportunity_type_check
    CHECK (opportunity_type IS NULL OR opportunity_type IN ('internship','graduate_trainee','full_time','scholarship'));

-- +goose Down
ALTER TABLE postings DROP CONSTRAINT postings_field_check, DROP CONSTRAINT postings_opportunity_type_check;
ALTER TABLE postings DROP COLUMN field, DROP COLUMN opportunity_type;
ALTER TABLE users DROP CONSTRAINT users_interest_fields_check, DROP CONSTRAINT users_interest_types_check;
ALTER TABLE users DROP COLUMN interest_fields, DROP COLUMN interest_types;
