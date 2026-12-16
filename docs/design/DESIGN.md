# Scoutship — UI Design & Product Design System

**Status:** Living document
**Last updated:** 2026-12-11
**Audience:** design, Flutter, backend, anyone shipping UI
**Screenshot set:** `docs/design/screenshots/` (all captured from the running app, logged in as `saim@example.com`, 912 × 672 CSS px desktop layout)

---

## How to use this document

1. **Before designing anything**, check the component inventory (§4) and tokens (§3) so new work reuses what exists.
2. **When you change a screen**, update its entry in §5 and replace its screenshot. Keep the filename stable.
3. **When you add a pattern** (new feedback style, new card, new empty state), add it to §4 and to the backlog in §8 if it is not done yet.
4. Screenshots are evidence of the **current implementation**, not aspirational mocks. If a screenshot and the code disagree, the code wins — fix the screenshot.

To refresh a screenshot: run the API (`go run ./cmd/api`), run the app (`flutter run -d web-server --web-port 5173`), open it in a browser, log in with an admin email, and capture at the same viewport. Keep the 1–2 digit numeric prefix so the folder stays ordered.

---

## 1. Product summary

Scoutship helps students and early-career users in Nigeria find verified opportunities (internships, graduate programmes, scholarships, full-time roles). Opportunities can be:

- **Seeded/curated** by the team, and
- **Crowd-submitted** by users as a text description and/or screenshot, then **reviewed by a human** before publication.

### Roles

| Role | Can browse | Can submit | Can review queue | Can manage users |
| --- | --- | --- | --- | --- |
| `user` | ✅ | ✅ | — | — |
| `reviewer` | ✅ | ✅ | ✅ | — |
| `admin` | ✅ | ✅ | ✅ | ✅ |

Auth is **email-only**. There is no password, no magic link, no token copying. A successful login upserts the user and returns a 24-hour JWT. Role changes only take effect on the user's next login because the role is baked into the token.

---

## 2. Design principles

These are the principles the current UI is *trying* to follow, plus the direction to hold new work to.

1. **Calm over clever.** White surfaces, one teal accent, thin borders, no shadows. The content (an opportunity) should be the loudest thing on screen.
2. **Every action gets an acknowledgement.** A submit, approve, reject, save, or delete must produce a visible result within one frame of the response. Silence reads as failure — this was the root cause of users re-submitting the same screenshot and hitting the duplicate error.
3. **Evidence next to judgement.** A reviewer must see the original screenshot *and* the extracted fields in the same card. Text-only review is guesswork.
4. **Never dead-end the user.** Empty states explain what will appear and what to do next; errors say what happened and what to try.
5. **One visual language across roles.** Reviewers see the same cards, pills, and spacing as end users; only the available actions change.
6. **Desktop is first-class.** The sidebar persists ≥ 600 px; mobile falls back to a bottom bar. No feature may exist only on one layout.

---

## 3. Foundations (design tokens)

All values live in `scoutship/lib/core/theme/app_theme.dart`.

### 3.1 Colour

| Token | Hex | Use |
| --- | --- | --- |
| `primary` | `#0F766E` | Buttons, active nav, links, focus ring |
| `primaryLight` | `#D1FAE5` | Selected pills, success icon backgrounds |
| `surface` | `#FFFFFF` | Cards, inputs, sidebar |
| `background` | `#FAFAFA` | Page background |
| `textPrimary` | `#111827` | Headings, body copy |
| `textSecondary` | `#6B7280` | Supporting copy, metadata |
| `textMuted` | `#9CA3AF` | Placeholders, disabled, footer |
| `border` | `#E5E7EB` | Card borders, input borders, dividers |
| `success` | `#10B981` | Success icons and text |
| `error` | `#EF4444` | Destructive actions, error text |

**Semantic tints used in code (not yet tokens):**

| Purpose | Background | Border / text |
| --- | --- | --- |
| Success banner | `#ECFDF5` | `#BBF7D0` / `success` |
| Error banner | `#FEF2F2` | `#FECACA` / `error` |
| Info banner | `#F0FDFA` | `#CCFBF1` / `primary` |
| Submitter note | `#EFF6FF` | text `#1D4ED8` |
| Neutral chip | `#F3F4F6` | text `textSecondary` |

