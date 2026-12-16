package main

import (
	"encoding/json"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/taxonomy"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// maxBodyBytes caps every JSON request body — these endpoints accept
// small structured payloads, not uploads.
const maxBodyBytes = 1 << 20 // 1 MiB

// decodeJSONBody reads and unmarshals a JSON request body into dst,
// rejecting oversized or malformed payloads.
func decodeJSONBody(w http.ResponseWriter, req *http.Request, dst any) bool {
	req.Body = http.MaxBytesReader(w, req.Body, maxBodyBytes)
	dec := json.NewDecoder(req.Body)
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		http.Error(w, "invalid JSON body: "+err.Error(), http.StatusBadRequest)
		return false
	}
	return true
}

// --- POST /saved-searches (authenticated, any role) ---

// savedSearchInput maps 1:1 onto the saved_searches columns from
// migration 0001 (role_query, location_query, skill_tags,
// deadline_window_days, frequency) plus the taxonomy columns added by
// migration 0019 (field, opportunity_type).
type savedSearchInput struct {
	RoleQuery          string   `json:"role_query"`
	LocationQuery      string   `json:"location_query"`
	SkillTags          []string `json:"skill_tags"`
	DeadlineWindowDays *int     `json:"deadline_window_days"`
	Frequency          string   `json:"frequency"`
	Field              string   `json:"field"`
	OpportunityType    string   `json:"opportunity_type"`
}

func handleCreateSavedSearch(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		var in savedSearchInput
		if !decodeJSONBody(w, req, &in) {
			return
		}

		in.RoleQuery = strings.TrimSpace(in.RoleQuery)
		in.LocationQuery = strings.TrimSpace(in.LocationQuery)
		in.Field = strings.TrimSpace(in.Field)
		in.OpportunityType = strings.TrimSpace(in.OpportunityType)
		if in.RoleQuery == "" && in.LocationQuery == "" && len(in.SkillTags) == 0 &&
			in.Field == "" && in.OpportunityType == "" {
			http.Error(w, "at least one of field, opportunity_type, location_query, role_query, or skill_tags is required", http.StatusBadRequest)
			return
		}
		if in.Field != "" && !taxonomy.IsValidField(in.Field) {
			http.Error(w, "field is not a known taxonomy value", http.StatusBadRequest)
			return
		}
		if in.OpportunityType != "" && !taxonomy.IsValidOpportunityType(in.OpportunityType) {
			http.Error(w, "opportunity_type is not a known taxonomy value", http.StatusBadRequest)
			return
		}
		if in.Frequency == "" {
			in.Frequency = "daily" // column default is a CHECK either way
		}
		if in.Frequency != "daily" && in.Frequency != "weekly" && in.Frequency != "paused" {
			http.Error(w, "frequency must be daily, weekly or paused", http.StatusBadRequest)
			return
		}
		if in.DeadlineWindowDays != nil && (*in.DeadlineWindowDays < 1 || *in.DeadlineWindowDays > 365) {
			http.Error(w, "deadline_window_days must be between 1 and 365", http.StatusBadRequest)
			return
		}

		var id int64
		err := pool.QueryRow(req.Context(), `
			INSERT INTO saved_searches
				(user_id, role_query, location_query, skill_tags,
				 deadline_window_days, frequency, field, opportunity_type)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
			RETURNING id
		`, userID, nullIfEmpty(in.RoleQuery), nullIfEmpty(in.LocationQuery),
			in.SkillTags, in.DeadlineWindowDays, in.Frequency,
			nullIfEmpty(in.Field), nullIfEmpty(in.OpportunityType),
		).Scan(&id)
		if err != nil {
			log.Printf("saved-searches: insert: %v", err)
			http.Error(w, "could not create saved search", http.StatusInternalServerError)
			return
		}
		writeJSON(w, http.StatusCreated, map[string]any{"id": id})
	}
}

// --- POST /admin/sources (admin only) ---

// sourceInput maps onto the sources columns from migration 0001.
type sourceInput struct {
	Name       string          `json:"name"`
	SourceType string          `json:"source_type"`
	Config     json.RawMessage `json:"config"`
	IsActive   *bool           `json:"is_active"`
}

func handleCreateSource(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		var in sourceInput
		if !decodeJSONBody(w, req, &in) {
			return
		}

		in.Name = strings.TrimSpace(in.Name)
		if in.Name == "" {
			http.Error(w, "name is required", http.StatusBadRequest)
			return
		}
		switch in.SourceType {
		case "aggregator_scrape", "monitored_channel", "crowd_submission":
			// matches the CHECK constraint on sources.source_type
		case "":
			http.Error(w, "source_type is required", http.StatusBadRequest)
			return
		default:
			http.Error(w, "source_type must be aggregator_scrape, monitored_channel, or crowd_submission", http.StatusBadRequest)
			return
		}
		isActive := true
		if in.IsActive != nil {
			isActive = *in.IsActive
		}

		var id int64
		err := pool.QueryRow(req.Context(), `
			INSERT INTO sources (name, source_type, config, is_active)
			VALUES ($1, $2, $3, $4)
			RETURNING id
		`, in.Name, in.SourceType, in.Config, isActive).Scan(&id)
		if err != nil {
			log.Printf("sources: insert: %v", err)
			http.Error(w, "could not create source", http.StatusInternalServerError)
			return
		}
		writeJSON(w, http.StatusCreated, map[string]any{"id": id})
	}
}

