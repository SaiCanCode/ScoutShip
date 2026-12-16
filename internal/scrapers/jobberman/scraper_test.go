package jobberman

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/SaiCanCode/scoutship/internal/postings"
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

// TestNormalizeKeepsParsedFields pins the fields that used to be parsed and
// then dropped on the floor: deadline, posted date, skills, location type and
// opportunity type. Each one is a filter the Browse screen can apply, so
// losing it means a real posting never appears for the person searching for
// it.
func TestNormalizeKeepsParsedFields(t *testing.T) {
	raw := []byte(`{
		"title": "  Backend Engineer  ",
		"company": " Acme ",
		"location": "Lagos, Nigeria (Hybrid)",
		"description": "Build things",
		"url": "https://example.test/job/1",
		"postedDate": "2026-01-15",
		"deadline": "2026-02-28",
		"category": "Software Engineering",
		"jobType": "Full-time",
		"skills": ["Go", "PostgreSQL", "go", "  "]
	}`)

	var item apifyListing
	if err := json.Unmarshal(raw, &item); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	p := normalize(item, 1)

	if p.Title != "Backend Engineer" || p.CompanyName != "Acme" {
		t.Errorf("trimming lost: title=%q company=%q", p.Title, p.CompanyName)
	}
	if p.Deadline == nil || p.Deadline.Format("2006-01-02") != "2026-02-28" {
		t.Errorf("Deadline = %v, want 2026-02-28", p.Deadline)
	}
	if p.PostedAt == nil || p.PostedAt.Format("2006-01-02") != "2026-01-15" {
		t.Errorf("PostedAt = %v, want 2026-01-15", p.PostedAt)
	}
	if p.LocationType == nil || *p.LocationType != postings.LocationHybrid {
		t.Errorf("LocationType = %v, want hybrid", p.LocationType)
	}
	if p.OpportunityType == nil || *p.OpportunityType != "full_time" {
		t.Errorf("OpportunityType = %v, want full_time", p.OpportunityType)
	}
	if got := strings.Join(p.SkillTags, ","); got != "Go,PostgreSQL" {
		t.Errorf("SkillTags = %q, want Go,PostgreSQL (trim + case-insensitive dedupe)", got)
	}
}

func TestNormalizeEmptyFieldsStayNil(t *testing.T) {
	// No guessing: absent dates and work mode must not be invented.
	p := normalize(apifyListing{Title: "X", Company: "Y"}, 1)
	if p.Deadline != nil || p.PostedAt != nil {
		t.Errorf("dates invented: deadline=%v posted=%v", p.Deadline, p.PostedAt)
	}
	if p.LocationType == nil || *p.LocationType != postings.LocationUnknown {
		t.Errorf("LocationType = %v, want unspecified", p.LocationType)
	}
	if p.OpportunityType != nil {
		t.Errorf("OpportunityType = %v, want nil", p.OpportunityType)
	}
	if p.SkillTags != nil {
		t.Errorf("SkillTags = %v, want nil", p.SkillTags)
	}
}

func TestStringListAcceptsArrayAndCommaString(t *testing.T) {
	cases := map[string]string{
		`["a","b"]`:  "a,b",
		`"a, b , c"`: "a,b,c",
		`null`:       "",
	}
	for in, want := range cases {
		var s stringList
		if err := json.Unmarshal([]byte(in), &s); err != nil {
			t.Fatalf("unmarshal %s: %v", in, err)
		}
		if got := strings.Join(s, ","); got != want {
			t.Errorf("stringList(%s) = %q, want %q", in, got, want)
		}
	}
}

func TestParseLooseDateShapes(t *testing.T) {
	want := "2026-02-28"
	for _, in := range []string{
		"2026-02-28",
		"2026-02-28T00:00:00Z",
		"28/02/2026",
		"28 February 2026",
		"February 28, 2026",
	} {
		got := parseLooseDate(in)
		if got == nil || got.Format("2006-01-02") != want {
			t.Errorf("parseLooseDate(%q) = %v, want %s", in, got, want)
		}
	}
	for _, in := range []string{"", "soon", "not a date"} {
		if got := parseLooseDate(in); got != nil {
			t.Errorf("parseLooseDate(%q) = %v, want nil", in, got)
		}
	}
}

func TestMapOpportunityTypeDoesNotGuessInternals(t *testing.T) {
	// "internal audit" must not become an internship.
	if got := mapOpportunityType("Internal audit"); got != nil {
		t.Errorf("mapOpportunityType(%q) = %v, want nil", "Internal audit", *got)
	}
	if got := mapOpportunityType("Internship"); got == nil || *got != "internship" {
		t.Errorf("mapOpportunityType(Internship) = %v, want internship", got)
	}
	if got := mapOpportunityType("Graduate Trainee"); got == nil || *got != "graduate_trainee" {
		t.Errorf("mapOpportunityType(Graduate Trainee) = %v, want graduate_trainee", got)
	}
}

