package main

import (
	"log"
	"net/http"
	"strconv"

	"github.com/jackc/pgx/v5/pgxpool"
)

// handleDeleteUser implements DELETE /admin/users/{id} — permanently removes
// a user and their personal data. Admin-only (enforced by RequireRole on the
// route). Runs in a transaction because several tables reference users without
// ON DELETE actions: ownership-only rows (saved searches, feedback) are
// deleted, while audit/history rows (submissions, reposts) are detached by
// nulling their user columns so the opportunity record survives. Refuses to
// delete the last remaining admin, mirroring the demotion guard in
// handleUpdateUserRole.
func handleDeleteUser(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid user id", http.StatusBadRequest)
			return
		}

		ctx := req.Context()
		tx, err := pool.Begin(ctx)
		if err != nil {
			log.Printf("users: delete: begin: %v", err)
			http.Error(w, "could not delete user", http.StatusInternalServerError)
			return
		}
		defer tx.Rollback(ctx)

		// Last-admin guard — deleting the only admin would lock every
		// admin route just like demoting them would.
		var isAdmin, isLast bool
		err = tx.QueryRow(ctx, `
			SELECT EXISTS(SELECT 1 FROM users WHERE id = $1 AND role = 'admin'),
			       (SELECT COUNT(*) FROM users WHERE role = 'admin') <= 1
		`, id).Scan(&isAdmin, &isLast)
		if err != nil {
			log.Printf("users: delete guard: %v", err)
			http.Error(w, "could not delete user", http.StatusInternalServerError)
			return
		}
		if isAdmin && isLast {
			http.Error(w, "cannot delete the last admin", http.StatusConflict)
			return
		}

		// Detach audit/history references; keep the underlying records.
		detach := []string{
			`UPDATE submissions SET submitted_by_user_id = NULL WHERE submitted_by_user_id = $1`,
			`UPDATE submissions SET reviewed_by = NULL WHERE reviewed_by = $1`,
			`UPDATE postings SET reposted_by = NULL WHERE reposted_by = $1`,
		}
		for _, q := range detach {
			if _, err := tx.Exec(ctx, q, id); err != nil {
				log.Printf("users: delete: detach: %v", err)
				http.Error(w, "could not delete user", http.StatusInternalServerError)
				return
			}
		}

		// Delete ownership-only rows. pending_alerts references saved
		// searches, so clear those first to satisfy the FK.
		cascade := []string{
			`DELETE FROM pending_alerts WHERE saved_search_id IN (SELECT id FROM saved_searches WHERE user_id = $1)`,
			`DELETE FROM saved_searches WHERE user_id = $1`,
			`DELETE FROM feedback WHERE user_id = $1`,
		}
		for _, q := range cascade {
			if _, err := tx.Exec(ctx, q, id); err != nil {
				log.Printf("users: delete: cascade: %v", err)
				http.Error(w, "could not delete user", http.StatusInternalServerError)
				return
			}
		}

		tag, err := tx.Exec(ctx, `DELETE FROM users WHERE id = $1`, id)
		if err != nil {
			log.Printf("users: delete: %v", err)
			http.Error(w, "could not delete user", http.StatusInternalServerError)
			return
		}
		if tag.RowsAffected() == 0 {
			http.Error(w, "user not found", http.StatusNotFound)
			return
		}

		if err := tx.Commit(ctx); err != nil {
			log.Printf("users: delete: commit: %v", err)
			http.Error(w, "could not delete user", http.StatusInternalServerError)
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"id": id, "status": "deleted"})
	}
}

// handleListUsers implements GET /admin/users — the caller directory an
// admin needs for role management. Admin-only (enforced by RequireRole on
// the route); returns id, email, role, and can_repost for every user,
// newest first. Deliberately excludes nothing: admins already hold the
// most privileged role in the system.
func handleListUsers(pool *pgxpool.Pool) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		limit := 500
		if v := req.URL.Query().Get("limit"); v != "" {
			n, err := strconv.Atoi(v)
			if err != nil || n < 1 || n > 500 {
				http.Error(w, "limit must be an integer between 1 and 500", http.StatusBadRequest)
				return
			}
			limit = n
		}

		rows, err := pool.Query(req.Context(), `
			SELECT id, email, role, can_repost
			FROM users
			ORDER BY created_at DESC, id DESC
			LIMIT $1
		`, limit)
		if err != nil {
			log.Printf("admin users: listing: %v", err)
			http.Error(w, "could not load users", http.StatusInternalServerError)
			return
		}
		defer rows.Close()

		type userRow struct {
			ID        int64  `json:"id"`
			Email     string `json:"email"`
			Role      string `json:"role"`
			CanRepost bool   `json:"can_repost"`
		}

		out := []userRow{}
		for rows.Next() {
			var u userRow
			if err := rows.Scan(&u.ID, &u.Email, &u.Role, &u.CanRepost); err != nil {
				log.Printf("admin users: scan: %v", err)
				http.Error(w, "could not load users", http.StatusInternalServerError)
				return
			}
			out = append(out, u)
		}
		if err := rows.Err(); err != nil {
			log.Printf("admin users: rows: %v", err)
			http.Error(w, "could not load users", http.StatusInternalServerError)
			return
		}
		writeJSON(w, http.StatusOK, out)
	}
}
