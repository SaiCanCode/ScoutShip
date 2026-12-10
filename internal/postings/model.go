package postings

import (
	"crypto/sha256"
	"encoding/hex"
	"strings"
	"time"
)

type ReviewStatus string

const (
	StatusAutoApproved ReviewStatus = "auto_approved"
	StatusPending      ReviewStatus = "pending_review"
	StatusApproved     ReviewStatus = "approved"
	StatusRejected     ReviewStatus = "rejected"
)

type LocationType string

const (
	LocationOnsite  LocationType = "onsite"
	LocationRemote  LocationType = "remote"
	LocationHybrid  LocationType = "hybrid"
	LocationUnknown LocationType = "unspecified"
)

// SourceTypeCrowdSubmission names the sources row crowd-submission
// postings point at (see sources.source_type in migration 0001).
const SourceTypeCrowdSubmission = "crowd_submission"

// Fingerprint is the dedup key discussed earlier — normalized so the
// same job from different sources (or a crowd submission and a scrape
// of the same posting) collapses to one row via the DB's UNIQUE
// constraint + Upsert's ON CONFLICT DO NOTHING. Lived in the jobberman
// scraper initially; moved here when crowd-submission approval needed
// to build postings rows too. Scraper callers are updated to reuse it.
func Fingerprint(company, title, location string) string {
	key := strings.ToLower(strings.Join([]string{
		strings.TrimSpace(company),
		strings.TrimSpace(title),
		strings.TrimSpace(location),
	}, "|"))
	key = strings.Join(strings.Fields(key), " ") // collapse whitespace
	sum := sha256.Sum256([]byte(key))
	return hex.EncodeToString(sum[:])
}

type Posting struct {
	ID              int64
	SourceID        int64
	ExternalRef     string
	Fingerprint     string
	Title           string
	CompanyName     string
	Location        string
	LocationType    *LocationType
	SkillTags       []string
	Description     *string
	Deadline        *time.Time
	PostedAt        *time.Time
	ReviewStatus    ReviewStatus
	ScamFlagCount   int
	CreatedAt       time.Time
	Field           *string
	OpportunityType *string
}
