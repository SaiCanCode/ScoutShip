package main

import (
	"context"
	"errors"
	"testing"

	"github.com/SaiCanCode/scoutship/internal/alerts"
)

// fakeStore records what dispatch did to each alert, so the tests can assert
// on effects rather than on log lines.
type fakeStore struct {
	due        []alerts.DueAlert
	fetchErr   error
	sent       []int64
	failed     map[int64]string
	digests    [][]int64
	markSent   error
	advanceErr error
}

func newFakeStore(due ...alerts.DueAlert) *fakeStore {
	return &fakeStore{due: due, failed: map[int64]string{}}
}

func (f *fakeStore) FetchDue(context.Context, int, int) ([]alerts.DueAlert, error) {
	return f.due, f.fetchErr
}

func (f *fakeStore) MarkSent(_ context.Context, alertID int64) error {
	if f.markSent != nil {
		return f.markSent
	}
	f.sent = append(f.sent, alertID)
	return nil
}

func (f *fakeStore) MarkAttemptFailed(_ context.Context, alertID int64, reason string) error {
	f.failed[alertID] = reason
	return nil
}

func (f *fakeStore) AdvanceDigests(_ context.Context, ids []int64, _ int) error {
	f.digests = append(f.digests, ids)
	return f.advanceErr
}

// fakeMailer fails for the addresses in failFor and records the rest.
type fakeMailer struct {
	failFor map[string]error
	sentTo  []string
}

func (m *fakeMailer) Send(_ context.Context, toEmail, _, _ string) error {
	if err, ok := m.failFor[toEmail]; ok {
		return err
	}
	m.sentTo = append(m.sentTo, toEmail)
	return nil
}

func alert(id int64, searchID int64, email string) alerts.DueAlert {
	return alerts.DueAlert{
		AlertID:       id,
		SavedSearchID: searchID,
		UserEmail:     email,
		PostingTitle:  "Backend Engineer",
		CompanyName:   "Acme",
		Location:      "Lagos",
		ExternalRef:   "https://example.test/1",
	}
}

// The Phase 0 acceptance criterion: with no mailer configured, nothing gets
// sent_at. This is the bug the whole phase exists to fix, so it gets a test
// rather than a comment.
func TestDispatchWithoutMailerMarksNothingSent(t *testing.T) {
	store := newFakeStore(alert(1, 10, "a@example.test"), alert(2, 10, "a@example.test"))

	sent, failed, err := dispatchOnce(context.Background(), store, nil, 100, alerts.MaxSendAttempts)
	if err != nil {
		t.Fatalf("dispatchOnce: %v", err)
	}
	if sent != 0 || failed != 0 {
		t.Fatalf("sent=%d failed=%d, want 0/0", sent, failed)
	}
	if len(store.sent) != 0 {
		t.Fatalf("MarkSent called for %v with no mailer configured", store.sent)
	}
	if len(store.failed) != 0 {
		t.Fatalf("MarkAttemptFailed called for %v; an absent mailer is not a send failure", store.failed)
	}
	if len(store.digests) != 0 {
		t.Fatalf("digest clock advanced with no mailer: %v", store.digests)
	}
}

func TestDispatchSendsAndAdvancesClock(t *testing.T) {
	store := newFakeStore(
		alert(1, 10, "a@example.test"),
		alert(2, 10, "a@example.test"),
		alert(3, 11, "b@example.test"),
	)
	mailer := &fakeMailer{}

	sent, failed, err := dispatchOnce(context.Background(), store, mailer, 100, alerts.MaxSendAttempts)
	if err != nil {
		t.Fatalf("dispatchOnce: %v", err)
	}
	if sent != 3 || failed != 0 {
		t.Fatalf("sent=%d failed=%d, want 3/0", sent, failed)
	}
	if len(store.sent) != 3 {
		t.Fatalf("MarkSent for %v, want all three", store.sent)
	}
	if len(store.failed) != 0 {
		t.Fatalf("unexpected failures: %v", store.failed)
	}
	if len(mailer.sentTo) != 3 {
		t.Fatalf("mailer sent %d messages, want 3", len(mailer.sentTo))
	}
	if len(store.digests) != 1 {
		t.Fatalf("AdvanceDigests called %d times, want 1", len(store.digests))
	}
	// Both searches, once each, in one call — not one call per alert.
	got := map[int64]bool{}
	for _, id := range store.digests[0] {
		got[id] = true
	}
	if len(got) != 2 || !got[10] || !got[11] {
		t.Fatalf("digest ids = %v, want {10, 11}", store.digests[0])
	}
}

