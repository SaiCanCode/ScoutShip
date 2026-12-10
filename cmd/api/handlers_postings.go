package main

import (
	"encoding/base64"
	"net/http"
	"strconv"
	"strings"

	"github.com/SaiCanCode/scoutship/internal/postings"
)

// postingResponse is the JSON shape returned by GET /postings and
// GET /postings/{id}. Fields that are NULL in the DB are omitted.
type postingResponse struct {
	ID              int64    `json:"id"`
	SourceID        int64    `json:"source_id"`
	ExternalRef     string   `json:"external_ref"`
	Fingerprint     string   `json:"fingerprint"`
	Title           string   `json:"title"`
	CompanyName     string   `json:"company_name"`
	Location        string   `json:"location"`
	LocationType    string   `json:"location_type,omitempty"`
	SkillTags       []string `json:"skill_tags"`
	Description     *string  `json:"description,omitempty"`
	Deadline        string   `json:"deadline,omitempty"`
	PostedAt        string   `json:"posted_at,omitempty"`
	ReviewStatus    string   `json:"review_status"`
	ScamFlagCount   int      `json:"scam_flag_count"`
	CreatedAt       string   `json:"created_at"`
	Field           string   `json:"field,omitempty"`
	OpportunityType string   `json:"opportunity_type,omitempty"`
}

func postingToResponse(p postings.Posting) postingResponse {
	r := postingResponse{
		ID:             p.ID,
		SourceID:       p.SourceID,
		ExternalRef:    p.ExternalRef,
		Fingerprint:    p.Fingerprint,
		Title:          p.Title,
		CompanyName:    p.CompanyName,
		Location:       p.Location,
		SkillTags:      p.SkillTags,
		Description:    p.Description,
		ReviewStatus:   string(p.ReviewStatus),
		ScamFlagCount:  p.ScamFlagCount,
		CreatedAt:      p.CreatedAt.Format("2006-01-02T15:04:05Z07:00"),
	}
	if p.LocationType != nil {
		r.LocationType = string(*p.LocationType)
	}
	r.Description = p.Description
	if p.Deadline != nil {
		r.Deadline = p.Deadline.Format("2006-01-02")
	}
	if p.PostedAt != nil {
		r.PostedAt = p.PostedAt.Format("2006-01-02T15:04:05Z07:00")
	}
	if p.Field != nil {
		r.Field = *p.Field
	}
	if p.OpportunityType != nil {
		r.OpportunityType = *p.OpportunityType
	}
	return r
}

// encodeCursor builds a base64 cursor from a created_at timestamp and id.
func encodeCursor(createdAt string, id int64) string {
	raw := createdAt + "|" + strconv.FormatInt(id, 10)
	return base64.StdEncoding.EncodeToString([]byte(raw))
}

// handleSearchPostings implements GET /postings with orthogonal filters:
// role, location (substring), type, field (exact, taxonomy-validated),
// limit (default 20, max 100), and cursor (keyset pagination).
// All provided params are ANDed together. Rate limited by IP (unchanged).
func handleSearchPostings(pr *postings.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		q := req.URL.Query()
		roleQuery := strings.TrimSpace(q.Get("role"))
		locationQuery := strings.TrimSpace(q.Get("location"))

		var skillTags []string
		if tags := q.Get("skill_tags"); tags != "" {
			skillTags = strings.Split(tags, ",")
			for i := range skillTags {
				skillTags[i] = strings.TrimSpace(skillTags[i])
			}
		}

		postingType := strings.TrimSpace(q.Get("type"))
		field := strings.TrimSpace(q.Get("field"))

		limit := 20
		if v := q.Get("limit"); v != "" {
			n, err := strconv.Atoi(v)
			if err != nil || n < 1 || n > 100 {
				http.Error(w, "limit must be an integer between 1 and 100", http.StatusBadRequest)
				return
			}
			limit = n
		}

		opts := postings.SearchOptions{
			Type:   postingType,
			Field:  field,
			Limit:  limit,
			Cursor: q.Get("cursor"),
		}

		items, err := pr.Search(req.Context(), roleQuery, locationQuery, skillTags, opts)
		if err != nil {
			http.Error(w, "could not search postings", http.StatusInternalServerError)
			return
		}
		if items == nil {
			items = []postings.Posting{}
		}

		resp := make([]postingResponse, 0, len(items))
		var lastCursor string
		for _, p := range items {
			resp = append(resp, postingToResponse(p))
			lastCursor = encodeCursor(
				p.CreatedAt.Format("2006-01-02T15:04:05Z07:00"),
				p.ID,
			)
		}

		// Include a next-cursor hint when the page is full so the client
		// can fetch the following page.
		w.Header().Set("Content-Type", "application/json")
		if len(resp) == limit {
			w.Header().Set("X-Next-Cursor", lastCursor)
		}
		writeJSON(w, http.StatusOK, resp)
	}
}

// handleGetPosting implements GET /postings/{id} — returns the full posting
// record, or 404 if it doesn't exist or isn't visible (reviewed only).
func handleGetPosting(pr *postings.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid posting id", http.StatusBadRequest)
			return
		}

		p, err := pr.FindByID(req.Context(), id)
		if err != nil {
			http.Error(w, "posting not found", http.StatusNotFound)
			return
		}
		// Only auto_approved and approved postings are publicly visible.
		if p.ReviewStatus != postings.StatusAutoApproved && p.ReviewStatus != postings.StatusApproved {
			http.Error(w, "posting not found", http.StatusNotFound)
			return
		}

		writeJSON(w, http.StatusOK, postingToResponse(*p))
	}
}