func TestStripHTML(t *testing.T) {
	cases := map[string]string{
		"<p>Hello <b>world</b></p>":           "Hello world",
		"Line one<br>Line two":                "Line one Line two",
		"Tom &amp; Jerry &lt;3":               "Tom & Jerry <3",
		"<div>\n  spaced\n</div>":             "spaced",
		"":                                    "",
		"<script>alert(1)</script>plain":      "alert(1) plain",
		"<a href=\"https://x.test\">link</a>": "link",
	}
	for in, want := range cases {
		if got := stripHTML(in); got != want {
			t.Errorf("stripHTML(%q) = %q, want %q", in, got, want)
		}
	}
}

// --- Fetch tests (httptest, no network) ---

func newTestClient(url string) *Client {
	c := New(Config{
		ApifyActorRunURL: url,
		ApifyToken:       "test-token",
		SourceID:         1,
	})
	c.retryDelay = 0 // never sleep in tests
	return c
}

func TestFetchHappyPath(t *testing.T) {
	var gotAuth, gotMethod string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotAuth = r.Header.Get("Authorization")
		gotMethod = r.Method
		w.Header().Set("Content-Type", "application/json")
		w.Write([]byte(`[{
			"title": "Backend Engineer",
			"company": "Acme",
			"location": "Lagos",
			"description": "<p>Build things</p>",
			"url": "https://example.test/1",
			"postedDate": "2026-01-15",
			"deadline": "2026-02-28",
			"category": "Software Engineering"
		}]`))
	}))
	defer srv.Close()

	got, err := newTestClient(srv.URL).Fetch(t.Context())
	if err != nil {
		t.Fatalf("Fetch: %v", err)
	}
	if gotAuth != "Bearer test-token" {
		t.Errorf("Authorization = %q", gotAuth)
	}
	if gotMethod != http.MethodGet {
		t.Errorf("method = %q, want GET", gotMethod)
	}
	if len(got) != 1 || got[0].Title != "Backend Engineer" {
		t.Fatalf("postings = %+v", got)
	}
	if got[0].Description == nil || *got[0].Description != "Build things" {
		t.Errorf("Description = %v, want stripped text", got[0].Description)
	}
	if got[0].Deadline == nil || got[0].Deadline.Format("2006-01-02") != "2026-02-28" {
		t.Errorf("Deadline = %v", got[0].Deadline)
	}
}

func TestFetchUnauthorizedIsNotRetried(t *testing.T) {
	requests := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests++
		http.Error(w, `{"error":"invalid token"}`, http.StatusUnauthorized)
	}))
	defer srv.Close()

	_, err := newTestClient(srv.URL).Fetch(t.Context())
	if err == nil {
		t.Fatal("Fetch succeeded on 401")
	}
	if !strings.Contains(err.Error(), "401") {
		t.Errorf("error %q does not name the status", err)
	}
	if requests != 1 {
		t.Errorf("requests = %d, want 1 (a 4xx must not be retried)", requests)
	}
}

func TestFetchRetriesOnceOnServerError(t *testing.T) {
	requests := 0
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests++
		if requests == 1 {
			http.Error(w, "boom", http.StatusBadGateway)
			return
		}
		w.Write([]byte(`[{"title":"Recovered","company":"Acme","url":"u"}]`))
	}))
	defer srv.Close()

	got, err := newTestClient(srv.URL).Fetch(t.Context())
	if err != nil {
		t.Fatalf("Fetch after retry: %v", err)
	}
	if requests != 2 {
		t.Errorf("requests = %d, want 2", requests)
	}
	if len(got) != 1 || got[0].Title != "Recovered" {
		t.Errorf("postings = %+v", got)
	}
}

func TestFetchRejectsOversizedBody(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		chunk := make([]byte, 1<<20)
		for i := 0; i < 11; i++ {
			if _, err := w.Write(chunk); err != nil {
				return
			}
		}
	}))
	defer srv.Close()

	_, err := newTestClient(srv.URL).Fetch(t.Context())
	if err == nil || !strings.Contains(err.Error(), "exceeds") {
		t.Fatalf("err = %v, want an oversize error", err)
	}
}

func TestFetchRejectsMalformedJSON(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte(`[{"title":`))
	}))
	defer srv.Close()

	_, err := newTestClient(srv.URL).Fetch(t.Context())
	if err == nil || !strings.Contains(err.Error(), "decoding") {
		t.Fatalf("err = %v, want a decoding error", err)
	}
}