> **Gap:** promote these tints to `AppTheme` tokens so banners cannot drift (`successSurface`, `successBorder`, `errorSurface`, `errorBorder`, `infoSurface`, `infoBorder`, `noteSurface`, `noteText`).

### 3.2 Typography

| Style | Size | Weight | Colour | Used for |
| --- | --- | --- | --- | --- |
| `displayLarge` | 32 | 700 | `textPrimary` | Page titles (Browse uses it) |
| `titleLarge` | 20 | 600 | `textPrimary` | Section titles |
| `titleMedium` | 16 | 600 | `textPrimary` | Card titles |
| `bodyLarge` | 16 | 400 | `textPrimary` | Primary body |
| `bodyMedium` | 14 | 400 | `textSecondary` | Secondary body |
| `labelLarge` | 14 | 500 | `textPrimary` | Buttons, labels |
| Screen headings (ad-hoc) | 22–24 | 700 | `textPrimary` | Submit / Review / Feedback headers |
| Pills | 12 | 600 | varies | Filter chips, badges |

Observations:

- The type scale is **under-used**: several screens hardcode 24/22/18/13 px instead of referencing `textTheme`.
- Numerals are not tabular, so counts and reference ids shift width.
- No explicit line-height except `bodyLarge`/`bodyMedium` (1.5).

> **Gap:** add `headlineSmall` (24/700), `labelSmall` (12/600), and a caption style (13/400), then replace ad-hoc `TextStyle` blocks screen by screen.

### 3.3 Spacing

No spacing scale exists yet; the app uses a consistent informal 4-based rhythm:

`4 · 8 · 12 · 16 · 20 · 24 · 32 · 48`

Recommended scale: `space-1` 4, `space-2` 8, `space-3` 12, `space-4` 16, `space-5` 24, `space-6` 32, `space-8` 48.

### 3.4 Radii

| Radius | Use |
| --- | --- |
| 8 | Small icons/thumbnails, code badges |
| 12 | Inputs, buttons, image previews, banners |
| 14 | Toasts |
| 16 | Cards, dialogs |
| 20 | Pills |
| 999 | Avatars/initials circles |

### 3.5 Elevation & borders

- Cards: elevation `0`, 1 px `border`, radius 16.
- Buttons: elevation `0`.
- Toast: elevation `8` (the only intentionally raised element).
- Sidebar: 1 px right border, no shadow.

### 3.6 Iconography

Material Symbols/Icons, 24 px default, 18–22 px inside buttons and banners. Every interactive icon needs a tooltip (Refresh, Delete user, Close).

### 3.7 Imagery

- Reviewer evidence: original upload, `BoxFit.cover`, radius 12, tap to open an `InteractiveViewer` dialog.
- No persistent hero imagery or illustration system yet; empty states are icon + copy.

---

## 4. Component inventory

| Component | File | Notes |
| --- | --- | --- |
| `ScoutScaffold` | `core/widgets/scout_scaffold.dart` | Sidebar ≥ 600 px, bottom nav below. Desktop body wrapped in `Scaffold` so toasts work. |
| `AppCard` | `core/widgets/widgets.dart` | `Card` + optional tap target. Padding 20 default. |
| `PillBadge` | `core/widgets/widgets.dart` | Filter chip: neutral `#F3F4F6` or selected `primaryLight` + primary border. |
| `showScoutToast` | `core/widgets/scout_toast.dart` | Floating SnackBar, success/error/info, icon + message, 4 s, radius 14. |
| Buttons | theme | Elevated = filled primary; Outlined = border + teal text. Both height ~52, radius 12. |
| Inputs | theme | Filled white, 1 px border, radius 12, primary focus ring 2 px. |
| Banners | per-screen | Inline success/error/info tints (see §3.1 tints). |
| Empty states | per-screen | Large muted icon (48–64), bold title, one-line explanation. |
| Confirm dialog | per-screen | Radius 16, text actions, destructive action filled red. |
| Image preview | `admin/view/review_screen.dart` | Cover thumbnail + "Tap to view" overlay + full-screen viewer dialog. |
| Initials avatar | `admin/view/users_screen.dart` | Circle, `primaryLight`, primary initial. |

