package main

import (
	"context"
	"encoding/json"
	"log"
	"net/http"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/config"
	"github.com/SaiCanCode/scoutship/internal/db"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/go-chi/chi/v5"
	"github.com/joho/godotenv"
)

func main() {
	ctx := context.Background()

	// Ignored deliberately: in production there's no .env file at all
	// (real env vars are injected by the host/container), so a missing
	// file here is expected, not a failure. config.Load() below still
	// enforces that every required var is actually present.
	_ = godotenv.Load()

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	pool, err := db.New(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Fatalf("db connection failed: %v", err)
	}
	defer pool.Close()

	postingsRepo := postings.NewRepository(pool)
	authn := auth.NewAuthenticator(cfg.JWTSecret)

	r := chi.NewRouter()

	// --- Public: no auth ---
	r.Get("/health", func(w http.ResponseWriter, req *http.Request) {
		w.WriteHeader(http.StatusOK)
		w.Write([]byte("ok"))
	})

	r.Get("/postings", func(w http.ResponseWriter, req *http.Request) {
		q := req.URL.Query()
		results, err := postingsRepo.Search(req.Context(), q.Get("role"), q.Get("location"), nil)
		if err != nil {
			http.Error(w, err.Error(), http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(results)
	})

	// TODO: r.Post("/auth/magic-link", requestMagicLink)

	// --- Authenticated: any logged-in user ---
	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware)

		// TODO: r.Post("/saved-searches", createSavedSearch)
		// TODO: r.Post("/submissions", createSubmission)

		// can_repost is a flag, not a role — gated separately, see
		// internal/auth/middleware.go's RequireRepost doc comment.
		r.With(auth.RequireRepost).Post("/postings/{id}/repost", func(w http.ResponseWriter, req *http.Request) {
			// TODO: mark postings.reposted_by/reposted_at
			w.WriteHeader(http.StatusNotImplemented)
		})
	})

	// --- Reviewer or admin ---
	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware, auth.RequireRole(auth.RoleReviewer, auth.RoleAdmin))

		r.Get("/admin/submissions", func(w http.ResponseWriter, req *http.Request) {
			// TODO: list pending_review submissions
			w.WriteHeader(http.StatusNotImplemented)
		})
		r.Post("/admin/submissions/{id}/approve", func(w http.ResponseWriter, req *http.Request) {
			// TODO: set reviewed_by/reviewed_at, status=approved, create postings row
			w.WriteHeader(http.StatusNotImplemented)
		})
		r.Post("/admin/submissions/{id}/reject", func(w http.ResponseWriter, req *http.Request) {
			// TODO: set reviewed_by/reviewed_at, status=rejected
			w.WriteHeader(http.StatusNotImplemented)
		})
	})

	// --- Admin only ---
	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware, auth.RequireRole(auth.RoleAdmin))

		// TODO: r.Post("/admin/sources", createSource)
		// TODO: r.Patch("/admin/users/{id}/role", updateUserRole)
	})

	addr := ":8080"
	log.Printf("api listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, r))
}
