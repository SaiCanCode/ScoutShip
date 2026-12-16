package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/SaiCanCode/scoutship/internal/auth"
	"github.com/SaiCanCode/scoutship/internal/phash"
	"github.com/SaiCanCode/scoutship/internal/postings"
	"github.com/SaiCanCode/scoutship/internal/submissions"
	"github.com/SaiCanCode/scoutship/internal/taxonomy"
	"github.com/SaiCanCode/scoutship/internal/vision"
	"github.com/go-chi/chi/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// Hamming distance under which two phashes are considered the same
// screenshot. From the handler spec — tune empirically against real
// submissions once there's volume.
const duplicatePhashThreshold = 10

// Where uploaded submission screenshots are stored, relative to the
// API process working directory. Spec: ./uploads/submissions/<uuid>.jpg
const uploadDir = "uploads/submissions"

// handleSubmitSubmission implements POST /submissions (authenticated,
// any role). multipart/form-data with a text field and/or an image
// file; at least one required. The ordering inside matters: the phash
// near-duplicate check runs BEFORE the Gemini call — never spend
// extraction money on a screenshot we already have.
func handleSubmitSubmission(repo *submissions.Repository, visionClient *vision.Client) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		// 32 MiB cap; anything larger is not a phone screenshot.
		if err := req.ParseMultipartForm(32 << 20); err != nil {
			http.Error(w, "invalid multipart form: "+err.Error(), http.StatusBadRequest)
			return
		}
		text := strings.TrimSpace(req.FormValue("text"))
		note := strings.TrimSpace(req.FormValue("note"))

		var imageBytes []byte
		var mimeType string
		if file, header, err := req.FormFile("image"); err == nil {
			defer file.Close()
			const maxImageBytes = 10 << 20 // 10 MiB
			imageBytes, err = io.ReadAll(io.LimitReader(file, maxImageBytes+1))
			if err != nil {
				http.Error(w, "reading image: "+err.Error(), http.StatusBadRequest)
				return
			}
			if len(imageBytes) > maxImageBytes {
				http.Error(w, "image too large (max 10 MiB)", http.StatusRequestEntityTooLarge)
				return
			}
			mimeType = header.Header.Get("Content-Type")
		} else if !errors.Is(err, http.ErrMissingFile) {
			http.Error(w, "reading image field: "+err.Error(), http.StatusBadRequest)
			return
		}

		if text == "" && len(imageBytes) == 0 {
			http.Error(w, "either a text field or an image file is required", http.StatusBadRequest)
			return
		}

		var imagePhash *string
		var imagePath *string
		var parsed vision.ExtractedFields
		var haveParsed bool

		if len(imageBytes) > 0 {
			// 1. Perceptual hash of the screenshot.
			hash, err := phash.Compute(imageBytes)
			if err != nil {
				// Undecodable bytes: we can't dedupe what we can't
				// hash, and the dedup check must never be skipped —
				// so reject rather than bypass.
				log.Printf("submit: phash compute failed: %v", err)
				http.Error(w, "image could not be decoded", http.StatusBadRequest)
				return
			}
			imagePhash = &hash

			// 2. Near-duplicate check, before Gemini (cost-saving —
			// never skip). Fail closed on lookup errors: proceeding
			// would silently skip the check, and if the DB is down
			// the insert below would fail anyway.
			dup, err := repo.FindNearDuplicate(req.Context(), hash, duplicatePhashThreshold)
			if err != nil {
				log.Printf("submit: near-duplicate lookup failed: %v", err)
				http.Error(w, "could not check for duplicates", http.StatusInternalServerError)
				return
			}
			if dup != nil {
				writeJSON(w, http.StatusConflict, map[string]any{"duplicate_of": dup.ID})
				return
			}

			// 3. Store the image under a server-generated name — the
			// client's filename is never trusted. Extension is
			// nominally .jpg per spec; nothing downstream relies on
			// it (image decoding sniffs magic bytes, Gemini gets the
			// real mime type).
			if err := os.MkdirAll(uploadDir, 0o755); err != nil {
				log.Printf("submit: creating upload dir: %v", err)
				http.Error(w, "could not store image", http.StatusInternalServerError)
				return
			}
			path := filepath.Join(uploadDir, uuid.NewString()+".jpg")
			if err := os.WriteFile(path, imageBytes, 0o644); err != nil {
				log.Printf("submit: writing image: %v", err)
				http.Error(w, "could not store image", http.StatusInternalServerError)
				return
			}
			imagePath = &path

			// 4. Gemini extraction. Failure must NOT block the
			// submission — the image is already on disk and a human
			// reviewer can fill in what extraction missed.
			fields, err := visionClient.Extract(req.Context(), imageBytes, mimeType)
			if err != nil {
				log.Printf("submit: gemini extraction failed (submission continues, manual review): %v", err)
			} else {
				parsed = fields
				haveParsed = true
			}
		}
		// 5. No image (or text-only path): Gemini is never called.

		// Client-supplied text wins over the Gemini summary.
		rawText := text
		if rawText == "" {
			rawText = parsed.Summary
		}
		// raw_text is NOT NULL in the schema (migration 0001), so an
		// image-only submission whose Gemini extraction failed has
		// nothing natural to store — use a placeholder so the
		// submission (and its already-saved screenshot) still reaches
		// the review queue instead of erroring on insert.
		if rawText == "" && imagePath != nil {
			rawText = "[image submission — vision extraction unavailable; see stored screenshot]"
		}

		// 6. Insert. Status is forced to pending_review inside the
		// repository — not trusted from here.
		var submittedBy *int64
		if uid, ok := auth.UserIDFromContext(req.Context()); ok {
			submittedBy = &uid
		}

		var notePtr *string
		if note != "" {
			notePtr = &note
		}

		s := submissions.Submission{
			SubmittedByUserID: submittedBy,
			RawText:           rawText,
			ImagePath:         imagePath,
			ImagePhash:        imagePhash,
			Note:              notePtr,
		}
		if haveParsed {
			b, err := json.Marshal(parsed)
			if err != nil {
				// ExtractedFields is plain JSON types — unreachable,
				// but a broken parse must not kill the submission.
				log.Printf("submit: marshaling parsed fields: %v", err)
			}
			s.ParsedFields = b
		}

		id, err := repo.Create(req.Context(), s)
		if err != nil {
			log.Printf("submit: creating submission: %v", err)
			http.Error(w, "could not save submission", http.StatusInternalServerError)
			return
		}

		writeJSON(w, http.StatusCreated, map[string]any{
			"id":     id,
			"status": submissions.StatusPendingReview,
		})
	}
}

