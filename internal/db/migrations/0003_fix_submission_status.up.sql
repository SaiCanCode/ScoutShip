-- +goose Up
UPDATE submissions SET status = 'pending_review' WHERE status IN ('unparsed', 'parsed');

ALTER TABLE submissions DROP CONSTRAINT submissions_status_check;
ALTER TABLE submissions ALTER COLUMN status SET DEFAULT 'pending_review';
ALTER TABLE submissions ADD CONSTRAINT submissions_status_check
    CHECK (status IN ('pending_review', 'approved', 'rejected'));

-- +goose Down
ALTER TABLE submissions DROP CONSTRAINT submissions_status_check;
ALTER TABLE submissions ALTER COLUMN status SET DEFAULT 'unparsed';
ALTER TABLE submissions ADD CONSTRAINT submissions_status_check
    CHECK (status IN ('unparsed', 'parsed', 'rejected'));