// --- PATCH /admin/users/{id}/role (admin only) ---

// userRoleInput maps onto users.role / users.can_repost from
// migration 0002. can_repost is optional — only updated when present.
type userRoleInput struct {
	Role      string `json:"role"`
	CanRepost *bool  `json:"can_repost"`
}

func handleUpdateUserRole(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid user id", http.StatusBadRequest)
			return
		}

		var in userRoleInput
		if !decodeJSONBody(w, req, &in) {
			return
		}
		switch in.Role {
		case "user", "reviewer", "admin":
			// matches the CHECK constraint on users.role
		case "":
			http.Error(w, "role is required", http.StatusBadRequest)
			return
		default:
			http.Error(w, "role must be user, reviewer, or admin", http.StatusBadRequest)
			return
		}

		// Guard against demoting the last admin — without it a single
		// mis-click can lock every admin route. Cheap count check;
		// accept the tiny race (two admins demoting each other in the
		// same instant) as an acceptable residual risk for this size
		// of system.
		if in.Role != "admin" {
			var isAdmin, isLast bool
			err := pool.QueryRow(req.Context(), `
				SELECT EXISTS(SELECT 1 FROM users WHERE id = $1 AND role = 'admin'),
				       (SELECT COUNT(*) FROM users WHERE role = 'admin') <= 1
			`, id).Scan(&isAdmin, &isLast)
			if err != nil {
				log.Printf("users: role guard: %v", err)
				http.Error(w, "could not update user role", http.StatusInternalServerError)
				return
			}
			if isAdmin && isLast {
				http.Error(w, "cannot demote the last admin", http.StatusConflict)
				return
			}
		}

		tag, err := pool.Exec(req.Context(), `
			UPDATE users
			SET role = $1,
			    can_repost = COALESCE($2, can_repost)
			WHERE id = $3
		`, in.Role, in.CanRepost, id)
		if err != nil {
			log.Printf("users: update role: %v", err)
			http.Error(w, "could not update user role", http.StatusInternalServerError)
			return
		}
		if tag.RowsAffected() == 0 {
			http.Error(w, "user not found", http.StatusNotFound)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"id": id, "role": in.Role})
	}
}

// nullIfEmpty maps "" to SQL NULL for optional text columns.
func nullIfEmpty(s string) any {
	if s == "" {
		return nil
	}
	return s
}

// savedSearchRow is the JSON shape for saved-search CRUD responses.
// RoleQuery/LocationQuery are pointers because the columns are NULLable.
type savedSearchRow struct {
	ID                 int64    `json:"id"`
	RoleQuery          *string  `json:"role_query,omitempty"`
	LocationQuery      *string  `json:"location_query,omitempty"`
	SkillTags          []string `json:"skill_tags"`
	DeadlineWindowDays *int     `json:"deadline_window_days,omitempty"`
	Frequency          string   `json:"frequency"`
	Field              *string  `json:"field,omitempty"`
	OpportunityType    *string  `json:"opportunity_type,omitempty"`
	CreatedAt          string   `json:"created_at"`
}

// handleListSavedSearches implements GET /saved-searches — returns the
// caller's own saved searches, newest first. Rate limited to 60/hour per
// authenticated user.
func handleListSavedSearches(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		rows, err := pool.Query(req.Context(), `
			SELECT id, role_query, location_query, skill_tags,
			       deadline_window_days, frequency, field, opportunity_type,
			       created_at
			FROM saved_searches
			WHERE user_id = $1 AND is_active = TRUE
			ORDER BY created_at DESC
		`, userID)
		if err != nil {
			http.Error(w, "query error: "+err.Error(), http.StatusInternalServerError)
			return
		}
		defer rows.Close()

		var out []savedSearchRow
		for rows.Next() {
			var s savedSearchRow
		var createdAt time.Time
		if err := rows.Scan(&s.ID, &s.RoleQuery, &s.LocationQuery,
			&s.SkillTags, &s.DeadlineWindowDays, &s.Frequency,
			&s.Field, &s.OpportunityType, &createdAt); err != nil {
			http.Error(w, "scan error: "+err.Error(), http.StatusInternalServerError)
			return
		}
		s.CreatedAt = createdAt.Format("2006-01-02T15:04:05Z07:00")
			out = append(out, s)
		}
		if out == nil {
			out = []savedSearchRow{}
		}
		writeJSON(w, http.StatusOK, out)
	}
}

// savedSearchPatchInput is the request body for PATCH /saved-searches/{id}.
type savedSearchPatchInput struct {
	RoleQuery          *string  `json:"role_query"`
	LocationQuery      *string  `json:"location_query"`
	SkillTags          []string `json:"skill_tags"`
	DeadlineWindowDays *int     `json:"deadline_window_days"`
	Frequency          *string  `json:"frequency"`
	Field              *string  `json:"field"`
	OpportunityType    *string  `json:"opportunity_type"`
	// IsActive restores a soft-deleted search. The Undo action in the
	// delete toast uses it to bring an alert back.
	IsActive *bool `json:"is_active"`
}