// submissionDTO is the wire shape for the review queue. The repository
// struct has no json tags on purpose (it mirrors the DB columns), so
// serializing it directly would emit Go field names (ID, RawText, ...)
// while every client and the documented API contract use snake_case.
// Keeping the mapping explicit makes the contract obvious and testable.
type submissionDTO struct {
	ID                int64           `json:"id"`
	SubmittedByUserID *int64          `json:"submitted_by_user_id"`
	SubmittedByEmail  *string         `json:"submitted_by_email,omitempty"`
	RawText           string          `json:"raw_text"`
	Note              *string         `json:"note"`
	ImagePath         *string         `json:"image_path"`
	ParsedFields      json.RawMessage `json:"parsed_fields"`
	Status            string          `json:"status"`
	CreatedAt         time.Time       `json:"created_at"`
}

func newSubmissionDTO(s submissions.Submission) submissionDTO {
	return submissionDTO{
		ID:                s.ID,
		SubmittedByUserID: s.SubmittedByUserID,
		SubmittedByEmail:  s.SubmittedByEmail,
		RawText:           s.RawText,
		Note:              s.Note,
		ImagePath:         s.ImagePath,
		ParsedFields:      s.ParsedFields,
		Status:            string(s.Status),
		CreatedAt:         s.CreatedAt,
	}
}

// handleListPendingSubmissions implements GET /admin/submissions —
// the review queue, oldest first. Includes image_path (and the frozen
// parsed_fields) so the review UI can show the original screenshot
// next to what Gemini extracted from it.
func handleListPendingSubmissions(repo *submissions.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		limit := 100
		if v := req.URL.Query().Get("limit"); v != "" {
			n, err := strconv.Atoi(v)
			if err != nil || n < 1 || n > 500 {
				http.Error(w, "limit must be an integer between 1 and 500", http.StatusBadRequest)
				return
			}
			limit = n
		}

		items, err := repo.ListPending(req.Context(), limit)
		if err != nil {
			log.Printf("admin submissions: listing: %v", err)
			http.Error(w, "could not load submissions", http.StatusInternalServerError)
			return
		}
		if items == nil {
			items = []submissions.Submission{} // encode [] not null
		}
		out := make([]submissionDTO, len(items))
		for i, s := range items {
			out[i] = newSubmissionDTO(s)
		}
		writeJSON(w, http.StatusOK, out)
	}
}

