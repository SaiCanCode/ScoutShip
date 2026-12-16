package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/config"
	"github.com/SaiCanCode/scoutship/internal/db"
	"github.com/SaiCanCode/scoutship/internal/feedback"
	"github.com/SaiCanCode/scoutship/internal/interests"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/SaiCanCode/scoutship/internal/submissions"
	"github.com/SaiCanCode/scoutship/internal/vision"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/cors"
	"github.com/go-chi/httprate"
	"github.com/joho/godotenv"
	"github.com/jackc/pgx/v5/pgxpool"
)

func main() {
	ctx := context.Background()

	_ = godotenv.Load()

	cfg, err := config.Load()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	// Format-agnostic sanity check: Google migrated API keys off the old
	// "AIza" prefix (new keys look like "AQ.Ab8…"), so a prefix allowlist
	// would produce false warnings. Only flag a missing/blank key — the
	// definitive validity test is whether a vision call succeeds.
	if strings.TrimSpace(cfg.GeminiAPIKey) == "" {
		log.Printf("WARN: GEMINI_API_KEY is empty — vision extraction will fail silently")
	}

	pool, err := db.New(ctx, cfg.DatabaseURL)
	if err != nil {
		log.Fatalf("db connection failed: %v", err)
	}
	defer pool.Close()

	postingsRepo := postings.NewRepository(pool)
	submissionsRepo := submissions.NewRepository(pool)
	interestRepo := interests.NewRepository(pool)
	feedbackRepo := feedback.NewRepository(pool)
	visionClient := vision.NewClient(cfg.GeminiAPIKey)
	authn := auth.NewAuthenticator(cfg.JWTSecret)

	r := chi.NewRouter()

	r.Use(cors.Handler(cors.Options{
		AllowedOrigins: []string{
			"http://localhost:*", "https://localhost:*",
			"http://127.0.0.1:*", "https://127.0.0.1:*",
		},
		AllowedMethods:   []string{"GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"Accept", "Authorization", "Content-Type"},
		AllowCredentials: true,
	}))

	r.Get("/health", func(w http.ResponseWriter, req *http.Request) {
		w.WriteHeader(http.StatusOK)
		w.Write([]byte("ok"))
	})

	r.With(httprate.LimitByIP(100, 15*time.Minute)).Get("/postings", handleSearchPostings(postingsRepo))
	r.Get("/postings/{id}", handleGetPosting(postingsRepo))

	r.Post("/auth/login", handleLogin(pool, authn))

	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware)

		r.Get("/me", handleMe(interestRepo))
		r.Patch("/me/interests", handleMeInterests(interestRepo))

		r.With(httprate.LimitByIP(5, time.Hour)).Post("/submissions", handleSubmitSubmission(submissionsRepo, visionClient))

		r.With(httprate.LimitByIP(20, time.Hour)).Post("/saved-searches", handleCreateSavedSearch(pool))
		r.With(httprate.LimitByIP(60, time.Hour)).Get("/saved-searches", handleListSavedSearches(pool))
		r.With(httprate.LimitByIP(20, time.Hour)).Patch("/saved-searches/{id}", handlePatchSavedSearch(pool))
		r.With(httprate.LimitByIP(20, time.Hour)).Delete("/saved-searches/{id}", handleDeleteSavedSearch(pool))

		r.With(auth.RequireRepost).Post("/postings/{id}/repost", handleRepost(postingsRepo))

		r.With(httprate.LimitByIP(10, 24*time.Hour)).Post("/feedback", handleCreateFeedback(feedbackRepo))
	})

	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware, auth.RequireRole(auth.RoleReviewer, auth.RoleAdmin))

		r.Get("/admin/submissions", handleListPendingSubmissions(submissionsRepo))
		r.Get("/admin/submissions/{id}/image", handleSubmissionImage(submissionsRepo))
		r.Post("/admin/submissions/{id}/approve", handleApproveSubmission(submissionsRepo, postingsRepo))
		r.Post("/admin/submissions/{id}/reject", handleRejectSubmission(submissionsRepo))

		r.Get("/admin/feedback", handleListFeedback(feedbackRepo))
	})

	r.Group(func(r chi.Router) {
		r.Use(authn.Middleware, auth.RequireRole(auth.RoleAdmin))

		r.Post("/admin/sources", handleCreateSource(pool))
		r.Patch("/admin/users/{id}/role", handleUpdateUserRole(pool))
		r.Delete("/admin/users/{id}", handleDeleteUser(pool))
		r.Get("/admin/users", handleListUsers(pool))
	})

	addr := ":8080"
	log.Printf("api listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, r))
}

func userRateLimit(limit int, interval time.Duration) func(http.Handler) http.Handler {
	return httprate.LimitBy(limit, interval, func(r *http.Request) (string, error) {
		var key string
		if uid, ok := auth.UserIDFromContext(r.Context()); ok {
			key = fmt.Sprintf("user:%d", uid)
		} else {
			key = "anonymous"
		}
		return key, nil
	})
}

func handleLogin(pool *pgxpool.Pool, authn *auth.Authenticator) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		var body struct {
			Email string `json:"email"`
		}
		if err := json.NewDecoder(req.Body).Decode(&body); err != nil {
			http.Error(w, "invalid JSON body", http.StatusBadRequest)
			return
		}

		email := strings.TrimSpace(body.Email)
		if email == "" || !strings.Contains(email, "@") {
			http.Error(w, "valid email required", http.StatusBadRequest)
			return
		}

		var id int64
		var role auth.Role
		var canRepost bool
		err := pool.QueryRow(req.Context(), `
			INSERT INTO users (email, role, can_repost)
			VALUES ($1, 'user', FALSE)
			ON CONFLICT (email) DO UPDATE SET email = EXCLUDED.email
			RETURNING id, role, can_repost
		`, email).Scan(&id, &role, &canRepost)
		if err != nil {
			log.Printf("login: insert/select user: %v", err)
			http.Error(w, "could not create account", http.StatusInternalServerError)
			return
		}

		tokenStr, err := authn.IssueToken(id, role, canRepost, time.Hour*24)
		if err != nil {
			http.Error(w, "could not issue session", http.StatusInternalServerError)
			return
		}

		writeJSON(w, http.StatusOK, map[string]string{"token": tokenStr})
	}
}