### 4.1 Feedback patterns (canonical)

| Event | Pattern | Copy example |
| --- | --- | --- |
| Submission accepted | Form replaced by success card **and** floating toast | "Submitted for review — reference #4." / "Submission received" |
| Submission rejected as duplicate | Inline error banner under the form | "This screenshot was already submitted as reference #3. A reviewer is already looking at it." |
| Approve | Toast + queue refresh | "Submission #3 approved and published." |
| Reject | Confirm dialog → toast + refresh | "Submission #3 rejected." |
| Save role / repost | Row-level "Saved" affordance | "Saved" |
| Delete user | Confirm dialog | "Delete user?" |
| Login failure | Inline error | see `login_screen.dart` |

**Rules**

- A toast never replaces the persistent state change; it confirms it.
- Destructive actions require a confirm dialog with the object named.
- Duplicate/blocking errors stay inline where the fix is, not in a toast.

---

## 5. Screen catalogue

### 5.1 Login

![Login](screenshots/01-login.png)

**Purpose:** Enter an email and get a session.

**Anatomy:** centred card (max ~420 px), logo mark, product name, one-line value proposition, email field, full-width submit button, small print.

**States**

- Idle: empty email, disabled-looking submit until text exists.
- Invalid email: inline message under the field.
- Loading: button spinner, field disabled.
- API error: inline error banner above the button.

**Current issues**

- Single-field form gives no hint that any email works (no password needed) — worth a one-line "No password needed — we'll remember this email."
- No "continue as …" affordance for returning users.

---

### 5.2 Browse (home)

![Browse](screenshots/02-browse.png)

**Purpose:** Search and filter verified opportunities.

**Anatomy:** page title, search field with teal submit arrow, type pills (INTERNSHIP, GRADUATE TRAINEE, FULL TIME, SCHOLARSHIP), field pills, result list, empty state.

**States**

- Idle/empty: search + filters + "No opportunities yet."
- Loading: skeletons are **not implemented**; list simply appears.
- Results: cards with title, company, location, deadline, type pills.
- No matches: empty state should say "No matches for these filters" with a clear-filters action (currently the same generic empty state).

**Current issues**

- Two pill groups look identical; there is no group label ("Type", "Field"), so the hierarchy is unclear.
- No active-filter summary or "Clear all".
- Empty state does not offer an action (e.g., "Submit an opportunity").
- Search only submits on the arrow/Enter; no debounce.

---

### 5.3 Alerts

![Alerts](screenshots/03-alerts.png)

**Purpose:** Create standing searches ("email me when a matching opportunity appears").

**Anatomy:** title + add button, compact create form (Role, Location, New alert), list of saved alerts, empty state.

**Current issues**

- The create form is always expanded, even when alerts exist; should collapse behind "New alert".
- "Role" is a free-text field but the product filters by taxonomy — this should be a picker/autocomplete.
- No feedback after creating an alert (same class of bug as submission): no toast, no optimistic insert.
- Delete/pause actions for alerts are not visible in the screenshot.

---

### 5.4 Submit

![Submit](screenshots/04-submit.png)

**Purpose:** Crowd-submit an opportunity as text and/or a screenshot.

**Anatomy:** heading + reassurance line, "What did you see?" text area, "Add a screenshot" drop zone (drag or choose), selected-file confirmation, optional note, full-width "Submit for review".

**States**

- Idle: empty text + upload zone.
- File selected: green check + filename; zone remains tappable to replace.
- Loading: button becomes a spinner and is disabled (prevents double-submit).
- Duplicate: inline error naming the existing reference.
- Success: **see 5.5**.

**Current issues**

- The form does not warn that text-only submissions are fine and may be faster than a blurry screenshot.
- No file size/type validation message; failures surface as generic exceptions.
- Screenshot zone is visually heavy (large grey block) relative to its optional status.

