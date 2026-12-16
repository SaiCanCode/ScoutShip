// Package vision wraps the Gemini vision API. Crowd submissions are
// screenshots of opportunities (Instagram posts, WhatsApp forwards);
// Gemini extracts the structured fields a human reviewer would type
// in, so approve can build a postings row without retyping anything.
package vision

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/taxonomy"
)

// ExtractedFields is the structured shape we ask Gemini to return.
// The prompt forbids fabrication: an absent/unreadable field must come
// back empty ("" / null), never invented. Deadline is an ISO date
// string ("2026-12-31") or "" if not confident.
type ExtractedFields struct {
	Title           string   `json:"title"`
	Company         string   `json:"company"`
	Location        string   `json:"location"`
	Deadline        string   `json:"deadline"`
	SkillTags       []string `json:"skill_tags"`
	Summary         string   `json:"summary"`
	Field           string   `json:"field"`
	OpportunityType string   `json:"opportunity_type"`
}

const (
	// Pinned model. Google retires dated Flash models the API now
	// returns 404 for; gemini-3.8-flash is the current replacement
	// named in the retirement notice. Bump here when it too is retired.
	model       = "gemini-3.8-flash"
	endpointFmt = "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s"
	// Vision calls are slower than plain text; 60s keeps a slow
	// Gemini from hanging the submit request while still failing
	// fast enough that the user isn't stuck (the handler degrades
	// gracefully on error — see cmd/api submit handler).
	timeout = 60 * time.Second
)

const prompt = `You are extracting structured data from a screenshot of a job, internship, or graduate-programme opportunity (e.g. an Instagram post, LinkedIn share, or WhatsApp forward).

Return ONLY a JSON object with exactly these keys, nothing else — no markdown fences, no commentary:
{"title": string, "company": string, "location": string, "deadline": string, "skill_tags": [string], "summary": string, "field": string, "opportunity_type": string}

Rules:
- "title": the role/programme name (e.g. "Graduate Trainee Programme 2026").
- "company": the hiring organisation or programme owner, as stated in the image.
- "location": city/country if stated; "" if not.
- "deadline": application deadline as ISO date "YYYY-MM-DD". If the image gives no explicit deadline, use "" — NEVER guess or compute one.
- "skill_tags": short lowercase skill/field tags implied by the post (e.g. ["engineering","graduate"]). Empty array if none.
- "summary": 2-4 sentence plain-text description of the opportunity for a human reviewer: what it is, who it's for, how to apply. Include eligibility details and any application link from the image.
- "field": the opportunity's field. Must be exactly one of: software_engineering, mobile_development, data_ai, agriculture, oil_gas, finance, marketing, other. If not clearly stated, use "" — never invent one.
- "opportunity_type": the type of opportunity. Must be exactly one of: internship, graduate_trainee, full_time, scholarship. If not clearly stated, use "" — never invent one.
- If a field is not clearly stated in the image, return "" (or [] for skill_tags). Do not fabricate any value.`

type Client struct {
	apiKey     string
	httpClient *http.Client
}

func NewClient(apiKey string) *Client {
	return &Client{apiKey: apiKey, httpClient: &http.Client{Timeout: timeout}}
}

