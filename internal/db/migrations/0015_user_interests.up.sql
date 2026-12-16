-- +goose Up
ALTER TABLE users
  ADD COLUMN interested_types text[] NOT NULL DEFAULT '{}',
  ADD COLUMN interested_fields text[] NOT NULL DEFAULT '{}',
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE users
  ADD CONSTRAINT chk_interested_types
    CHECK (interested_types <@ ARRAY['internship','graduate_trainee','full_time','scholarship']::text[]),
  ADD CONSTRAINT chk_interested_fields
    CHECK (interested_fields <@ ARRAY['software_engineering','mobile_development','data_ai','agriculture','oil_gas','finance','marketing','other']::text[]);

-- +goose Down
ALTER TABLE users
  DROP CONSTRAINT IF EXISTS chk_interested_fields,
  DROP CONSTRAINT IF EXISTS chk_interested_types,
  DROP COLUMN updated_at,
  DROP COLUMN interested_fields,
  DROP COLUMN interested_types;
