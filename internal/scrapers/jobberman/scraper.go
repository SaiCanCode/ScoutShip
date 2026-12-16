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
	"html"
	"io"
	"net/http"
	"regexp"
	"strconv"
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
	Title          string     `json:"title"`
	Company        string     `json:"company"`
	Location       string     `json:"location"`
	Description    string     `json:"description"`
	URL            string     `json:"url"`
	PostedDate     string     `json:"postedDate"`
	Deadline       string     `json:"deadline"`
	Category       string     `json:"category"`
	JobType        string     `json:"jobType"`
	EmploymentType string     `json:"employmentType"`
	Skills         stringList `json:"skills"`
	Tags           stringList `json:"tags"`
}

// stringList accepts either a JSON array of strings or a single
// comma-separated string, because the actor is not consistent about which it
// emits. Anything else is ignored rather than failing the whole batch: one
// odd skills value must not cost us every posting in the run.
type stringList []string

func (s *stringList) UnmarshalJSON(b []byte) error {
	if len(b) == 0 || string(b) == "null" {
		return nil
	}
	var arr []string
	if err := json.Unmarshal(b, &arr); err == nil {
		*s = arr
		return nil
	}
	var one string
	if err := json.Unmarshal(b, &one); err == nil {
		for _, part := range strings.Split(one, ",") {
			if v := strings.TrimSpace(part); v != "" {
				*s = append(*s, v)
			}
		}
	}
	return nil
}

type Client struct {
	cfg        Config
	httpClient *http.Client
	// retryDelay is a field so tests can retry without sleeping.
	retryDelay time.Duration
}

// maxResponseBytes caps how much of an actor response is buffered. A
// sync actor run returns a dataset, not a stream, and 10 MB is already far
// beyond a day's postings for this source.
const maxResponseBytes = 10 << 20

func New(cfg Config) *Client {
	return &Client{
		cfg: cfg,
		// Sync actor runs take minutes, not seconds. 30s guaranteed a
		// timeout on every real run.
		httpClient: &http.Client{Timeout: 120 * time.Second},
		retryDelay: 2 * time.Second,
	}
}

// Fetch calls the Apify actor and returns normalized Posting structs,
// ready for Repository.Upsert. It does not write to the DB itself â€”
// keep scraping and persistence separate so scrapers stay testable.
func (c *Client) Fetch(ctx context.Context) ([]postings.Posting, error) {
	raw, err := c.fetchListings(ctx)
	if err != nil {
		return nil, err
	}

	out := make([]postings.Posting, 0, len(raw))
	for _, item := range raw {
		out = append(out, normalize(item, c.cfg.SourceID))
	}
	return out, nil
}

// fetchListings retries once on a network error or 5xx. A 4xx is not
// retried: a bad token or wrong actor URL will not fix itself, and retrying
// only doubles the load.
func (c *Client) fetchListings(ctx context.Context) ([]apifyListing, error) {
	var lastErr error
	for attempt := 0; attempt < 2; attempt++ {
		if attempt > 0 {
			select {
			case <-time.After(c.retryDelay):
			case <-ctx.Done():
				return nil, ctx.Err()
			}
		}
		items, retryable, err := c.fetchOnce(ctx)
		if err == nil {
			return items, nil
		}
		lastErr = err
		if !retryable {
			break
		}
	}
	return nil, lastErr
}

func (c *Client) fetchOnce(ctx context.Context) ([]apifyListing, bool, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, c.cfg.ApifyActorRunURL, nil)
	if err != nil {
		return nil, false, err
	}
	req.Header.Set("Authorization", "Bearer "+c.cfg.ApifyToken)

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return nil, true, fmt.Errorf("calling apify: %w", err)
	}
	defer resp.Body.Close()

	data, err := io.ReadAll(io.LimitReader(resp.Body, maxResponseBytes+1))
	if err != nil {
		return nil, true, fmt.Errorf("reading apify response: %w", err)
	}
	if len(data) > maxResponseBytes {
		return nil, false, fmt.Errorf("apify response exceeds %d bytes", maxResponseBytes)
	}

	// A non-2xx body is usually HTML or a JSON error envelope, so decoding
	// it as a listing array produced a confusing "unexpected EOF" instead
	// of the actual status. Report the status and a snippet.
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		snippet := strings.TrimSpace(string(data))
		if len(snippet) > 300 {
			snippet = snippet[:300] + "..."
		}
		return nil, resp.StatusCode >= 500,
			fmt.Errorf("apify: %s: %s", resp.Status, snippet)
	}

	var raw []apifyListing
	if err := json.Unmarshal(data, &raw); err != nil {
		return nil, false, fmt.Errorf("decoding apify response: %w", err)
	}
	return raw, false, nil
}