---

### 5.5 Submit — success state

![Submit success](screenshots/05-submit-success.png)

**Purpose:** Confirm the submission and stop repeat taps.

**Anatomy:** centred card with success circle, "Submission received", reference id + status line, info banner explaining the review step, two actions ("Submit another", "Browse opportunities").

**Why it exists:** previously the form reset silently after success, so users tapped again and hit the duplicate (409) error. The success card plus a floating toast ("Submitted for review — reference #N") makes the outcome unmissable.

**Rules**

- Never show the form again until the user chooses "Submit another" (or navigates away and back).
- The reference id must be copyable/visible; it is the user's handle for support.

---

### 5.6 Review queue

![Review queue](screenshots/06-review.png)

**Purpose:** Reviewers vet crowd submissions and publish or reject them.

**Anatomy:** header with count ("3 pending · oldest first") and refresh button, submission cards (oldest first). Each card: screenshot preview with "Tap to view", extracted/raw title, company, location, submitter note, source text, Reject (outline red) and Approve (filled) actions.

**States**

- Loading: spinner in the header, cards stay visible (`06b-review-loading.png`).
- Empty: "Queue is clear." + explanation.
- Load error: inline red banner with the message (should be humanised).
- Action success: toast + refreshed queue.
- Action failure: inline banner, queue unchanged.

![Review queue loading](screenshots/06b-review-loading.png)

**Current issues**

- When vision extraction fails, the card title becomes the placeholder `[image submission — vision extraction unavailable; see stored screenshot]`, repeated as both title and body. Reviewers need a graceful "No text extracted — review the image" treatment.
- Thumbnails crop with `cover`; wide diagrams lose content. Prefer `contain` on a neutral canvas, or a taller preview with an explicit "open" affordance.
- Approve is one tap with no confirmation and no chance to correct the parsed field/type (the API supports overrides; the UI does not expose them). For publishing to everyone, that is a high-stakes single click.
- Cards are one column below 720 px content width; at typical laptop width (912 px viewport ⇒ ~650 px content) reviewers get a single column. Two columns should be possible from ~560 px of content.
- No bulk actions, no search, no "submitted by" identity, no timestamp.

---

### 5.7 Feedback

![Feedback](screenshots/07-feedback.png)

**Purpose:** Collect free-form product feedback.

**Anatomy:** speech-bubble mark, "Got feedback?", one-line prompt, multiline field, full-width "Send feedback".

**States**

- Idle: empty field, submit enabled.
- Sent: there is **no confirmed success state**; needs a toast + cleared field, or an inline "Thanks — we read every note."
- Error: needs an inline banner.

**Current issues**

- No character limit or count.
- No indication of what happens next.
- Submit is enabled with an empty field (server may accept empty notes).

---

### 5.8 Users & roles (admin)

![Users](screenshots/08-users.png)

**Purpose:** Promote reviewers, grant repost permission, delete accounts.

**Anatomy:** header + explanation ("Role changes take effect the next time the user logs in."), list of user rows. Each row: initials avatar, email, id, role segmented control (`user` / `reviewer` / `admin`), "Can repost" switch, delete icon, "Saved" state.

**States**

- Loading: spinner.
- Saving: row-level spinner/disabled controls.
- Saved: transient "Saved" text.
- Guarded: the last admin cannot be demoted or deleted; the API rejects it — the UI should explain this before the action.

**Current issues**

- Role control reads as **three independent checkboxes** in semantics (switch + checkbox roles) but behaves as a single choice. It should be a `SegmentedButton`/radio group for accessibility and clarity.
- Case-sensitive emails create near-duplicate accounts (`SAM@gmail.com`, `SAM@GMAIL.COM`, `sam@gmail.com` all exist). The directory needs a duplicate warning or normalisation at signup.
- "Saved" is easy to miss; use a toast or a row checkmark that persists briefly.
- No search/pagination despite 12+ users.
- Delete has a confirm dialog but no type-to-confirm for admins.

---