// handleApproveSubmission implements POST /admin/submissions/{id}/approve.
// Approves the submission (reviewer-stamped) and creates the postings
// row from the frozen parsed fields captured at submission time.
func handleApproveSubmission(subRepo *submissions.Repository, postRepo *postings.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid submission id", http.StatusBadRequest)
			return
		}
		reviewerID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		// Read the submission first: we need the parsed fields to
		// build the posting, and this fast-fails on already-reviewed
		// submissions before we touch postings. Approve's status
		// guard remains the race-safe backstop.
		sub, err := subRepo.Find(req.Context(), id)
		if errors.Is(err, submissions.ErrNotFound) {
			http.Error(w, "submission not found", http.StatusNotFound)
			return
		}
		if err != nil {
			log.Printf("approve: finding submission %d: %v", id, err)
			http.Error(w, "could not load submission", http.StatusInternalServerError)
			return
		}
		if sub.Status != submissions.StatusPendingReview {
			http.Error(w, "submission already reviewed", http.StatusConflict)
			return
		}

		// Optional reviewer-supplied overrides. A human glancing at the
		// submission can confirm or override whatever Gemini guessed
		// before the posting goes live. Title, company and location are
		// accepted so an image-only submission can be fixed by the
		// reviewer rather than being unpublishable.
		var overrideBody struct {
			Field           string `json:"field"`
			OpportunityType string `json:"opportunity_type"`
			Title           string `json:"title"`
			Company         string `json:"company"`
			Location        string `json:"location"`
		}
		if req.Body != nil {
			_ = json.NewDecoder(req.Body).Decode(&overrideBody)
		}

		postingID, merged, err := createPostingFromSubmission(req.Context(), postRepo, sub, submissionOverrides{
			Field:           overrideBody.Field,
			OpportunityType: overrideBody.OpportunityType,
			Title:           overrideBody.Title,
			Company:         overrideBody.Company,
			Location:        overrideBody.Location,
		})
		if err != nil {
			log.Printf("approve: building posting from submission %d: %v", id, err)
			http.Error(w, err.Error(), http.StatusUnprocessableEntity)
			return
		}

		if err := subRepo.Approve(req.Context(), id, reviewerID); err != nil {
			switch {
			case errors.Is(err, submissions.ErrNotFound):
				http.Error(w, "submission not found", http.StatusNotFound)
			case errors.Is(err, submissions.ErrAlreadyReviewed):
				http.Error(w, "submission already reviewed", http.StatusConflict)
			default:
				log.Printf("approve: approving submission %d: %v", id, err)
				http.Error(w, "could not approve submission", http.StatusInternalServerError)
			}
			return
		}

		// Traceability link; non-fatal if it fails — the posting
		// exists and the submission is approved either way.
		if err := subRepo.SetParsedPostingID(req.Context(), id, postingID); err != nil {
			log.Printf("approve: linking posting %d to submission %d: %v", postingID, id, err)
		}

		if merged {
			writeJSON(w, http.StatusOK, map[string]any{
				"posting_id": postingID,
				"note":       "merged with existing posting",
			})
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"posting_id": postingID})
	}
}

// submissionOverrides carries the reviewer's corrections for an approval.
// Empty strings mean "keep whatever the pipeline extracted".
type submissionOverrides struct {
	Field           string
	OpportunityType string
	Title           string
	Company         string
	Location        string
}