func normalize(item apifyListing, sourceID int64) postings.Posting {
	title := strings.TrimSpace(item.Title)
	company := strings.TrimSpace(item.Company)
	location := strings.TrimSpace(item.Location)

	// Descriptions arrive as HTML from the actor. Storing the markup means
	// the app shows "<p>" as text, so strip it once, here, at the boundary.
	// Empty after stripping stays NULL rather than becoming "".
	descText := stripHTML(item.Description)
	var description *string
	if descText != "" {
		description = &descText
	}

	p := postings.Posting{
		SourceID:        sourceID,
		ExternalRef:     item.URL,
		Title:           title,
		CompanyName:     company,
		Location:        location,
		LocationType:    inferLocationType(location),
		SkillTags:       mergeSkills(item.Skills, item.Tags),
		Description:     description,
		Deadline:        parseLooseDate(item.Deadline),
		PostedAt:        parseLooseDate(item.PostedDate),
		ReviewStatus:    postings.StatusAutoApproved,
		Field:           mapJobbermanCategory(item.Category),
		OpportunityType: mapOpportunityType(item.JobType, item.EmploymentType),
	}
	p.Fingerprint = postings.Fingerprint(p.CompanyName, p.Title, p.Location)
	return p
}

// tagRE matches any HTML tag, including one spanning a newline.
var tagRE = regexp.MustCompile(`(?s)<[^>]*>`)

// stripHTML removes markup and resolves entities, then collapses the
// whitespace that block tags leave behind. It is deliberately not an HTML
// parser: the goal is readable plain text in a database column, not fidelity.
func stripHTML(s string) string {
	if strings.TrimSpace(s) == "" {
		return ""
	}
	plain := html.UnescapeString(tagRE.ReplaceAllString(s, " "))
	return strings.Join(strings.Fields(plain), " ")
}

// inferLocationType reads the location string, since the actor has no
// structured work-mode field. Hybrid is checked before remote: "Lagos
// (Hybrid, remote-friendly)" is a hybrid role, not a remote one.
func inferLocationType(location string) *postings.LocationType {
	l := strings.ToLower(location)
	var t postings.LocationType
	switch {
	case strings.Contains(l, "hybrid"):
		t = postings.LocationHybrid
	case strings.Contains(l, "remote"),
		strings.Contains(l, "work from home"),
		strings.Contains(l, "work-from-home"),
		strings.Contains(l, "anywhere"):
		t = postings.LocationRemote
	case strings.TrimSpace(location) != "":
		t = postings.LocationOnsite
	default:
		t = postings.LocationUnknown
	}
	return &t
}

// mapOpportunityType maps free-text job types onto the taxonomy vocabulary.
// Returns nil rather than guessing, for the same reason
// mapJobbermanCategory does: a wrong type silently hides a posting from
// someone's filters, a null does not.
func mapOpportunityType(values ...string) *string {
	for _, raw := range values {
		s := strings.ToLower(strings.TrimSpace(raw))
		s = strings.NewReplacer("-", " ", "_", " ").Replace(s)
		if s == "" {
			continue
		}
		var t string
		switch {
		case containsWord(s, "internship") || containsWord(s, "intern"):
			t = "internship"
		case containsWord(s, "graduate") || containsWord(s, "trainee") || containsWord(s, "nysc"):
			t = "graduate_trainee"
		case containsWord(s, "scholarship"):
			t = "scholarship"
		case containsWord(s, "full") && containsWord(s, "time"),
			containsWord(s, "fulltime"),
			containsWord(s, "permanent"):
			t = "full_time"
		default:
			continue
		}
		return &t
	}
	return nil
}

// containsWord matches w against whitespace-separated tokens, so "intern"
// does not match "internal audit".
func containsWord(s, w string) bool {
	for _, tok := range strings.Fields(s) {
		if tok == w {
			return true
		}
	}
	return false
}

// mergeSkills combines the actor's two tag-ish fields, trimming blanks and
// dropping case-insensitive duplicates while keeping the first spelling.
func mergeSkills(lists ...stringList) []string {
	seen := make(map[string]struct{})
	var out []string
	for _, list := range lists {
		for _, raw := range list {
			v := strings.TrimSpace(raw)
			if v == "" {
				continue
			}
			key := strings.ToLower(v)
			if _, dup := seen[key]; dup {
				continue
			}
			seen[key] = struct{}{}
			out = append(out, v)
		}
	}
	return out
}

// parseLooseDate accepts the handful of shapes the actor returns and
// returns nil for anything it cannot read. Nil is the honest answer: a
// fabricated deadline would filter a real posting out of someone's feed.
func parseLooseDate(raw string) *time.Time {
	s := strings.TrimSpace(raw)
	if s == "" {
		return nil
	}
	layouts := []string{
		time.RFC3339,
		"2006-01-02T15:04:05",
		"2006-01-02 15:04:05",
		"2006-01-02",
		"02/01/2006",
		"02-01-2006",
		"2 January 2006",
		"02 January 2006",
		"January 2, 2006",
		"Jan 2, 2006",
		"2 Jan 2006",
	}
	for _, layout := range layouts {
		if t, err := time.Parse(layout, s); err == nil {
			return &t
		}
	}
	// Some runs return epoch millis as a string.
	if ms, err := strconv.ParseInt(s, 10, 64); err == nil {
		if ms > 1e12 {
			ms /= 1000
		}
		t := time.Unix(ms, 0).UTC()
		return &t
	}
	return nil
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
