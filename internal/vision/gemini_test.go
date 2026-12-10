package vision

import (
	"encoding/json"
	"strings"
	"testing"
)

// geminiEnvelope wraps model text in the generateContent response
// shape parseResponse actually receives.
func geminiEnvelope(modelText string) []byte {
	return []byte(`{
		"candidates": [{
			"content": {"parts": [{"text": ` + quoteJSON(modelText) + `}]},
			"finishReason": "STOP"
		}]
	}`)
}

func quoteJSON(s string) string {
	// json.Marshal on a bare string yields exactly the quoted,
	// escaped form needed to embed in a JSON template.
	b, _ := json.Marshal(s)
	return string(b)
}

func TestParseResponseValid(t *testing.T) {
	body := geminiEnvelope(`{"title":"Graduate Trainee","company":"Shell","location":"Lagos","deadline":"2026-12-31","skill_tags":["engineering","graduate"],"summary":"A programme."}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Title != "Graduate Trainee" || fields.Company != "Shell" || fields.Location != "Lagos" {
		t.Fatalf("unexpected fields: %+v", fields)
	}
	if fields.Deadline != "2026-12-31" {
		t.Fatalf("deadline = %q", fields.Deadline)
	}
	if len(fields.SkillTags) != 2 || fields.SkillTags[0] != "engineering" {
		t.Fatalf("skill_tags = %v", fields.SkillTags)
	}
	if fields.Summary != "A programme." {
		t.Fatalf("summary = %q", fields.Summary)
	}
}

func TestParseResponseTrimsAndDropsEmptyTags(t *testing.T) {
	body := geminiEnvelope(`{"title":"  Role  ","company":"","location":" Abuja ","deadline":"  ","skill_tags":["  ","Enginéering",""],"summary":" s "}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Title != "Role" || fields.Location != "Abuja" || fields.Summary != "s" {
		t.Fatalf("whitespace not trimmed: %+v", fields)
	}
	if len(fields.SkillTags) != 1 || fields.SkillTags[0] != "enginéering" {
		t.Fatalf("skill_tags = %v, want lowercased non-empty only", fields.SkillTags)
	}
}

func TestParseResponseMarkdownFences(t *testing.T) {
	// Gemini sometimes ignores responseMimeType and wraps JSON in
	// fences. This is the "not valid JSON" case — must error, not
	// crash or fabricate.
	body := geminiEnvelope("```json\n{\"title\":\"X\"}\n```")
	if _, err := parseResponse(body); err == nil {
		t.Fatal("expected error for fenced output, got nil")
	}
}

func TestParseResponseProseInsteadOfJSON(t *testing.T) {
	body := geminiEnvelope("I cannot extract fields from this image.")
	if _, err := parseResponse(body); err == nil {
		t.Fatal("expected error for prose output, got nil")
	}
}

func TestParseResponseEmptyEnvelope(t *testing.T) {
	if _, err := parseResponse([]byte(`{"candidates":[]}`)); err == nil {
		t.Fatal("expected error for no candidates, got nil")
	}
	if _, err := parseResponse([]byte(`{}`)); err == nil {
		t.Fatal("expected error for empty envelope, got nil")
	}
}

func TestParseResponseBlocked(t *testing.T) {
	body := []byte(`{"promptFeedback":{"blockReason":"SAFETY"}}`)
	_, err := parseResponse(body)
	if err == nil || !strings.Contains(err.Error(), "blocked") {
		t.Fatalf("expected block error, got %v", err)
	}
}

func TestParseResponseAPIError(t *testing.T) {
	body := []byte(`{"error":{"message":"API key not valid"}}`)
	_, err := parseResponse(body)
	if err == nil || !strings.Contains(err.Error(), "API key not valid") {
		t.Fatalf("expected API error passthrough, got %v", err)
	}
}

func TestParseResponseNotJSONAtAll(t *testing.T) {
	if _, err := parseResponse([]byte("<html>gateway timeout</html>")); err == nil {
		t.Fatal("expected error for non-JSON body, got nil")
	}
}

func TestParseResponseMultiPartText(t *testing.T) {
	// Safety filtering can split model output across parts.
	body := []byte(`{
		"candidates": [{
			"content": {"parts": [
				{"text": "{\"title\":\"Par"},
				{"text": "tial\"}"}
			]}
		}]
	}`)
	fields, err := parseResponse(body)
	if err != nil {
		t.Fatalf("parseResponse: %v", err)
	}
	if fields.Title != "Partial" {
		t.Fatalf("title = %q, want Partial (parts should concatenate)", fields.Title)
	}
}

func TestTruncate(t *testing.T) {
	if got := truncate("hello world", 5); got != "hello..." {
		t.Fatalf("truncate = %q", got)
	}
	if got := truncate("hi", 5); got != "hi" {
		t.Fatalf("truncate = %q", got)
	}
}
