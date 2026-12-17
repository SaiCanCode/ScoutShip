// Package mail provides email sending for Scoutship: OTP codes, digest
// alerts, and future notification types. The Sender interface is implemented
// by ResendSender (production) and LogSender (development/CI).
package mail

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// ResendSender sends email via the Resend API (https://resend.com).
type ResendSender struct {
	apiKey   string
	from     string
	baseURL  string
	httpClnt *http.Client
}

// NewResendSender creates a ResendSender. apiKey must be non-empty.
func NewResendSender(apiKey, from string) *ResendSender {
	return &ResendSender{
		apiKey:  apiKey,
		from:    from,
		baseURL: "https://api.resend.com/emails",
		httpClnt: &http.Client{Timeout: 30 * time.Second},
	}
}

type resendRequest struct {
	From    string `json:"from"`
	To      string `json:"to"`
	Subject string `json:"subject"`
	Html    string `json:"html"`
}

type resendResponse struct {
	Id string `json:"id"`
}

func (s *ResendSender) Send(to, subject, body string) error {
	if s.apiKey == "" {
		return fmt.Errorf("resend: API key is empty")
	}
	if s.from == "" {
		return fmt.Errorf("resend: from address is empty")
	}

	reqBody := resendRequest{
		From:    s.from,
		To:      to,
		Subject: subject,
		Html:    body,
	}
	data, err := json.Marshal(reqBody)
	if err != nil {
		return fmt.Errorf("resend: marshal request: %w", err)
	}

	req, err := http.NewRequest(http.MethodPost, s.baseURL, bytes.NewReader(data))
	if err != nil {
		return fmt.Errorf("resend: create request: %w", err)
	}
	req.Header.Set("Authorization", "Bearer "+s.apiKey)
	req.Header.Set("Content-Type", "application/json")

	resp, err := s.httpClnt.Do(req)
	if err != nil {
		return fmt.Errorf("resend: send request: %w", err)
	}
	defer resp.Body.Close()

	bodyBytes, _ := io.ReadAll(resp.Body)
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		snippet := strings.TrimSpace(string(bodyBytes))
		if len(snippet) > 300 {
			snippet = snippet[:300] + "..."
		}
		return fmt.Errorf("resend: %s: %s", resp.Status, snippet)
	}

	var res resendResponse
	if err := json.Unmarshal(bodyBytes, &res); err != nil {
		// Non-fatal: the send succeeded even if we can't parse the ID.
		return nil
	}
	if res.Id == "" {
		return fmt.Errorf("resend: accepted but no message id returned")
	}
	return nil
}
