package taxonomy

import "testing"

func TestIsValidField(t *testing.T) {
	for _, f := range Fields {
		if !IsValidField(f) {
			t.Errorf("IsValidField(%q) = false, want true", f)
		}
	}
	// Invalid values must return false.
	for _, bad := range []string{"", "engineering", "Mobile Development", "SOFTWARE_ENGINEERING", "it", "data science"} {
		if IsValidField(bad) {
			t.Errorf("IsValidField(%q) = true, want false", bad)
		}
	}
}

func TestIsValidOpportunityType(t *testing.T) {
	for _, ot := range OpportunityTypes {
		if !IsValidOpportunityType(ot) {
			t.Errorf("IsValidOpportunityType(%q) = false, want true", ot)
		}
	}
	// Invalid values must return false.
	for _, bad := range []string{"", "job", "Full Time", "FULL_TIME", "contract", "part_time"} {
		if IsValidOpportunityType(bad) {
			t.Errorf("IsValidOpportunityType(%q) = true, want false", bad)
		}
	}
}
