// Package taxonomy is the single source of truth for the fixed
// vocabulary used to classify opportunities. Every source that tags a
// posting — the Jobberman scraper, Gemini extraction, and human
// reviewers at approval time — picks from this same list, so that
// onboarding interests and scraped/Gemini-extracted postings actually
// match instead of silently returning nothing due to free-text drift.
//
// Display labels ("Mobile Development" vs. the stored mobile_development)
// are a frontend concern; the frontend hardcodes a label map keyed by
// these same constants. If this list changes, both this file and the
// frontend's label map need updating together.
package taxonomy

// Fields is the fixed vocabulary of opportunity fields.
var Fields = []string{
	"software_engineering",
	"mobile_development",
	"data_ai",
	"agriculture",
	"oil_gas",
	"finance",
	"marketing",
	"other",
}

// OpportunityTypes is the fixed vocabulary of opportunity types.
var OpportunityTypes = []string{
	"internship",
	"graduate_trainee",
	"full_time",
	"scholarship",
}

// IsValidField returns true if f is exactly one of the Fields values.
func IsValidField(f string) bool {
	for _, v := range Fields {
		if v == f {
			return true
		}
	}
	return false
}

// IsValidOpportunityType returns true if t is exactly one of the
// OpportunityTypes values.
func IsValidOpportunityType(t string) bool {
	for _, v := range OpportunityTypes {
		if v == t {
			return true
		}
	}
	return false
}
