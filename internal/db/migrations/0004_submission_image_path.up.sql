-- +goose Up
ALTER TABLE submissions ADD COLUMN image_path TEXT;

-- +goose Down
ALTER TABLE submissions DROP COLUMN image_path;