func TestDispatchRecordsFailureAndNeverMarksItSent(t *testing.T) {
	store := newFakeStore(
		alert(1, 10, "poison@example.test"),
		alert(2, 10, "ok@example.test"),
	)
	mailer := &fakeMailer{failFor: map[string]error{
		"poison@example.test": errors.New("smtp 550 no such user"),
	}}

	sent, failed, err := dispatchOnce(context.Background(), store, mailer, 100, alerts.MaxSendAttempts)
	if err != nil {
		t.Fatalf("dispatchOnce: %v", err)
	}
	if sent != 1 || failed != 1 {
		t.Fatalf("sent=%d failed=%d, want 1/1", sent, failed)
	}
	if len(store.sent) != 1 || store.sent[0] != 2 {
		t.Fatalf("MarkSent = %v, want only alert 2", store.sent)
	}
	if reason, ok := store.failed[1]; !ok {
		t.Fatal("failed alert 1 was not recorded, so it would be retried forever")
	} else if reason != "smtp 550 no such user" {
		t.Fatalf("recorded reason = %q, want the provider error", reason)
	}
	if _, ok := store.failed[2]; ok {
		t.Fatal("successful alert 2 was recorded as failed")
	}
	// The search is still touched: the SQL decides whether the clock may move.
	if len(store.digests) != 1 {
		t.Fatalf("AdvanceDigests should still be attempted, got %d calls", len(store.digests))
	}
}

// A send that succeeds but cannot be recorded must not be counted as sent:
// the row stays unsent and is retried, which duplicates an email rather than
// dropping one.
func TestDispatchCountsNothingWhenMarkSentFails(t *testing.T) {
	store := newFakeStore(alert(1, 10, "a@example.test"))
	store.markSent = errors.New("database is down")
	mailer := &fakeMailer{}

	sent, failed, err := dispatchOnce(context.Background(), store, mailer, 100, alerts.MaxSendAttempts)
	if err != nil {
		t.Fatalf("dispatchOnce: %v", err)
	}
	if sent != 0 {
		t.Fatalf("sent = %d, want 0 when the write failed", sent)
	}
	if failed != 0 {
		t.Fatalf("failed = %d; the send itself succeeded, so it is not a send failure", failed)
	}
	if len(mailer.sentTo) != 1 {
		t.Fatalf("mailer sent %d messages, want 1", len(mailer.sentTo))
	}
}

func TestDispatchFailsWhenFetchFails(t *testing.T) {
	store := newFakeStore()
	store.fetchErr = errors.New("connection refused")

	if _, _, err := dispatchOnce(context.Background(), store, &fakeMailer{}, 100, alerts.MaxSendAttempts); err == nil {
		t.Fatal("dispatchOnce returned nil for a fetch error")
	}
}

// Advancing the digest clock is a bookkeeping step after delivery. Failing it
// must not turn a successful dispatch into a reported failure.
func TestDispatchIgnoresDigestClockFailure(t *testing.T) {
	store := newFakeStore(alert(1, 10, "a@example.test"))
	store.advanceErr = errors.New("lock timeout")

	sent, _, err := dispatchOnce(context.Background(), store, &fakeMailer{}, 100, alerts.MaxSendAttempts)
	if err != nil {
		t.Fatalf("dispatchOnce: %v", err)
	}
	if sent != 1 {
		t.Fatalf("sent = %d, want 1", sent)
	}
}
