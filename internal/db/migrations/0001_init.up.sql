-- +goose Up
CREATE TABLE sources (
    id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    source_type TEXT NOT NULL CHECK (source_type IN ('aggregator_scrape','monitored_channel','crowd_submission')),
    config JSONB,
    is_active BOOLEAN DEFAULT TRUE,
    last_polled_at TIMESTAMPTZ
);

CREATE TABLE postings (
    id SERIAL PRIMARY KEY,
    source_id INTEGER REFERENCES sources(id),
    external_ref TEXT,
    fingerprint TEXT NOT NULL,
    title TEXT NOT NULL,
    company_name TEXT,
    location TEXT,
    location_type TEXT CHECK (location_type IN ('onsite','remote','hybrid','unspecified')),
    skill_tags TEXT[],
    description TEXT,
    deadline DATE,
    posted_at TIMESTAMPTZ,
    raw_payload JSONB,
    review_status TEXT NOT NULL DEFAULT 'auto_approved'
        CHECK (review_status IN ('auto_approved','pending_review','approved','rejected')),
    scam_flag_count INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT now(),
    UNIQUE (fingerprint)
);

CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    email TEXT UNIQUE NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE saved_searches (
    id SERIAL PRIMARY KEY,
    user_id INTEGER REFERENCES users(id),
    role_query TEXT,
    location_query TEXT,
    skill_tags TEXT[],
    deadline_window_days INTEGER,
    frequency TEXT CHECK (frequency IN ('daily','weekly')),
    last_alerted_at TIMESTAMPTZ,
    is_active BOOLEAN DEFAULT TRUE
);

CREATE TABLE submissions (
    id SERIAL PRIMARY KEY,
    submitted_by_user_id INTEGER REFERENCES users(id),
    raw_text TEXT NOT NULL,
    parsed_posting_id INTEGER REFERENCES postings(id),
    status TEXT DEFAULT 'unparsed' CHECK (status IN ('unparsed','parsed','rejected')),
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE pending_alerts (
    id SERIAL PRIMARY KEY,
    saved_search_id INTEGER REFERENCES saved_searches(id),
    posting_id INTEGER REFERENCES postings(id),
    created_at TIMESTAMPTZ DEFAULT now(),
    sent_at TIMESTAMPTZ
);

CREATE INDEX idx_postings_fingerprint ON postings(fingerprint);
CREATE INDEX idx_postings_deadline ON postings(deadline);
CREATE INDEX idx_saved_searches_active ON saved_searches(is_active) WHERE is_active = TRUE;

-- +goose Down
DROP TABLE pending_alerts;
DROP TABLE submissions;
DROP TABLE saved_searches;
DROP TABLE users;
DROP TABLE postings;
DROP TABLE sources;