// Extract sends image bytes to Gemini's generateContent endpoint and
// parses the structured JSON response. An error here means the handler
// should store the submission with empty fields for manual entry, not
// block the user.
func (c *Client) Extract(ctx context.Context, imageBytes []byte, mimeType string) (ExtractedFields, error) {
	if mimeType == "" {
		mimeType = "image/jpeg"
	}

	reqBody := map[string]any{
		"contents": []map[string]any{{
			"parts": []map[string]any{
				{
					"inline_data": map[string]string{
						"mime_type": mimeType,
						"data":      base64.StdEncoding.EncodeToString(imageBytes),
					},
				},
				{"text": prompt},
			},
		}},
		"generationConfig": map[string]any{
			// JSON-only responses; application/json nudges the model
			// away from wrapping output in prose or markdown fences.
			"responseMimeType": "application/json",
			"temperature":      0,
		},
	}

	payload, err := json.Marshal(reqBody)
	if err != nil {
		return ExtractedFields{}, fmt.Errorf("marshaling request: %w", err)
	}

	url := fmt.Sprintf(endpointFmt, model, c.apiKey)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(payload))
	if err != nil {
		return ExtractedFields{}, fmt.Errorf("building request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := c.httpClient.Do(req)
	if err != nil {
		return ExtractedFields{}, fmt.Errorf("calling gemini: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if err != nil {
		return ExtractedFields{}, fmt.Errorf("reading gemini response: %w", err)
	}
	if resp.StatusCode != http.StatusOK {
		return ExtractedFields{}, fmt.Errorf("gemini returned %d: %s", resp.StatusCode, truncate(string(body), 512))
	}

	fields, err := parseResponse(body)
	if err != nil {
		return ExtractedFields{}, err
	}
	return fields, nil
}

// parseResponse unwraps the generateContent envelope and parses the
// model's JSON. Gemini's JSON isn't a contract — invalid output is
// wrapped as an error so the submission still gets created and a
// reviewer can fill fields manually.
func parseResponse(body []byte) (ExtractedFields, error) {
	var env struct {
		Candidates []struct {
			Content struct {
				Parts []struct {
					Text string `json:"text"`
				} `json:"parts"`
			} `json:"content"`
			FinishReason string `json:"finishReason"`
		} `json:"candidates"`
		PromptFeedback struct {
			BlockReason string `json:"blockReason"`
		} `json:"promptFeedback"`
		Error struct {
			Message string `json:"message"`
		} `json:"error"`
	}
	if err := json.Unmarshal(body, &env); err != nil {
		return ExtractedFields{}, fmt.Errorf("gemini response not JSON: %w (%s)", err, truncate(string(body), 256))
	}
	if env.Error.Message != "" {
		return ExtractedFields{}, fmt.Errorf("gemini API error: %s", env.Error.Message)
	}
	if env.PromptFeedback.BlockReason != "" {
		return ExtractedFields{}, fmt.Errorf("gemini blocked the image (reason: %s)", env.PromptFeedback.BlockReason)
	}
	if len(env.Candidates) == 0 || len(env.Candidates[0].Content.Parts) == 0 {
		return ExtractedFields{}, fmt.Errorf("gemini returned no candidates (%s)", truncate(string(body), 256))
	}

	// Concatenate text parts — safety filters can split output across
	// multiple parts.
	var text strings.Builder
	for _, p := range env.Candidates[0].Content.Parts {
		text.WriteString(p.Text)
	}

	var fields ExtractedFields
	if err := json.Unmarshal([]byte(strings.TrimSpace(text.String())), &fields); err != nil {
		return ExtractedFields{}, fmt.Errorf("gemini output not valid JSON: %w (raw: %s)", err, truncate(text.String(), 256))
	}

	// Normalize: trim whitespace, drop empty tags so we never store
	// [""] or a fabricated-looking array.
	fields.Title = strings.TrimSpace(fields.Title)
	fields.Company = strings.TrimSpace(fields.Company)
	fields.Location = strings.TrimSpace(fields.Location)
	fields.Deadline = strings.TrimSpace(fields.Deadline)
	fields.Summary = strings.TrimSpace(fields.Summary)
	// Validate taxonomy fields server-side — never trust Gemini to
	// only emit values from the fixed list. Null out anything that
	// doesn't match exactly.
	fields.Field = strings.TrimSpace(fields.Field)
	if !taxonomy.IsValidField(fields.Field) {
		fields.Field = ""
	}
	fields.OpportunityType = strings.TrimSpace(fields.OpportunityType)
	if !taxonomy.IsValidOpportunityType(fields.OpportunityType) {
		fields.OpportunityType = ""
	}
	tags := fields.SkillTags[:0]
	for _, t := range fields.SkillTags {
		if t = strings.ToLower(strings.TrimSpace(t)); t != "" {
			tags = append(tags, t)
		}
	}
	fields.SkillTags = tags
	return fields, nil
}

func truncate(s string, n int) string {
	if len(s) > n {
		return s[:n] + "..."
	}
	return s
}
