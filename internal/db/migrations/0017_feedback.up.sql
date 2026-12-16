-- +goose Up
CREATE TABLE feedback (
  id bigserial PRIMARY KEY,
  user_id bigint NOT NULL REFERENCES users(id),
  message text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_feedback_created_at ON feedback (created_at);

-- +goose Down
DROP INDEX IF EXISTS idx_feedback_created_at;
DROP TABLE IF EXISTS feedback;
