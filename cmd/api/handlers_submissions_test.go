package main

import (
	"encoding/json"
	"path/filepath"
	"reflect"
	"testing"
	"time"

	"github.com/SaiCanCode/scoutship/internal/submissions"
	"github.com/SaiCanCode/scoutship/internal/vision"
)

func TestSafeUploadPath(t *testing.T) {
	t.Helper()

	good := filepath.Join(uploadDir, "abc.jpg")
	if got, err := safeUploadPath(good); err != nil || got == "" {
		t.Fatalf("safeUploadPath(%q) = %q, %v; want a resolved path", good, got, err)
	}

	for _, bad := range []string{
		"",
		"../secrets/env",
		`..\secrets\env`,
		"/etc/passwd",
		`C:\Windows\win.ini`,
	} {
		if _, err := safeUploadPath(bad); err == nil {
			t.Errorf("safeUploadPath(%q) accepted a path outside uploadDir", bad)
		}
	}
}

func mustJSON(t *testing.T, v any) json.RawMessage {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatalf("marshaling: %v", err)
	}
	return b
}

func TestSubmissionToPostingFromParsedFields(t *testing.T) {
	sub := &submissions.Submission{
		ID:      42,
		RawText: "summary text from gemini",
		ParsedFields: mustJSON(t, vision.ExtractedFields{
			Title:     "Graduate Trainee Programme",
			Company:   "MTN Nigeria",
			Location:  "Lagos",
			Deadline:  "2026-12-31",
			SkillTags: []string{"engineering", "graduate"},
			Summary:   "A 12-month programme for recent graduates.",
		}),
	}

	p, ok := submissionToPosting(sub, submissionOverrides{})
	if !ok {
		t.Fatal("expected ok=true for submission with parsed fields")
	}
	if p.Title != "Graduate Trainee Programme" {
		t.Fatalf("title = %q", p.Title)
	}
	if p.CompanyName != "MTN Nigeria" || p.Location != "Lagos" {
		t.Fatalf("company/location = %q/%q", p.CompanyName, p.Location)
	}
	if p.Description == nil || *p.Description != "A 12-month programme for recent graduates." {
		t.Fatalf("description = %v", p.Description)
	}
	if p.Deadline == nil || p.Deadline.Format("2006-01-02") != "2026-12-31" {
		t.Fatalf("deadline = %v", p.Deadline)
	}
	if len(p.SkillTags) != 2 {
		t.Fatalf("skill_tags = %v", p.SkillTags)
	}
	if p.ReviewStatus != "approved" {
		t.Fatalf("review_status = %q, want approved (human just vetted it)", p.ReviewStatus)
	}
	if p.Fingerprint == "" {
		t.Fatal("fingerprint not set — Upsert would violate NOT NULL")
	}
}

func TestSubmissionToPostingTextOnlyFallback(t *testing.T) {
	// Text-only submission: no parsed fields. Title falls back to the
	// first raw_text line; description is the whole raw_text.
	sub := &submissions.Submission{
		ID:      7,
		RawText: "Chevron internship 2026\nApply at chevron.example.com\nDeadline Jan 30",
	}

	p, ok := submissionToPosting(sub, submissionOverrides{})
	if !ok {
		t.Fatal("expected ok=true for text-only submission")
	}
	if p.Title != "Chevron internship 2026" {
		t.Fatalf("title = %q, want first line of raw_text", p.Title)
	}
	if p.Description == nil || *p.Description != sub.RawText {
		t.Fatalf("description = %v, want full raw_text", p.Description)
	}
	if p.CompanyName != "" || p.Location != "" || p.Deadline != nil {
		t.Fatalf("expected empty company/location/deadline, got %+v", p)
	}
	if p.Fingerprint == "" {
		t.Fatal("fingerprint not set")
	}
}

func TestSubmissionToPostingUnparseableDeadlineLeftNil(t *testing.T) {
	// Gemini said it isn't confident about a deadline — never guess.
	sub := &submissions.Submission{
		ID:      9,
		RawText: "Some role",
		ParsedFields: mustJSON(t, vision.ExtractedFields{
			Title:    "Some role",
			Deadline: "end of January", // not ISO
		}),
	}

	p, ok := submissionToPosting(sub, submissionOverrides{})
	if !ok {
		t.Fatal("expected ok=true")
	}
	if p.Deadline != nil {
		t.Fatalf("deadline = %v, want nil for unparseable value", p.Deadline)
	}
}

