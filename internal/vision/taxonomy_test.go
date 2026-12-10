package vision

import (
	"testing"

	"github.com/SaiCanCode/scoutship/internal/taxonomy"
)

// TestParseResponseNullsInvalidTaxonomyValues confirms that Gemini output
// containing a field or opportunity_type NOT in the taxonomy is nulled
// out server-side rather than stored as-is.
func TestParseResponseNullsInvalidTaxonomyValues(t *testing.T) {
	body := geminiEnvelope(`{"title":"Software Engineer","company":"TechCo","location":"Lagos","deadline":"2026-12-31","skill_tags":["go"],"summary":"A role.","field":"not_a_real_field","opportunity_type":"contract_role"}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Field != "" {
		t.Fatalf("Field = %q, want empty (invalid taxonomy value nulled out)", fields.Field)
	}
	if fields.OpportunityType != "" {
		t.Fatalf("OpportunityType = %q, want empty (invalid taxonomy value nulled out)", fields.OpportunityType)
	}
}

// TestParseResponseKeepsValidTaxonomyValues confirms valid taxonomy values
// pass through unchanged.
func TestParseResponseKeepsValidTaxonomyValues(t *testing.T) {
	body := geminiEnvelope(`{"title":"Software Engineer","company":"TechCo","location":"Lagos","deadline":"2026-12-31","skill_tags":["go"],"summary":"A role.","field":"mobile_development","opportunity_type":"internship"}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Field != "mobile_development" {
		t.Fatalf("Field = %q, want mobile_development", fields.Field)
	}
	if fields.OpportunityType != "internship" {
		t.Fatalf("OpportunityType = %q, want internship", fields.OpportunityType)
	}
}

// TestParseResponseFieldWhitespaceTrimmed confirms whitespace around a
// valid field is trimmed and still validated.
func TestParseResponseFieldWhitespaceTrimmed(t *testing.T) {
	body := geminiEnvelope(`{"title":"Role","company":"Co","location":"","deadline":"","skill_tags":[],"summary":"","field":"  software_engineering  ","opportunity_type":"  full_time  "}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Field != "software_engineering" {
		t.Fatalf("Field = %q, want software_engineering (whitespace trimmed)", fields.Field)
	}
	if fields.OpportunityType != "full_time" {
		t.Fatalf("OpportunityType = %q, want full_time (whitespace trimmed)", fields.OpportunityType)
	}
}

// TestTaxonomyConstantsUsed confirms taxonomy constants are recognized.
func TestTaxonomyConstantsUsed(t *testing.T) {
	for _, f := range taxonomy.Fields {
		if !taxonomy.IsValidField(f) {
			t.Errorf("taxonomy.IsValidField(%q) should be true", f)
		}
	}
	for _, ot := range taxonomy.OpportunityTypes {
		if !taxonomy.IsValidOpportunityType(ot) {
			t.Errorf("taxonomy.IsValidOpportunityType(%q) should be true", ot)
		}
	}
}
