# Not built yet, and what was deliberately left out

## Ideas with a design but no code

- **Disk cache.** Key on a hash of the normalised URL, reuse if younger than a TTL (about 7 days for docs,
  1 day for prices and news). `fetch.sh` already writes a provenance header, so the cache is mostly a lookup.
- **Login-wall rule in `check.py`.** Final URL differs from the requested one, or "Log in" / "Sign up" /
  cookie-consent text dominates the page. Instagram's language picker passed the current gate.
- **Block latch.** Remember per host which rung last worked and start there, so a known DataDome site does
  not burn two minutes on rungs 1 to 3 every time.
- **Cookie reuse into the HTTP rung.** Solve the challenge once in a browser, then fetch the rest of the
  site with `scrapling get` carrying those cookies. Much faster for many pages on one host.
- **API sniffing.** Many JS sites load their data from a JSON endpoint; Scrapling's browser session can
  record network requests (`browser_network_requests`), and calling the endpoint directly is cleaner than
  scraping the rendered page.
- **Deep-research mode.** Query fan-out over several phrasings and languages, waves of fetches through
  subagents, on-disk cache with provenance, de-duplication, a STATE file, and a cited report at the end.
- **Extra keyless rungs.** `r.jina.ai/<url>` (public pages only, never private URLs; about 20 requests a
  minute) and trafilatura for plain HTML with author and date metadata.
- **Keyless endpoint cheat-sheet** in the skill: Wayback CDX, crt.sh, RDAP, Crossref, arXiv, Semantic
  Scholar, OpenAlex (keyless ~100 searches a day), HN Algolia, Bluesky and Mastodon public APIs, Telegram
  `t.me/s/<channel>`, Google News RSS, iTunes reviews RSS, Greenhouse/Lever/Ashby job APIs, Eurostat,
  national business registers. Most "coverage gaps" close with zero new software.
- **A hosted search key as fallback** for when Docker is down: Tavily or Exa free tiers.

## Audited and not installed

Each was statically audited (code read, nothing executed) before deciding:

| Tool | Verdict | Why |
|---|---|---|
| openserp | **installed** with conditions | see `scripts/openserp.sh` for the hardening |
| zendriver | install with conditions, not needed yet | Scrapling covers the same CDP-stealth ground |
| JobSpy | install with conditions, not needed yet | MCP server only with per-call approval |
| instaloader | not installed | Instagram without login is mostly walled; with login risks the account |
| google-maps-scraper | not installed | calls an IP-lookup service even with `DISABLE_TELEMETRY=1` |
| Camoufox | skipped | over 1 GB RAM per session; only worth it if a site needs a Firefox fingerprint |
| Nitter, snscrape, twikit, TikTok-Api | skipped | dead, stale, or need logged-in accounts |

## If a protected site still fails

In order of cost: a phone hotspot to tell an IP block from a fingerprint block; Scrapling's
`RemoteSession` against a dedicated Chrome started with `--remote-debugging-port` and its own
`--user-data-dir`; SeleniumBase CDP mode as one extra engine; a free unblocker tier as the very last rung.
No residential proxy was bought: nothing in the benchmark needed one.

## Docker on macOS

The containers use about 4.5 GB whichever runtime hosts them. OrbStack returns memory to macOS after a
heavy scrape (Docker Desktop keeps it up to its VM cap), which helps on 16 GB machines, but it needs a
paid licence for commercial use. Colima is MIT. Lowering `NUQ_WORKER_COUNT` saves more than switching runtime.
