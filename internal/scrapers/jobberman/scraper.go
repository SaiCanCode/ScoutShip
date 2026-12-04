// Package jobberman pulls listings via the Apify Jobberman actor and
// normalizes them into postings.Posting. This is the FIRST scraper to
// wire up end-to-end before adding MyJobMag or anything else â€” get one
// source working through the whole pipeline (fetch -> dedup -> store)
// before adding a second.
package jobberman

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/postings"
)

type Config struct {
	ApifyActorRunURL string // e.g. https://api.apify.com/v2/acts/<actor>/run-sync-get-dataset-items
	ApifyToken       string
	SourceID         int64
}

type apifyListing struct {
	Title       string `json:"title"`
	Company     string `json:"company"`
	Location    string `json:"location"`
	Description string `json:"description"`
	URL         string `json:"url"`
	PostedDate  string `json:"postedDate"`
	Deadline    string `json:"deadline"`
}

type Client struct {
	cfg        Config
	httpClient *http.Client
}

func New(cfg Config) *Client {
	return &Client{cfg: cfg, httpClient: &http.Client{Timeout: 30 * time.Second}}
}

// Fetch calls the Apify actor and returns normalized Posting structs,
// ready for Repository.Upsert. It does not write to the DB itself â€”
// keep scraping and persistence separate so scrapers stay testable.
func (c *Client) Fetch(ctx context.Context) ([]postings.Posting, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.cfg.ApifyActorRunURL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Authorization", "Bearer "+c.cfg.ApifyToken)

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("calling apify: %w", err)
	}
	defer resp.Body.Close()

	var raw []apifyListing
	if err := json.NewDecoder(resp.Body).Decode(&raw); err != nil {
		return nil, fmt.Errorf("decoding apify response: %w", err)
	}

	out := make([]postings.Posting, 0, len(raw))
	for _, item := range raw {
		out = append(out, normalize(item, c.cfg.SourceID))
	}
	return out, nil
}

func normalize(item apifyListing, sourceID int64) postings.Posting {
	p := postings.Posting{
		SourceID:     sourceID,
		ExternalRef:  item.URL,
		Title:        strings.TrimSpace(item.Title),
		CompanyName:  strings.TrimSpace(item.Company),
		Location:     strings.TrimSpace(item.Location),
		Description:  item.Description,
		ReviewStatus: postings.StatusAutoApproved,
	}
	p.Fingerprint = fingerprint(p.CompanyName, p.Title, p.Location)
	return p
}

// fingerprint is the dedup key discussed earlier â€” normalized so the
// same job from different sources (or re-scraped later) collapses to
// one row via the DB's UNIQUE constraint + ON CONFLICT DO NOTHING.
func fingerprint(company, title, location string) string {
	key := strings.ToLower(strings.Join([]string{company, title, location}, "|"))
	key = strings.Join(strings.Fields(key), " ") // collapse whitespace
	sum := sha256.Sum256([]byte(key))
	return hex.EncodeToString(sum[:])
}