// createPostingFromSubmission turns an approved submission into a
// postings row. If an identical posting already exists (same
// fingerprint — e.g. a scrape captured the same job first) its id is
// returned instead of inserting a duplicate; Upsert's DO NOTHING
// returns no id on conflict (pgx.ErrNoRows), which we handle by
// looking up the existing row and merging.
//
// The overrides are optional reviewer-supplied values that take precedence
// over whatever Gemini originally extracted. The taxonomy values are
// validated before use.
func createPostingFromSubmission(ctx context.Context, postRepo *postings.Repository, sub *submissions.Submission, overrides submissionOverrides) (int64, bool, error) {
	p, ok := submissionToPosting(sub, overrides)
	if !ok {
		return 0, false, fmt.Errorf("submission %d has no usable title to build a posting from", sub.ID)
	}

	sourceID, err := postRepo.CrowdSubmissionSourceID(ctx)
	if err != nil {
		return 0, false, fmt.Errorf("resolving crowd_submission source: %w", err)
	}
	p.SourceID = sourceID

	id, err := postRepo.Upsert(ctx, p)
	if errors.Is(err, pgx.ErrNoRows) {
		// Fingerprint collided with an existing posting — merge into
		// that one instead of erroring.
		existing, ferr := postRepo.FindByFingerprint(ctx, p.Fingerprint)
		if ferr != nil {
			return 0, false, fmt.Errorf("fingerprint conflict but existing posting not found: %w", ferr)
		}
		return existing.ID, true, nil
	}
	if err != nil {
		return 0, false, fmt.Errorf("inserting posting: %w", err)
	}
	if id == 0 {
		// Raced with a concurrent insert of the same fingerprint.
		if existing, ferr := postRepo.FindByFingerprint(ctx, p.Fingerprint); ferr == nil && existing != nil {
			return existing.ID, true, nil
		}
		return 0, false, fmt.Errorf("posting insert conflicted but no existing row was found")
	}
	return id, false, nil
}

// submissionToPosting builds a postings.Posting from a submission's
// frozen parsed fields (what Gemini extracted at submission time —
// exactly what the reviewer saw), degrading to raw_text heuristics
// for text-only submissions. ok=false when there's not even a title.
//
// The reviewer overrides take precedence over the extracted values. Title,
// company and location are taken verbatim when supplied; the taxonomy values
// are validated before use.
func submissionToPosting(sub *submissions.Submission, overrides submissionOverrides) (postings.Posting, bool) {
	var fields vision.ExtractedFields
	if len(sub.ParsedFields) > 0 {
		if err := json.Unmarshal(sub.ParsedFields, &fields); err != nil {
			// We serialized this ourselves at submit time; degrade to
			// the raw_text fallback rather than failing the approval.
			log.Printf("approve: unmarshaling parsed fields of submission %d: %v", sub.ID, err)
		}
	}

	raw := strings.TrimSpace(sub.RawText)

	title := strings.TrimSpace(fields.Title)
	if title == "" && raw != "" {
		title = firstLine(raw)
	}
	// The reviewer's title wins when they typed one.
	if overrideTitle := strings.TrimSpace(overrides.Title); overrideTitle != "" {
		title = overrideTitle
	}
	if title == "" {
		return postings.Posting{}, false
	}

	description := strings.TrimSpace(fields.Summary)
	if description == "" {
		description = raw
	}

	var deadline *time.Time
	if fields.Deadline != "" {
		if t, err := time.Parse("2006-01-02", fields.Deadline); err == nil {
			deadline = &t
		}
		// Unparseable deadline: leave nil rather than guessing.
	}

	// Resolve field: reviewer override takes precedence, then Gemini's
	// extracted value. Both are validated against the taxonomy.
	field := ""
	if overrides.Field != "" && taxonomy.IsValidField(overrides.Field) {
		field = overrides.Field
	} else if taxonomy.IsValidField(fields.Field) {
		field = fields.Field
	}

	opportunityType := ""
	if overrides.OpportunityType != "" && taxonomy.IsValidOpportunityType(overrides.OpportunityType) {
		opportunityType = overrides.OpportunityType
	} else if taxonomy.IsValidOpportunityType(fields.OpportunityType) {
		opportunityType = fields.OpportunityType
	}

	company := strings.TrimSpace(fields.Company)
	if overrideCompany := strings.TrimSpace(overrides.Company); overrideCompany != "" {
		company = overrideCompany
	}
	location := strings.TrimSpace(fields.Location)
	if overrideLocation := strings.TrimSpace(overrides.Location); overrideLocation != "" {
		location = overrideLocation
	}

	locType := postings.LocationUnknown // crowd posts don't declare it
	p := postings.Posting{
		Title:        title,
		CompanyName:  company,
		Location:     location,
		LocationType: &locType,
		SkillTags:    fields.SkillTags,
		Description:  &description,
		Deadline:     deadline,
		ReviewStatus: postings.StatusApproved, // a human just vetted it
	}
	if field != "" {
		p.Field = &field
	}
	if opportunityType != "" {
		p.OpportunityType = &opportunityType
	}
	p.Fingerprint = postings.Fingerprint(p.CompanyName, p.Title, p.Location)
	return p, true
}

// firstLine returns the first non-empty line of s.
func firstLine(s string) string {
	for _, line := range strings.Split(s, "\n") {
		if line = strings.TrimSpace(line); line != "" {
			return line
		}
	}
	return ""
}

