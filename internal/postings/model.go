package postings

import "time"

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

type Posting struct {
	ID            int64
	SourceID      int64
	ExternalRef   string
	Fingerprint   string
	Title         string
	CompanyName   string
	Location      string
	LocationType  LocationType
	SkillTags     []string
	Description   string
	Deadline      *time.Time
	PostedAt      *time.Time
	ReviewStatus  ReviewStatus
	ScamFlagCount int
	CreatedAt     time.Time
}
