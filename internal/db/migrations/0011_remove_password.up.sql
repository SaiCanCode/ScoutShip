-- +goose Up
ALTER TABLE users DROP COLUMN password_hash;

-- +goose Down
ALTER TABLE users ADD COLUMN password TEXT NOT NULL DEFAULT '';
