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
	"github.com/SaiCanCode/scoutship/internal/mail"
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

	var sender mail.Sender
	switch cfg.MailProvider {
	case "resend":
		if cfg.ResendAPIKey == "" {
			log.Fatalf("MAIL_PROVIDER=resend but RESEND_API_KEY is empty")
		}
		sender = mail.NewResendSender(cfg.ResendAPIKey, cfg.MailFromAddress)
	case "log":
		sender = mail.LogSender{}
	default:
		log.Fatalf("unknown MAIL_PROVIDER %q (use 'resend' or 'log')", cfg.MailProvider)
	}
	otpStore := auth.NewOTPStore(pool)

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

	r.With(httprate.LimitByIP(5, time.Minute)).Post("/auth/send-code", handleSendOTC(pool, otpStore, sender))
	r.With(httprate.LimitByIP(5, time.Minute)).Post("/auth/verify-code", handleVerifyOTC(pool, otpStore, authn))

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

func handleSendOTC(pool *pgxpool.Pool, store *auth.OTPStore, sender mail.Sender) http.HandlerFunc {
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

		// Clean up expired codes first to keep the table small.
		if err := store.CleanupExpired(req.Context()); err != nil {
			log.Printf("send-code: cleanup expired: %v", err)
		}

		// Check lockout before doing anything else.
		locked, err := store.IsLocked(req.Context(), email)
		if err != nil {
			log.Printf("send-code: check lock: %v", err)
			http.Error(w, "could not process request", http.StatusInternalServerError)
			return
		}
		if locked {
			http.Error(w, "too many attempts; try again later", http.StatusTooManyRequests)
			return
		}

		code, err := auth.GenerateCode()
		if err != nil {
			log.Printf("send-code: generate code: %v", err)
			http.Error(w, "could not generate code", http.StatusInternalServerError)
			return
		}

		codeHash, err := auth.HashCode(code)
		if err != nil {
			log.Printf("send-code: hash code: %v", err)
			http.Error(w, "could not generate code", http.StatusInternalServerError)
			return
		}

		expiresAt := time.Now().Add(auth.OTPExpiry)
		if _, err := store.Create(req.Context(), email, codeHash, expiresAt); err != nil {
			log.Printf("send-code: store code: %v", err)
			http.Error(w, "could not store code", http.StatusInternalServerError)
			return
		}

		bodyHTML := fmt.Sprintf(
			"<p>Your Scoutship login code is <strong>%s</strong>.</p><p>It expires in 15 minutes.</p>",
			code,
		)
		if err := sender.Send(email, "Your Scoutship login code", bodyHTML); err != nil {
			log.Printf("send-code: send email: %v", err)
			// Don't reveal whether email was sent — return success regardless.
			// In dev (LogSender) the code is printed to stdout.
		}

		// Always return 202 regardless of whether the email exists or was sent,
		// to prevent email enumeration.
		writeJSON(w, http.StatusAccepted, map[string]string{"status": "code sent"})
	}
}

func handleVerifyOTC(pool *pgxpool.Pool, store *auth.OTPStore, authn *auth.Authenticator) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		var body struct {
			Email string `json:"email"`
			Code  string `json:"code"`
		}
		if err := json.NewDecoder(req.Body).Decode(&body); err != nil {
			http.Error(w, "invalid JSON body", http.StatusBadRequest)
			return
		}

		email := strings.TrimSpace(body.Email)
		code := strings.TrimSpace(body.Code)
		if email == "" || !strings.Contains(email, "@") {
			http.Error(w, "valid email required", http.StatusBadRequest)
			return
		}
		if !auth.ValidateCodeFormat(code) {
			http.Error(w, "invalid code format", http.StatusBadRequest)
			return
		}

		// Check lockout.
		locked, err := store.IsLocked(req.Context(), email)
		if err != nil {
			log.Printf("verify-code: check lock: %v", err)
			http.Error(w, "could not process request", http.StatusInternalServerError)
			return
		}
		if locked {
			http.Error(w, "too many failed attempts; try again later", http.StatusTooManyRequests)
			return
		}

		ok, err := store.Consume(req.Context(), email, code)
		if err != nil {
			log.Printf("verify-code: consume code: %v", err)
			http.Error(w, "could not verify code", http.StatusInternalServerError)
			return
		}
		if !ok {
			// Increment attempts and possibly lock.
			if err := store.MarkAttempt(req.Context(), email); err != nil {
				log.Printf("verify-code: mark attempt: %v", err)
			}
			http.Error(w, "invalid or expired code", http.StatusUnauthorized)
			return
		}

		// Code verified. Find or create the user.
		var id int64
		var role auth.Role
		var canRepost bool
		err = pool.QueryRow(req.Context(), `
			INSERT INTO users (email, role, can_repost)
			VALUES ($1, 'user', FALSE)
			ON CONFLICT (email) DO UPDATE SET email = EXCLUDED.email
			RETURNING id, role, can_repost
		`, email).Scan(&id, &role, &canRepost)
		if err != nil {
			log.Printf("verify-code: insert/select user: %v", err)
			http.Error(w, "could not create account", http.StatusInternalServerError)
			return
		}

		tokenStr, err := authn.IssueToken(id, role, canRepost, time.Hour*24)
		if err != nil {
			log.Printf("verify-code: issue token: %v", err)
			http.Error(w, "could not issue session", http.StatusInternalServerError)
			return
		}

		writeJSON(w, http.StatusOK, map[string]string{"token": tokenStr})
	}
}
