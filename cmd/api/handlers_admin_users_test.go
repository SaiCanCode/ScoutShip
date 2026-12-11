package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"testing"

	"github.com/SaiCanCode/scoutship/internal/auth"
)

// TestListUsersAdminOnly — GET /admin/users returns the user directory for
// an admin, and the list contains every seeded user. Role denial itself is
// enforced by RequireRole at the router (covered by middleware tests); here
// we verify the happy path and payload shape.
func TestListUsersAdminOnly(t *testing.T) {
	pool := setUpTestSchema(t)

	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)
	_ = insertTestUser(t, pool, auth.RoleUser, false)

	handler := handleListUsers(pool)

	code, body := callHandler(t, handler, "GET", "/admin/users",
		adminID, auth.RoleAdmin, false)
	if code != http.StatusOK {
		t.Fatalf("GET /admin/users: expected 200, got %d: %s", code, body)
	}

	var rows []map[string]any
	if err := json.Unmarshal([]byte(body), &rows); err != nil {
		t.Fatalf("parsing response %q: %v", body, err)
	}
	if len(rows) < 2 {
		t.Errorf("expected at least 2 users (admin + user), got %d", len(rows))
	}
	for _, row := range rows {
		if _, ok := row["email"]; !ok {
			t.Error("user row missing email field")
		}
		if _, ok := row["role"]; !ok {
			t.Error("user row missing role field")
		}
		if _, ok := row["can_repost"]; !ok {
			t.Error("user row missing can_repost field")
		}
	}
}

// TestPromotedReviewerSeesRole — role changes made via
// PATCH /admin/users/{id}/role are visible to the admin directory.
func TestPromotedReviewerSeesRole(t *testing.T) {
	pool := setUpTestSchema(t)

	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)
	targetID := insertTestUser(t, pool, auth.RoleUser, false)

	patch := handleUpdateUserRole(pool)
	code, body := callHandlerWithBody(t, patch, "PATCH",
		fmt.Sprintf("/admin/users/%d/role", targetID),
		adminID, auth.RoleAdmin, true,
		map[string]any{"role": "reviewer", "can_repost": true})
	if code != http.StatusOK {
		t.Fatalf("promote to reviewer: expected 200, got %d: %s", code, body)
	}

	handler := handleListUsers(pool)
	code, body = callHandler(t, handler, "GET", "/admin/users",
		adminID, auth.RoleAdmin, false)
	if code != http.StatusOK {
		t.Fatalf("GET /admin/users after promote: expected 200, got %d", code)
	}

	var rows []map[string]any
	if err := json.Unmarshal([]byte(body), &rows); err != nil {
		t.Fatalf("parsing response: %v", err)
	}
	found := false
	for _, row := range rows {
		if row["id"] == float64(targetID) {
			found = true
			if row["role"] != "reviewer" {
				t.Errorf("role = %v, want reviewer", row["role"])
			}
			if row["can_repost"] != true {
				t.Errorf("can_repost = %v, want true", row["can_repost"])
			}
		}
	}
	if !found {
		t.Errorf("promoted user %d not found in directory", targetID)
	}
}

// TestDeleteUserRemovesAccount — DELETE /admin/users/{id} removes a normal
// user, cascading their personal rows without touching other accounts.
func TestDeleteUserRemovesAccount(t *testing.T) {
	pool := setUpTestSchema(t)

	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)
	targetID := insertTestUser(t, pool, auth.RoleUser, false)

	handler := handleDeleteUser(pool)
	code, body := callHandler(t, handler, "DELETE",
		fmt.Sprintf("/admin/users/%d", targetID),
		adminID, auth.RoleAdmin, false)
	if code != http.StatusOK {
		t.Fatalf("delete user: expected 200, got %d: %s", code, body)
	}

	var count int
	if err := pool.QueryRow(context.Background(),
		`SELECT COUNT(*) FROM users WHERE id = $1`, targetID).Scan(&count); err != nil {
		t.Fatalf("counting deleted user: %v", err)
	}
	if count != 0 {
		t.Errorf("user %d still present after delete", targetID)
	}
}

// TestDeleteUserRefusesLastAdmin — the final admin cannot be deleted, since
// that would lock every admin route just like demoting them would.
func TestDeleteUserRefusesLastAdmin(t *testing.T) {
	pool := setUpTestSchema(t)

	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)

	handler := handleDeleteUser(pool)
	code, body := callHandler(t, handler, "DELETE",
		fmt.Sprintf("/admin/users/%d", adminID),
		adminID, auth.RoleAdmin, false)
	if code != http.StatusConflict {
		t.Fatalf("delete last admin: expected 409, got %d: %s", code, body)
	}

	var count int
	if err := pool.QueryRow(context.Background(),
		`SELECT COUNT(*) FROM users WHERE id = $1`, adminID).Scan(&count); err != nil {
		t.Fatalf("counting admin: %v", err)
	}
	if count != 1 {
		t.Errorf("last admin %d was deleted", adminID)
	}
}

// TestDeleteUserNotFound — deleting a missing id returns 404.
func TestDeleteUserNotFound(t *testing.T) {
	pool := setUpTestSchema(t)

	adminID := insertTestUser(t, pool, auth.RoleAdmin, false)

	handler := handleDeleteUser(pool)
	code, body := callHandler(t, handler, "DELETE", "/admin/users/999999",
		adminID, auth.RoleAdmin, false)
	if code != http.StatusNotFound {
		t.Fatalf("delete missing user: expected 404, got %d: %s", code, body)
	}
}
