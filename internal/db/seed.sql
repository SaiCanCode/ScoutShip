-- Run once after migrations. Keep source_id values stable — worker
-- code (cmd/worker/main.go) currently hardcodes SourceID: 1 for Jobberman.
INSERT INTO sources (id, name, source_type, is_active)
VALUES (1, 'Jobberman', 'aggregator_scrape', TRUE)
ON CONFLICT (id) DO NOTHING;

SELECT setval('sources_id_seq', (SELECT MAX(id) FROM sources));
