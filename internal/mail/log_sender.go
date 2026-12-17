// Package mail provides email sending for Scoutship: OTP codes, digest
// alerts, and future notification types. The Sender interface is implemented
// by ResendSender (production) and LogSender (development/CI).
package mail

import "log"

// LogSender writes every email to stdout instead of delivering it. Intended
// for local development and CI where no real email provider is configured.
// Production should use ResendSender.
type LogSender struct{}

func (LogSender) Send(to, subject, body string) error {
	log.Printf("[mail] to=%s subject=%s body=%s", to, subject, truncate(body, 200))
	return nil
}

// truncate returns the first n characters of s, appending "..." if longer.
func truncate(s string, n int) string {
	if len(s) <= n {
		return s
	}
	return s[:n] + "..."
}
