-- +goose Up
CREATE TABLE otp_codes (
    id            SERIAL PRIMARY KEY,
    email         TEXT NOT NULL,
    code_hash     TEXT NOT NULL,
    used_at       TIMESTAMPTZ,
    attempts      INT NOT NULL DEFAULT 0,
    locked_until  TIMESTAMPTZ,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at    TIMESTAMPTZ NOT NULL
);

CREATE INDEX idx_otp_codes_email ON otp_codes (email);

-- +goose Down
DROP TABLE otp_codes;
