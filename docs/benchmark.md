# Benchmark: 18 sites behind different bot walls

All runs on 2026-11-11 from one residential IP in Finland, on an Apple Silicon Mac with 16 GB RAM,
no proxy. One page view per site per run, sequential. Site list: `bench/sites.txt`, runner: `bench/run.sh`.
Wall names are what the site is known to use, not something the ladder detected.

These numbers age fast. Bot walls change weekly and depend on your IP's reputation, so treat them as a
snapshot of what the ladder *can* do, and rerun `bench/run.sh` on your own machine before trusting them.

## Three runs, three versions of fetch.sh

| Run | fetch.sh version | What changed |
|---|---|---|
| 1 (12:51) | 3 rungs, content gate = "file over 400 bytes and none of 5 wall phrases" | baseline |
| 2 (14:25) | same 3 rungs, content gate = `check.py` (shape rule) | stricter gate |
| 3 (18:04) | 4 rungs, rung 4 = scrapling `--real-chrome` **headed** (visible window), `check.py` | new rung |

Run 1 looked better than it was. Glassdoor (119 words), Indeed (42), Bloomberg (109), Reddit (53),
Zalando (60) and Instagram (13) were all saved as "OK" but were wall or cookie pages that slipped past
the 400-byte rule. Run 2's `check.py` rejected all of them and escalated, which exposed the real
results. That is the main lesson of the benchmark: **the content gate matters more than any single rung**.
HTTP 200 and a non-empty file mean nothing.

## Run 3 in detail (the current ladder, with the headed rung)

| Site | Wall | Result | Winning rung | Words | Seconds |
|---|---|---|---|---|---|
| nike.com | Akamai | OK | 1 firecrawl | 1,672 | 7 |
| medium.com | Cloudflare | OK | 1 firecrawl | 606 | 2 |
| canadagoose.com | Kasada | OK | 1 firecrawl | 456 | 4 |
| tori.fi | unknown | OK | 1 firecrawl | 2,363 | 20 |
| hs.fi (section front) | paywall | OK (headlines and teasers; articles stay paywalled) | 1 firecrawl | 3,897 | 11 |
| glassdoor.com | Cloudflare | OK | 2 scrapling stealth | 2,425 | 21 |
| crunchbase.com | Cloudflare | OK | 2 scrapling stealth | 2,105 | 11 |
| zillow.com | PerimeterX | OK | 2 scrapling stealth | 1,811 | 12 |
| bloomberg.com | PerimeterX | OK | 2 scrapling stealth | 1,505 | 12 |
| indeed.com | Cloudflare | OK | 2 scrapling stealth | 2,703 | 28 |
| x.com profile | login wall | partial: profile header and bio, no timeline | 3 scrapling get | 378 | 203 |
| g2.com | DataDome + Cloudflare | OK | 4 real Chrome, **headed** | 6,116 | 22 |
| reuters.com | DataDome | OK | 4 real Chrome, **headed** | 1,519 | 22 |
| instagram.com profile | login wall | **false OK**: language list and cookie banner passed `check.py` | 2 scrapling stealth | 282 | 12 |
| stackoverflow.com | Cloudflare | FAIL (passed in runs 1 and 2 via rung 2, ~20k words) | none | | 15 |
| leboncoin.fr | DataDome | FAIL | none | | 22 |
| zalando.fi | Akamai | FAIL (~330 visible chars on every rung) | none | | 21 |
| reddit.com | Reddit | FAIL (221 visible chars on every rung) | none | | 21 |

**Score: 12 of 18 real pages, 1 partial, 1 false positive, 4 failures.**

## What the runs show

- **Rung 1 (self-hosted Firecrawl) handles more than expected**: Akamai, Kasada and Cloudflare on
  Nike, Canada Goose and Medium. Cheap, fast, try it first.
- **Rung 2 (scrapling headless stealth with `solve_cloudflare`) is the workhorse** for Cloudflare and
  PerimeterX.
- **DataDome only fell to a headed browser.** Later the same day the default was switched to
  headless real Chrome, because windows popping up during background agent runs were not acceptable.
  Headless real Chrome passes Imperva (measured on government PDF downloads with `tools/dl.py`) but
  **not** DataDome. With the default settings, expect g2 and reuters to fail; opt in with
  `SCRAPE_ALLOW_WINDOW=1` for a one-off.
- **Results move between runs.** Stack Overflow passed twice and then failed on every rung three hours
  later, probably IP reputation after repeated hits. Rerun once before debugging.
- **Reddit**: use `old.reddit.com`, append `.json` to a thread URL, or the subreddit RSS feed instead of
  the new web UI (not benchmarked).
- **`check.py` has a blind spot for login and cookie walls** that are long enough. Instagram's
  language-picker page passed. A login-wall rule (final URL differs from the requested one, or
  "Log in" / "Sign up" dominating the text) is on the roadmap.

## Running it yourself

```bash
bench/run.sh                         # writes bench/out-<timestamp>/results.txt and one .md per site
SCRAPE_ALLOW_WINDOW=1 bench/run.sh   # lets rung 4 open a visible Chrome window
FETCH=/path/to/fetch.sh bench/run.sh # benchmark a different copy of fetch.sh
```

A full run takes 5 to 10 minutes. Keep it to one run at a time; these are real sites.
