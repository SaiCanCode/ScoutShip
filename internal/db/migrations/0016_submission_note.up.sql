-- +goose Up
ALTER TABLE submissions ADD COLUMN note text;

-- +goose Down
ALTER TABLE submissions DROP COLUMN note;
