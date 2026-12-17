// Package mail provides email sending for Scoutship: OTP codes, digest
// alerts, and future notification types. The Sender interface is implemented
// by ResendSender (production) and LogSender (development/CI).
package mail

// Sender sends an email. Implementations must be safe for concurrent use.
type Sender interface {
	// Send delivers an email to the given address. Returns nil on success,
	// a non-nil error otherwise. The body may contain HTML.
	Send(to, subject, body string) error
}

// NoSender is a Sender that discards every message. Useful for tests and
// environments where email is not configured.
type NoSender struct{}

func (NoSender) Send(to, subject, body string) error { return nil }
