package jobberman

import (
	"testing"

	"github.com/SaiCanCode/scoutship/internal/taxonomy"
)

func TestMapJobbermanCategoryKnown(t *testing.T) {
	cases := []struct {
		category string
		want     string
	}{
		{"Software Engineering", "software_engineering"},
		{"IT", "software_engineering"},
		{"Mobile Development", "mobile_development"},
		{"Data Science", "data_ai"},
		{"AI", "data_ai"},
		{"Agriculture", "agriculture"},
		{"Oil & Gas", "oil_gas"},
		{"Finance", "finance"},
		{"Marketing", "marketing"},
		{"Other", "other"},
	}
	for _, c := range cases {
		got := mapJobbermanCategory(c.category)
		if got == nil {
			t.Fatalf("mapJobbermanCategory(%q) = nil, want %q", c.category, c.want)
		}
		if *got != c.want {
			t.Errorf("mapJobbermanCategory(%q) = %q, want %q", c.category, *got, c.want)
		}
	}
}

func TestMapJobbermanCategoryCaseInsensitive(t *testing.T) {
	// "SOFTWARE ENGINEERING" should map the same as "Software Engineering".
	got := mapJobbermanCategory("SOFTWARE ENGINEERING")
	if got == nil || *got != "software_engineering" {
		t.Errorf("mapJobbermanCategory(%q) = %v, want software_engineering", "SOFTWARE ENGINEERING", got)
	}
	got = mapJobbermanCategory("  Mobile Development  ")
	if got == nil || *got != "mobile_development" {
		t.Errorf("mapJobbermanCategory(%q) = %v, want mobile_development", "  Mobile Development  ", got)
	}
}

func TestMapJobbermanCategoryUnknownReturnsNil(t *testing.T) {
	// Unknown categories must return nil — never guess wrong.
	for _, c := range []string{"", "something weird", "Construction", "Hospitality", "Retail"} {
		if got := mapJobbermanCategory(c); got != nil {
			t.Errorf("mapJobbermanCategory(%q) = %v, want nil (unknown category)", c, got)
		}
	}
}

func TestMapJobbermanCategoryReturnsTaxonomyValue(t *testing.T) {
	// Every non-nil return value must be a valid taxonomy.Fields entry.
	sampleCategories := []string{
		"Software Engineering", "Mobile Development", "Data Science",
		"Agriculture", "Oil & Gas", "Finance", "Marketing", "Other",
		"IT", "AI", "Banking",
	}
	for _, c := range sampleCategories {
		got := mapJobbermanCategory(c)
		if got != nil && !taxonomy.IsValidField(*got) {
			t.Errorf("mapJobbermanCategory(%q) = %q, not a valid taxonomy field", c, *got)
		}
	}
}
