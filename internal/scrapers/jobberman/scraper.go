// Package jobberman pulls listings via the Apify Jobberman actor and
// normalizes them into postings.Posting. This is the FIRST scraper to
// wire up end-to-end before adding MyJobMag or anything else â€” get one
// source working through the whole pipeline (fetch -> dedup -> store)
// before adding a second.
package jobberman

import (
	"context"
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
	Category    string `json:"category"`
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
		Description:  &item.Description,
		ReviewStatus: postings.StatusAutoApproved,
		Field:        mapJobbermanCategory(item.Category),
	}
	p.Fingerprint = postings.Fingerprint(p.CompanyName, p.Title, p.Location)
	return p
}

// mapJobbermanCategory maps Jobberman's own job-function category labels
// to the nearest taxonomy.Fields value. Best-effort: returns nil rather than
// guessing when no category maps cleanly — a wrong guess actively misleads
// someone's feed, a null at least doesn't.
func mapJobbermanCategory(category string) *string {
	c := strings.TrimSpace(strings.ToLower(category))
	mapping := map[string]string{
		// Software engineering / IT
		"software engineering":   "software_engineering",
		"software development":   "software_engineering",
		"it":                     "software_engineering",
		"information technology": "software_engineering",
		"engineering":            "software_engineering",
		"developer":              "software_engineering",
		"programming":            "software_engineering",
		// Mobile development
		"mobile development": "mobile_development",
		"mobile":             "mobile_development",
		// Data / AI
		"data":                    "data_ai",
		"data science":            "data_ai",
		"data analysis":           "data_ai",
		"artificial intelligence": "data_ai",
		"ai":                      "data_ai",
		"machine learning":        "data_ai",
		// Agriculture
		"agriculture": "agriculture",
		"farming":     "agriculture",
		"agronomy":    "agriculture",
		// Oil & gas
		"oil & gas":   "oil_gas",
		"oil and gas": "oil_gas",
		"petroleum":   "oil_gas",
		"energy":      "oil_gas",
		// Finance
		"finance":    "finance",
		"accounting": "finance",
		"banking":    "finance",
		"insurance":  "finance",
		// Marketing
		"marketing":        "marketing",
		"advertising":      "marketing",
		"communications":   "marketing",
		"public relations": "marketing",
		// Other / catch-all
		"other":         "other",
		"miscellaneous": "other",
	}
	if v, ok := mapping[c]; ok {
		return &v
	}
	// No clean mapping — leave null rather than guess wrong.
	return nil
}
