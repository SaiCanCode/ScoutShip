package alerts

import "context"

// Mailer is deliberately a thin interface â€” swap Resend for SendGrid
// later without touching the worker loop.
type Mailer interface {
	Send(ctx context.Context, toEmail, subject, body string) error
}