## 6. Cross-cutting behaviour

### 6.1 Responsive rules

| Width | Navigation | Content |
| --- | --- | --- |
| `< 600` | Bottom navigation bar, fixed | Single column, 16–24 px padding |
| `≥ 600` | Persistent 260 px sidebar | Content max-width per screen (480–1200) |
| Content `≥ 720` | — | Two-column layouts where designed (Submit split, Review grid) |

Known consequence: at 600–900 px the sidebar eats 260 px and many screens fall into their single-column layout. The review grid should use a content-width breakpoint (≈ 560 px) rather than 720 px.

### 6.2 Feedback state matrix

| Surface | Idle | Loading | Empty | Error | Success |
| --- | --- | --- | --- | --- | --- |
| Login | form | button spinner | — | inline banner | navigate to home |
| Browse | search + pills | (none) | centred icon + copy | inline banner | results |
| Alerts | form + list | button spinner | bell icon + copy | inline banner | **missing** |
| Submit | form | button spinner | — | inline banner / duplicate | success card + toast |
| Review | cards | header spinner | check icon + copy | inline banner | toast + refresh |
| Feedback | form | button spinner | — | inline banner | **missing** |
| Users | rows | list spinner | (none) | inline banner | "Saved" |

### 6.3 Empty, loading, error

- **Empty:** 48–64 px muted icon, 18 px semibold title, 14 px secondary sentence, optional primary action.
- **Loading:** inline spinners keep the surrounding layout stable; avoid full-page spinners once content exists.
- **Error:** red tinted banner, plain-language message, retry where safe. Never surface a raw Dart/HTTP exception (the review queue briefly showed `TypeError: null: is not a subtype of type 'int'`).

### 6.4 Desktop & overlays

- The desktop shell wraps content in a `Scaffold` so `SnackBar`/toast can float above the sidebar layout.
- Dialogs use radius 16 and a white surface; destructive confirmations put the red action on the right.
- Toasts float 16 px from the edges, radius 14, elevation 8, icon + sentence.

---

## 7. Accessibility checklist

- [ ] All icon-only controls have tooltips/labels (`Refresh queue`, `Delete user`, `Close`).
- [ ] Role selector exposes a single-choice control, not three checkboxes (§5.8).
- [x] Text contrast: `textSecondary` on white ≈ 4.8:1, `textPrimary` ≈ 16:1, white on `primary` ≈ 5.6:1.
- [ ] Focus order follows visual order; visible focus ring on inputs and buttons.
- [ ] Every error is announced (banner text is in the semantics tree) and tied to its field where possible.
- [ ] Images that carry meaning (submission screenshots) have a label such as "Submitted screenshot — tap to enlarge".
- [ ] Minimum target size 44 × 44 for rows and icon buttons.
- [ ] Motion: no essential information only in animation.

---

## 8. Design debt & improvement backlog

Ordered by impact on the two reported failures (invisible submissions, silent actions), then polish.

### P0 — trust & feedback

1. **Submission lifecycle** ✅ done: success card + toast + reference id; duplicate errors stay inline and name the original reference.
2. **Reviewer sees new work** ✅ done: queue reloads when the Review tab is selected, manual refresh button, `RefreshIndicator` on mobile; screenshots served from `GET /admin/submissions/{id}/image` and rendered inline.
3. **Feedback submit acknowledgement** — reuse the submit success pattern (toast + cleared field + "Thanks" state).
4. **Alerts create acknowledgement** — toast + inserted row without a full reload.

### P1 — review quality

5. **Graceful "no text extracted" card** — show the screenshot prominently, a neutral "No details extracted" label, and a prompt to type a title while approving. Never repeat the placeholder as both title and body.
6. **Approve confirmation sheet** — show what will be published (title, company, location, deadline) and allow correcting field/type before publishing. Approve currently publishes to everyone in one tap.
7. **Better evidence preview** — `contain` on a neutral canvas, natural aspect ratio, explicit expand affordance; keep the full-screen viewer.
8. **Card metadata** — submitted-by email, relative timestamp, duplicate hint.
9. **Two-column queue from ~560 px content width** and bulk approve/reject.

