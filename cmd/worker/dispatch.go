package main

import (
	"context"
	"fmt"
	"log"

	"github.com/SaiCanCode/scoutship/internal/alerts"
)

// alertStore is the slice of the alerts repository that dispatch needs. It is
// an interface so the delivery state machine can be tested against a fake,
// without a database, which is how the "no mailer means nothing is marked
// sent" guarantee is actually proven rather than asserted in a comment.
type alertStore interface {
	FetchDue(ctx context.Context, limit, maxAttempts int) ([]alerts.DueAlert, error)
	MarkSent(ctx context.Context, alertID int64) error
	MarkAttemptFailed(ctx context.Context, alertID int64, reason string) error
	AdvanceDigests(ctx context.Context, searchIDs []int64, maxAttempts int) error
}

// dispatchOnce drains one batch of due alerts and reports what happened.
//
// Rules, in order of importance:
//
//  1. A nil sender marks nothing sent. The old code called MarkSent with no
//     send at all, so every alert looked delivered and FetchDue's
//     `sent_at IS NULL` never saw it again. Leaving rows unsent keeps the
//     queue honest: wiring a provider later delivers the backlog instead of
//     losing it.
//  2. A failed send increments send_attempts and records last_error, so the
//     row backs off and eventually dead-letters instead of blocking the queue.
//  3. A successful send that fails to record is retried, so the person may
//     get a duplicate email. A duplicate is recoverable; a dropped alert is
//     not.
//  4. The digest clock advances for every search we touched, but the SQL only
//     moves it where nothing is still pending, so a failed row keeps its
//     window open for the next tick.
func dispatchOnce(ctx context.Context, store alertStore, sender alerts.Mailer, limit, maxAttempts int) (sent, failed int, err error) {
	due, err := store.FetchDue(ctx, limit, maxAttempts)
	if err != nil {
		return 0, 0, fmt.Errorf("fetching due alerts: %w", err)
	}
	if sender == nil {
		if len(due) > 0 {
			log.Printf("dispatch job: no mailer configured; %d alerts left unsent", len(due))
		}
		return 0, 0, nil
	}

	touched := make(map[int64]struct{}, len(due))
	for _, a := range due {
		touched[a.SavedSearchID] = struct{}{}

		subject := fmt.Sprintf("New opportunity: %s at %s", a.PostingTitle, a.CompanyName)
		body := fmt.Sprintf("%s\n%s\n\n%s", a.PostingTitle, a.Location, a.ExternalRef)

		if sendErr := sender.Send(ctx, a.UserEmail, subject, body); sendErr != nil {
			failed++
			log.Printf("dispatch job: send failed for alert %d to %s: %v", a.AlertID, a.UserEmail, sendErr)
			if markErr := store.MarkAttemptFailed(ctx, a.AlertID, sendErr.Error()); markErr != nil {
				log.Printf("dispatch job: recording failure for alert %d: %v", a.AlertID, markErr)
			}
			continue
		}
		if markErr := store.MarkSent(ctx, a.AlertID); markErr != nil {
			log.Printf("dispatch job: mark sent failed for alert %d: %v", a.AlertID, markErr)
			continue
		}
		sent++
	}

	searchIDs := make([]int64, 0, len(touched))
	for id := range touched {
		searchIDs = append(searchIDs, id)
	}
	if advErr := store.AdvanceDigests(ctx, searchIDs, maxAttempts); advErr != nil {
		// Not fatal: the alerts were delivered, and the next tick re-attempts
		// the clock. Returning the error here would make the caller log a
		// failed dispatch that actually sent mail.
		log.Printf("dispatch job: advancing digest clock failed: %v", advErr)
	}
	return sent, failed, nil
}
