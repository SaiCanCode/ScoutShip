# Report Register & Versioning Convention

Every project report in this repository carries a report ID, a version, an
iteration, and a full timestamp. This file is the single register of what was
issued when, and the rulebook for the next one.

---

## 1. Fields

| Field | Format | Example |
|---|---|---|
| **Report ID** | `<PREFIX>-<NNNN>` | `PSR-0001` |
| **Version** | `MAJOR.MINOR` | `1.1` |
| **Iteration** | integer | `1` |
| **Issued** | `D Month YYYY, h:mm a.m./p.m. (±HH:MM)` | `16 December 2026, 9:12 a.m. (+01:00)` |
| **Supersedes** | version + timestamp, or `—` | `v1.0 — 16 December 2026, 8:58 a.m. (+01:00)` |
| **Code state** | branch, short SHA, tree status | `main @ 00f99a9, working tree uncommitted` |
| **Scope** | what the report covers | `entire repository` |

Prefixes: `PSR` = Project Status Report. New report types get their own prefix
rather than reusing `PSR`.

---

## 2. Bump rules

**`MAJOR`** — increments when a phase is signed off and the report is
re-baselined. Phase 0 sign-off → `2.0`. Phase 1 → `3.0`. A major bump resets
`MINOR` to `0`.

**`MINOR`** — increments on every re-issue, including corrections, added
evidence, or work completed since the last issue.

**`Iteration`** — increments only when a development cycle closes and a new one
begins. A report issued in the middle of a cycle keeps the current number and
moves `MINOR` instead. This is why v1.0 and v1.1 are both iteration 1.

**Never** renumber a report after it has been shared. Supersede it.

---

## 3. Filename and location

Reports live in `docs/` and keep a **stable filename** so links do not rot:

```
docs/PROJECT_STATUS_REPORT.md
```

History is preserved by git and by the revision table inside the document.
Append-only registers like this file record one row per issuance.

---

## 4. Register

| Report | Version | Iteration | Issued | Status |
|---|---|---|---|---|
| `PSR-0001` — Project Status Report | 1.0 | 1 | 16 Dec 2026, 8:58 a.m. (+01:00) | superseded |
| `PSR-0001` — Project Status Report | 1.1 | 1 | 16 Dec 2026, 9:12 a.m. (+01:00) | superseded |
| `PSR-0001` — Project Status Report | 1.2 | 1 | 16 Dec 2026, 9:24 a.m. (+01:00) | superseded |
| `PSR-0001` — Project Status Report | 1.3 | 1 | 16 Dec 2026, 9:41 a.m. (+01:00) | **current** — Phase 0 closed, re-verified |

---

## 5. Issuing the next report

1. Capture the timestamp and code state from the working machine:

   ```powershell
   $t = Get-Date
   $ampm = if ($t.Hour -lt 12) { "a.m." } else { "p.m." }
   $t.ToString("d MMMM yyyy, h:mm") + " $ampm (" + $t.ToString("zzz") + ")"
   git rev-parse --abbrev-ref HEAD
   git rev-parse --short HEAD
   git status --porcelain | Measure-Object | Select-Object -ExpandProperty Count
   ```

2. Decide the bump: new work → `MINOR + 1`; phase signed off → `MAJOR + 1`,
   `MINOR = 0`; cycle closed → `Iteration + 1`.

3. Paste this header at the top of the report and fill it in:

   | Field | Value |
   |---|---|
   | **Report ID** | `PSR-0002` |
   | **Version** | **1.0** |
   | **Iteration** | 2 |
   | **Issued** | D Month YYYY, h:mm a.m./p.m. (±HH:MM) |
   | **Supersedes** | — or version + timestamp |
   | **Code state** | `main @ abc1234`, clean or uncommitted |
   | **Scope** | … |

4. Add a row to the report's own **Revision history** table and to the register
   in §4 above.

5. Update the register's **Status** column: the previous issuance becomes
   `superseded`, the new one becomes **current**.

---

## 6. Why this exists

A report without a version cannot be quoted in a review ("the report says X" —
which report?), cannot be diffed against a later state, and cannot be tied to a
commit. The timestamp plus short SHA makes every claim reproducible: check out
that SHA and the line numbers in the report still point at the code it
describes.