### P2 — polish & scale

10. **Tokenise banner tints, spacing scale, type scale**; remove hardcoded colours/`TextStyle`s.
11. **Browse filter clarity** — group labels, active-filter chips, "Clear all", filtered-empty state with a reset action.
12. **Alerts form collapsed by default**; taxonomy picker instead of free text.
13. **Users directory** — search, pagination, duplicate-email warning, radio-group role control, persistent save confirmation.
14. **Skeletons** for Browse and Review first loads.
15. **Real user identity in the sidebar** (replace hardcoded `you@example.com`) and add sign-out. See `docs/HANDOVER.md`.
16. **Illustration/empty-state kit** — one consistent icon + copy component instead of per-screen variants.

---

## 9. Tooling plan ("add tools")

The goal is to stop re-deciding visual details in code review, and to make design changes observable.

### 9.1 Design source of truth

- **Figma** (or **Penpot** if we want open source) with one file per product area:
  - `Foundations` — colour, type, spacing, radii, icons
  - `Components` — every item in §4 as a variant set (default/hover/focus/disabled/loading/error)
  - `Screens` — desktop and mobile frames matching §5
- Use **Tokens Studio** (Figma) to export `tokens.json`, then generate `app_theme.dart` values from it (Style Dictionary or a small Dart generator). Until then, this document is the token source of truth.

### 9.2 Live component catalogue in Flutter

- Add **Widgetbook** (`widgetbook` package) as a separate entrypoint (`lib/widgetbook.dart`) with use cases for `AppCard`, `PillBadge`, buttons, banners, toast, empty state, and the review card. This gives designers and reviewers a runnable catalogue on web without seeding the database.
- Add **golden tests** for the catalogue (`flutter test --update-goldens`) so visual regressions fail CI.

### 9.3 Screenshot & review workflow

- Keep `docs/design/screenshots/` as the canonical set; replace files rather than adding versions.
- Optional automation: a small Playwright script that logs in with a seeded admin, visits each tab, and writes the same filenames. This removes the manual capture step.
- Every UI PR description links the affected screenshot(s) before/after.

### 9.4 Quality gates

- `flutter analyze` clean (already enforced).
- `flutter test` including golden tests for shared components.
- A **design review checklist**: tokens only (no raw hex), all states present (idle/loading/empty/error/success), responsive at 375 / 768 / 1280, semantics labels on icon-only controls, destructive actions confirmed.
- Accessibility pass with **Flutter semantics** (`SemanticsDebugger`) and a contrast check on any new colour pair.

### 9.5 Documentation

- This file for the visual system and screen inventory.
- `docs/HANDOVER.md` for engineering state and known gaps.
- Short ADRs in `docs/adr/` for decisions that affect UI contracts (e.g. "toasts vs inline banners", "success replaces the form").

---

## 10. Decisions log

| Date | Decision | Reason |
| --- | --- | --- |
| 2026-12-11 | Submit success replaces the form with a success card + toast | Users re-submitted because nothing confirmed the upload; duplicates then errored |
| 2026-12-11 | Reviewers get the original screenshot inline via an authenticated image endpoint | Text-only review could not verify what was submitted |
| 2026-12-11 | Queue refreshes on tab selection, manual refresh, and pull-to-refresh | New submissions were invisible until app restart |
| 2026-12-11 | Admin queue JSON uses explicit snake_case DTO | Repository struct leaked Go field names (`ID`, `RawText`) and broke the Flutter parser |
| 2026-12-11 | Toast is a floating SnackBar hosted by a desktop `Scaffold` | Desktop layout had no Scaffold ancestor, so SnackBars silently failed |

---

## 11. Changelog

- **2026-12-11** — Initial design document. Captured Login, Browse, Alerts, Submit, Submit success, Review (loaded + loading), Feedback, Users. Documented tokens, components, feedback patterns, responsive rules, accessibility checklist, design debt, and tooling plan. Recorded the submit-feedback, reviewer-visibility, image-endpoint, and queue-JSON fixes.