func TestSubmissionToPostingNoTitleAtAll(t *testing.T) {
	sub := &submissions.Submission{
		ID:      11,
		RawText: "",
		ParsedFields: mustJSON(t, vision.ExtractedFields{
			Company: "Only a company, no title",
		}),
	}
	if _, ok := submissionToPosting(sub, submissionOverrides{}); ok {
		t.Fatal("expected ok=false when there is no usable title")
	}
}

func TestSubmissionToPostingCorruptParsedFieldsDegrades(t *testing.T) {
	// parsed_fields was serialized by this same binary at submit
	// time, so corruption means someone/something wrote the DB
	// directly. Degrade to raw_text fallback, don't fail approval.
	sub := &submissions.Submission{
		ID:           13,
		RawText:      "Fallback title\nmore text",
		ParsedFields: json.RawMessage(`{"title": `), // truncated JSON
	}

	p, ok := submissionToPosting(sub, submissionOverrides{})
	if !ok {
		t.Fatal("expected ok=true via raw_text fallback")
	}
	if p.Title != "Fallback title" {
		t.Fatalf("title = %q, want raw_text fallback", p.Title)
	}
}

func TestFirstLine(t *testing.T) {
	cases := []struct {
		in, want string
	}{
		{"first\nsecond", "first"},
		{"\n\n  third  \nfourth", "third"},
		{"only", "only"},
		{"  \n \n", ""},
	}
	for _, c := range cases {
		if got := firstLine(c.in); got != c.want {
			t.Errorf("firstLine(%q) = %q, want %q", c.in, got, c.want)
		}
	}
}

func TestParsedFieldsRoundTrip(t *testing.T) {
	// The stored parsed_fields must unmarshal back into the exact
	// fields the reviewer saw — this is the "no drift" property the
	// JSONB column exists to guarantee.
	orig := vision.ExtractedFields{
		Title:     "Airline Cadet Programme",
		Company:   "Air Peace",
		Location:  "Lagos",
		Deadline:  "2026-06-30",
		SkillTags: []string{"aviation"},
		Summary:   "Cadet pilot training.",
	}
	stored := mustJSON(t, orig)

	var back vision.ExtractedFields
	if err := json.Unmarshal(stored, &back); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	if !reflect.DeepEqual(back, orig) {
		t.Fatalf("round-trip drift:\n got %+v\nwant %+v", back, orig)
	}
}

func TestDeadlineFormatContract(t *testing.T) {
	// Documents the exact layout submissionToPosting parses —
	// migration-time decision: ISO date only.
	if _, err := time.Parse("2006-01-02", "2026-12-31"); err != nil {
		t.Fatalf("reference layout broke: %v", err)
	}
}

func TestSubmissionDTOSnakeCaseContract(t *testing.T) {
	// The Flutter review screen reads snake_case keys (id, raw_text,
	// image_path, parsed_fields, ...). Serializing the repository
	// struct directly would leak Go field names and silently break
	// the queue, so pin the wire shape here.
	userID := int64(31)
	imagePath := "uploads/submissions/abc.jpg"
	note := "found on IG"

	sub := submissions.Submission{
		ID:                3,
		SubmittedByUserID: &userID,
		RawText:           "NasaWrites logo",
		Note:              &note,
		ImagePath:         &imagePath,
		ParsedFields:      mustJSON(t, vision.ExtractedFields{Company: "NasaWrites"}),
		Status:            submissions.StatusPendingReview,
		CreatedAt:         time.Date(2026, 12, 11, 22, 13, 29, 0, time.UTC),
	}

	raw, err := json.Marshal(newSubmissionDTO(sub))
	if err != nil {
		t.Fatalf("marshal: %v", err)
	}

	var got map[string]json.RawMessage
	if err := json.Unmarshal(raw, &got); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}

	want := []string{
		"id", "submitted_by_user_id", "raw_text", "note",
		"image_path", "parsed_fields", "status", "created_at",
	}
	for _, key := range want {
		if _, ok := got[key]; !ok {
			t.Errorf("DTO is missing %q; keys present: %v", key, keysOf(got))
		}
	}
	if _, ok := got["ID"]; ok {
		t.Error("DTO leaked Go field names (ID) instead of snake_case")
	}
	var id int64
	if err := json.Unmarshal(got["id"], &id); err != nil || id != 3 {
		t.Errorf("id = %v (err %v), want 3", id, err)
	}
	var parsed map[string]any
	if err := json.Unmarshal(got["parsed_fields"], &parsed); err != nil {
		t.Fatalf("parsed_fields did not decode as an object: %v", err)
	}
	if parsed["company"] != "NasaWrites" {
		t.Errorf("parsed_fields.company = %v", parsed["company"])
	}
}

func keysOf(m map[string]json.RawMessage) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	return keys
}
