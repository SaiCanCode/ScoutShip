package main

import (
	"errors"
	"log"
	"net/http"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/postings"
)

// handleRepost implements POST /postings/{id}/repost (authenticated +
// auth.RequireRepost — can_repost is a claim flag, not a role). Stamps
// postings.reposted_by/reposted_at so the reposted opportunity gets
// fresh visibility in feeds/alerts.
func handleRepost(repo *postings.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid posting id", http.StatusBadRequest)
			return
		}
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		// Only live postings are repostable — stamping a rejected
		// one would leak it back into circulation.
		p, err := repo.FindByID(req.Context(), id)
		if errors.Is(err, postings.ErrNotFound) {
			http.Error(w, "posting not found", http.StatusNotFound)
			return
		}
		if err != nil {
			log.Printf("repost: finding posting %d: %v", id, err)
			http.Error(w, "could not load posting", http.StatusInternalServerError)
			return
		}
		if p.ReviewStatus == postings.StatusRejected {
			http.Error(w, "rejected postings cannot be reposted", http.StatusConflict)
			return
		}

		if err := repo.MarkReposted(req.Context(), id, userID); err != nil {
			log.Printf("repost: marking posting %d: %v", id, err)
			http.Error(w, "could not repost posting", http.StatusInternalServerError)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"id":          id,
			"reposted_by": userID,
			"reposted":    true,
		})
	}
}
