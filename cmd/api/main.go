package main

import (
	"context"
	"encoding/json"
	"log"
	"net/http"
	"os"

	"github.com/go-chi/chi/v5"
	"github.com/SaiCanCode/scoutship/internal/db"
	"github.com/SaiCanCode/scoutship/internal/postings"
)

func main() {
	ctx := context.Background()

	dsn := os.Getenv("DATABASE_URL")
	if dsn == "" {
		log.Fatal("DATABASE_URL is required")
	}

	pool, err := db.New(ctx, dsn)
	if err != nil {
		log.Fatalf("db connection failed: %v", err)
	}
	defer pool.Close()

	postingsRepo := postings.NewRepository(pool)

	r := chi.NewRouter()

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

	r.Get("/health", func(w http.ResponseWriter, req *http.Request) {
		w.WriteHeader(http.StatusOK)
		w.Write([]byte("ok"))
	})

	// TODO next: POST /saved-searches, POST /submissions

	addr := ":8080"
	log.Printf("api listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, r))
}