// handlePatchSavedSearch implements PATCH /saved-searches/{id} — updates
// any subset of the create fields. Returns 404 for both not-found and
// not-owned (enumeration-safe).
func handlePatchSavedSearch(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid saved search id", http.StatusBadRequest)
			return
		}

		var in savedSearchPatchInput
		if !decodeJSONBody(w, req, &in) {
			return
		}

		// Validate frequency if present.
		if in.Frequency != nil {
			switch *in.Frequency {
			case "daily", "weekly", "paused":
			default:
				http.Error(w, "frequency must be daily, weekly or paused", http.StatusBadRequest)
				return
			}
		}
		// Validate deadline_window_days if present.
		if in.DeadlineWindowDays != nil {
			if *in.DeadlineWindowDays < 1 || *in.DeadlineWindowDays > 365 {
				http.Error(w, "deadline_window_days must be between 1 and 365", http.StatusBadRequest)
				return
			}
		}
		// Validate the taxonomy values if present.
		if in.Field != nil && *in.Field != "" && !taxonomy.IsValidField(*in.Field) {
			http.Error(w, "field is not a known taxonomy value", http.StatusBadRequest)
			return
		}
		if in.OpportunityType != nil && *in.OpportunityType != "" && !taxonomy.IsValidOpportunityType(*in.OpportunityType) {
			http.Error(w, "opportunity_type is not a known taxonomy value", http.StatusBadRequest)
			return
		}

		// Build the UPDATE dynamically based on which fields are present.
		setClauses := []string{}
		args := []any{}
		argIdx := 1

		addSet := func(col string, val any) {
			setClauses = append(setClauses, col+" = $"+strconv.Itoa(argIdx))
			args = append(args, val)
			argIdx++
		}

		if in.RoleQuery != nil {
			addSet("role_query", nullIfEmpty(*in.RoleQuery))
		}
		if in.LocationQuery != nil {
			addSet("location_query", nullIfEmpty(*in.LocationQuery))
		}
		if in.SkillTags != nil {
			addSet("skill_tags", in.SkillTags)
		}
		if in.DeadlineWindowDays != nil {
			addSet("deadline_window_days", *in.DeadlineWindowDays)
		}
		if in.Frequency != nil {
			addSet("frequency", *in.Frequency)
		}
		if in.Field != nil {
			addSet("field", nullIfEmpty(*in.Field))
		}
		if in.OpportunityType != nil {
			addSet("opportunity_type", nullIfEmpty(*in.OpportunityType))
		}
		if in.IsActive != nil {
			addSet("is_active", *in.IsActive)
		}

		if len(setClauses) == 0 {
			http.Error(w, "no fields to update", http.StatusBadRequest)
			return
		}

		args = append(args, id, userID)
		q := `UPDATE saved_searches SET ` + strings.Join(setClauses, ", ") +
			` WHERE id = $` + strconv.Itoa(argIdx) +
			` AND user_id = $` + strconv.Itoa(argIdx+1) +
			` RETURNING id, role_query, location_query, skill_tags,
			       deadline_window_days, frequency, field, opportunity_type,
			       created_at`

		var s savedSearchRow
		var createdAt time.Time
		err = pool.QueryRow(req.Context(), q, args...).Scan(
			&s.ID, &s.RoleQuery, &s.LocationQuery, &s.SkillTags,
			&s.DeadlineWindowDays, &s.Frequency, &s.Field,
			&s.OpportunityType, &createdAt,
		)
		if err == pgx.ErrNoRows {
			http.Error(w, "saved search not found", http.StatusNotFound)
			return
		}
		if err != nil {
			http.Error(w, "could not update saved search", http.StatusInternalServerError)
			return
		}
		s.CreatedAt = createdAt.Format("2006-01-02T15:04:05Z07:00")
		writeJSON(w, http.StatusOK, s)
	}
}

// handleDeleteSavedSearch implements DELETE /saved-searches/{id} — deletes
// the caller's own saved search. Returns 404 for both not-found and
// not-owned (enumeration-safe).
//
// The row is deactivated rather than removed, so the Undo action in the
// toast can bring it back with the same id and settings. The list query
// only returns active searches, so a deleted search disappears from the
// alert list exactly as a hard delete would.
func handleDeleteSavedSearch(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		userID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid saved search id", http.StatusBadRequest)
			return
		}

		tag, err := pool.Exec(req.Context(), `
			UPDATE saved_searches
			SET is_active = FALSE
			WHERE id = $1 AND user_id = $2 AND is_active = TRUE
		`, id, userID)
		if err != nil {
			http.Error(w, "could not delete saved search", http.StatusInternalServerError)
			return
		}
		if tag.RowsAffected() == 0 {
			http.Error(w, "saved search not found", http.StatusNotFound)
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "deleted"})
	}
}

