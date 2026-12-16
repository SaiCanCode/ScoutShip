-- +goose Up
ALTER TABLE users
    ADD COLUMN role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user','reviewer','admin')),
    ADD COLUMN can_repost BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE submissions
    ADD COLUMN image_phash TEXT,
    ADD COLUMN reviewed_by INTEGER REFERENCES users(id),
    ADD COLUMN reviewed_at TIMESTAMPTZ;

ALTER TABLE postings
    ADD COLUMN reposted_by INTEGER REFERENCES users(id),
    ADD COLUMN reposted_at TIMESTAMPTZ;

-- Perceptual hash matches are approximate (Hamming distance), so this
-- index supports a prefix/equality fast-path only; the actual
-- near-duplicate check still needs an application-level distance
-- comparison against candidates this index surfaces.
CREATE INDEX idx_submissions_image_phash ON submissions(image_phash) WHERE image_phash IS NOT NULL;

-- +goose Down
DROP INDEX idx_submissions_image_phash;
ALTER TABLE postings DROP COLUMN reposted_by, DROP COLUMN reposted_at;
ALTER TABLE submissions DROP COLUMN image_phash, DROP COLUMN reviewed_by, DROP COLUMN reviewed_at;
ALTER TABLE users DROP COLUMN role, DROP COLUMN can_repost;
