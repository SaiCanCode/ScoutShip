package main

import (
	"net/http"
	"strconv"
	"strings"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/feedback"
)

// handleCreateFeedback implements POST /feedback — any authenticated user
// can submit a message. Rate limited to 10/day per authenticated user.
func handleCreateFeedback(fr *feedback.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		var body struct {
			Message string `json:"message"`
		}
		if !decodeJSONBody(w, req, &body) {
			return
		}
		body.Message = strings.TrimSpace(body.Message)
		if body.Message == "" {
			http.Error(w, "message is required", http.StatusBadRequest)
			return
		}

		id, err := fr.Create(req.Context(), userID, body.Message)
		if err != nil {
			http.Error(w, "could not create feedback", http.StatusInternalServerError)
			return
		}

		writeJSON(w, http.StatusCreated, map[string]any{"id": id})
	}
}

// handleListFeedback implements GET /admin/feedback — reviewer/admin only.
func handleListFeedback(fr *feedback.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		limit := 50
		if v := req.URL.Query().Get("limit"); v != "" {
			n, err := strconv.Atoi(v)
			if err != nil || n < 1 || n > 500 {
				http.Error(w, "limit must be an integer between 1 and 500", http.StatusBadRequest)
				return
			}
			limit = n
		}

		items, err := fr.List(req.Context(), limit)
		if err != nil {
			http.Error(w, "could not load feedback", http.StatusInternalServerError)
			return
		}
		if items == nil {
			items = []feedback.Feedback{}
		}

		type feedbackRow struct {
			ID        int64  `json:"id"`
			UserID    int64  `json:"user_id"`
			Message   string `json:"message"`
			CreatedAt string `json:"created_at"`
		}
		out := make([]feedbackRow, 0, len(items))
		for _, f := range items {
			out = append(out, feedbackRow{
				ID:        f.ID,
				UserID:    f.UserID,
				Message:   f.Message,
				CreatedAt: f.CreatedAt.Format("2006-01-02T15:04:05Z07:00"),
			})
		}
		writeJSON(w, http.StatusOK, out)
	}
}
