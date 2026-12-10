package main

import (
	"net/http"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/interests"
	"github.com/SaiCanCode/scoutship/internal/taxonomy"
)

// meResponse mirrors the users columns plus the interests arrays from
// migration 0015. String arrays are emitted as JSON arrays (never null).
type meResponse struct {
	ID             int64    `json:"id"`
	Email          string   `json:"email"`
	Role           string   `json:"role"`
	CanRepost      bool     `json:"can_repost"`
	InterestedTypes []string `json:"interested_types"`
	InterestedFields []string `json:"interested_fields"`
}

// handleMe implements GET /me — the authenticated caller's own profile
// and stored interests.
func handleMe(ir *interests.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		i, err := ir.Get(req.Context(), userID)
		if err != nil {
			http.Error(w, "could not load profile", http.StatusInternalServerError)
			return
		}
		if i == nil {
			http.Error(w, "user not found", http.StatusNotFound)
			return
		}

		writeJSON(w, http.StatusOK, meResponse{
			ID:             i.ID,
			Email:          i.Email,
			Role:           i.Role,
			CanRepost:      i.CanRepost,
			InterestedTypes: i.InterestedTypes,
			InterestedFields: i.InterestedFields,
		})
	}
}

// interestsInput is the request body for PATCH /me/interests.
type interestsInput struct {
	Types  []string `json:"types"`
	Fields []string `json:"fields"`
}

// handleMeInterests implements PATCH /me/interests. Both arrays are
// validated against the taxonomy before being stored. Returns 400 with
// "invalid type value" or "invalid field value" on any value outside the
// enumerated vocabularies.
func handleMeInterests(ir *interests.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		var in interestsInput
		if !decodeJSONBody(w, req, &in) {
			return
		}

		for _, t := range in.Types {
			if !taxonomy.IsValidOpportunityType(t) {
				http.Error(w, "invalid type value", http.StatusBadRequest)
				return
			}
		}
		for _, f := range in.Fields {
			if !taxonomy.IsValidField(f) {
				http.Error(w, "invalid field value", http.StatusBadRequest)
				return
			}
		}

		if err := ir.Set(req.Context(), userID, in.Types, in.Fields); err != nil {
			http.Error(w, "could not update interests", http.StatusInternalServerError)
			return
		}

		writeJSON(w, http.StatusOK, map[string]any{
			"interested_types":  in.Types,
			"interested_fields": in.Fields,
		})
	}
}