// handleRejectSubmission implements POST /admin/submissions/{id}/reject.
func handleRejectSubmission(repo *submissions.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid submission id", http.StatusBadRequest)
			return
		}
		reviewerID, ok := auth.UserIDFromContext(req.Context())
		if !ok {
			http.Error(w, "authentication required", http.StatusUnauthorized)
			return
		}

		err = repo.Reject(req.Context(), id, reviewerID)
		switch {
		case errors.Is(err, submissions.ErrNotFound):
			http.Error(w, "submission not found", http.StatusNotFound)
		case errors.Is(err, submissions.ErrAlreadyReviewed):
			http.Error(w, "submission already reviewed", http.StatusConflict)
		case err != nil:
			log.Printf("reject: rejecting submission %d: %v", id, err)
			http.Error(w, "could not reject submission", http.StatusInternalServerError)
		default:
			writeJSON(w, http.StatusOK, map[string]string{"status": "rejected"})
		}
	}
}

// pathID parses the {id} URL parameter as an int64.
func pathID(req *http.Request) (int64, error) {
	return strconv.ParseInt(chi.URLParam(req, "id"), 10, 64)
}

// safeUploadPath resolves a stored image path and guarantees it stays inside
// uploadDir. Submission rows are written by us, but treating the stored path
// as untrusted means a corrupted/forged row can never read files outside the
// uploads directory (path traversal guard).
func safeUploadPath(imagePath string) (string, error) {
	if strings.TrimSpace(imagePath) == "" {
		return "", errors.New("empty image path")
	}

	absDir, err := filepath.Abs(uploadDir)
	if err != nil {
		return "", err
	}
	absPath, err := filepath.Abs(imagePath)
	if err != nil {
		return "", err
	}

	rel, err := filepath.Rel(absDir, absPath)
	if err != nil {
		return "", err
	}
	if rel == ".." ||
		strings.HasPrefix(rel, ".."+string(os.PathSeparator)) ||
		filepath.IsAbs(rel) {
		return "", errors.New("image path escapes the upload directory")
	}
	return absPath, nil
}

// handleSubmissionImage implements GET /admin/submissions/{id}/image.
// Reviewers/admins need to see the original screenshot next to the extracted
// fields, otherwise the queue is just a text list. Served with a sniffed
// content type because uploads are stored with a fixed .jpg name regardless
// of the actual image format.
func handleSubmissionImage(repo *submissions.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, req *http.Request) {
		id, err := pathID(req)
		if err != nil {
			http.Error(w, "invalid submission id", http.StatusBadRequest)
			return
		}

		sub, err := repo.Find(req.Context(), id)
		if errors.Is(err, submissions.ErrNotFound) {
			http.Error(w, "submission not found", http.StatusNotFound)
			return
		}
		if err != nil {
			log.Printf("submission image: finding %d: %v", id, err)
			http.Error(w, "could not load submission", http.StatusInternalServerError)
			return
		}
		if sub.ImagePath == nil {
			http.Error(w, "submission has no image", http.StatusNotFound)
			return
		}

		path, err := safeUploadPath(*sub.ImagePath)
		if err != nil {
			log.Printf("submission image: rejecting path %q: %v", *sub.ImagePath, err)
			http.Error(w, "image not available", http.StatusForbidden)
			return
		}

		f, err := os.Open(path)
		if errors.Is(err, os.ErrNotExist) {
			http.Error(w, "image not found", http.StatusNotFound)
			return
		}
		if err != nil {
			log.Printf("submission image: opening %q: %v", path, err)
			http.Error(w, "could not read image", http.StatusInternalServerError)
			return
		}
		defer f.Close()

		info, err := f.Stat()
		if err != nil || info.IsDir() {
			http.Error(w, "image not found", http.StatusNotFound)
			return
		}

		head := make([]byte, 512)
		n, _ := f.Read(head)
		contentType := http.DetectContentType(head[:n])
		if _, err := f.Seek(0, io.SeekStart); err != nil {
			log.Printf("submission image: rewinding %q: %v", path, err)
			http.Error(w, "could not read image", http.StatusInternalServerError)
			return
		}

		w.Header().Set("Content-Type", contentType)
		w.Header().Set("Cache-Control", "private, max-age=300")
		http.ServeContent(w, req, info.Name(), info.ModTime(), f)
	}
}
