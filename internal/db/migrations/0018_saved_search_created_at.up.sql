-- +goose Up
ALTER TABLE saved_searches ADD COLUMN created_at timestamptz NOT NULL DEFAULT now();

-- +goose Down
ALTER TABLE saved_searches DROP COLUMN created_at;
