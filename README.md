# Scoutship

Scoutship surfaces internship, job, and graduate-program opportunities that
would otherwise arrive late, get missed, or go to the wrong audience —
the problem of seeing a UK-only internship shared with a Nigeria-based
candidate who needed something local, or hearing about a deadline after
it's already passed.

Opportunity information circulates informally — Instagram posts and
comments, LinkedIn shares, WhatsApp/Telegram forwards — faster than it
circulates formally, and existing job boards don't capture that informal
layer. Scoutship combines automated aggregation with a human layer to
close that gap, rather than betting everything on scraping alone.

## How it works

Three sourcing layers run in parallel, because no single method captures
everything:

1. **Aggregator scraping** — pulls structured listings from Nigerian job
   aggregators (starting with Jobberman via a paid Apify actor), which
   already index most formal-sector employers, oil & gas majors and
   airlines included.
2. **Monitored channels** — a curated, fixed list of public Telegram
   channels and high-signal social accounts that post opportunities
   regularly, polled on a schedule rather than scraped open-endedly.
3. **Crowd submission** — users forward or screenshot an opportunity they
   personally saw (an Instagram post, say) and submit it directly; Gemini
   vision extracts the structured details, and a human reviewer vets it
   before it reaches anyone else. This is the layer that replaces what an
   Instagram comment currently does, without depending on scraping a
   platform that actively blocks it.

Matched opportunities reach users through saved searches and recurring
email alerts.

## Status

Early build. The database schema, authentication/role system, and
scraping scaffold are in place; the submission, review, and alert-sending
endpoints are still being implemented. See `docs/HANDLER_SPECS.md` for
the current implementation contract.

## BackEndStack

Go (chi, pgx), Postgres, Gemini (vision/OCR), Apify (aggregator scraping).

## FrontEndStack

TBD