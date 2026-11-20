# Traps that cost real time

Every item here was hit on the reference machine. Dates are when it was found or last verified.

## Firecrawl (self-hosted)

**1. `POSTGRES_DB` must stay `postgres`.** (2026-07-30)
The init script `apps/nuq-postgres/010-nuq.sql` starts with `CREATE EXTENSION pg_cron`, which can only
be created in the database that `cron.database_name` points at (`postgres`). Set `POSTGRES_DB=firecrawl`
and that line fails, psql aborts the whole script, the `nuq` schema is never created, and the api
container crash-loops with `relation "nuq.queue_scrape" does not exist`, answering every request empty.
Check:
```bash
docker compose exec -T nuq-postgres psql -U postgres -d postgres -c "\dt nuq.*"
# expect 4 tables: group_crawl, queue_crawl_finished, queue_scrape, queue_scrape_backlog
```

**2. The api container is the one that dies.** (2026-08-17, again 2026-11-20)
Symptom: `curl localhost:3002` returns `000` while `docker ps` shows the other Firecrawl containers up.
`docker ps -a` shows `firecrawl-api-1 Exited`. Causes seen: OOM kill (`exit code 137`,
`Port 3002 did not become available within 60000ms` in the log) when the Mac is short on RAM, and a
clean worker shutdown that never restarted. Fix: `docker compose up -d api` (about 15 s). If it dies
again within minutes, it is memory: give up on rung 1 for now and let the ladder skip it, which
`fetch.sh` does automatically.

**3. RAM is about 4.5 GB, not 2 GB.** (2026-11-11, `docker stats`)
api 2.9 GB, playwright-service 0.95 GB, searxng 250 MB, rabbitmq 180 MB, foundationdb 140 MB,
nuq-postgres 130 MB, redis 40 MB. Inside api there are nine ~350 MB Node processes, five of them
`nuq-worker`. `NUQ_WORKER_COUNT` (default 5) is the real knob and is **not** passed through by upstream
compose, so set it in `docker-compose.override.yml` (this repo sets 2: api 2.97 → 2.2 GB).
`NUM_WORKERS_PER_QUEUE` appears in compose but no code reads it. `MAX_RAM`/`MAX_CPU` are thresholds
above which workers refuse jobs; they do not lower memory. `CRAWL_CONCURRENT_REQUESTS` (default 10)
caps browser pages in playwright-service and limits peaks.

**4. Upstream publishes the API on all interfaces, with auth off.** (2026-11-20)
`"${PORT}:${INTERNAL_PORT}"` binds `0.0.0.0:3002`. With `USE_DB_AUTHENTICATION=false`, anyone on the
same network can use your scraper (and point it at your LAN). The override in this repo replaces the
port list with `127.0.0.1:3002` using Compose's `!override` tag (Compose ≥ 2.24). Verify with
`docker port firecrawl-api-1`.

**5. `firecrawl-mcp` "Invalid request body" on search.** (2026-11-03 to 2026-11-11)
Newer MCP clients (≥ 3.25.0) send cloud-only search fields (`sources: alexandria`, `domainTools`,
`toolDetail`) that an older self-hosted API rejects with HTTP 400. Upstream issue:
firecrawl-mcp-server #471. Two fixes: pin the MCP to `firecrawl-mcp@3.24.0` against an old server, or
run a server built from a commit after 2026-09-12 (which accepts the fields) and pin the MCP to match.
This repo pins Firecrawl at `32fa6f62` (2026-11-11) and `firecrawl-mcp@3.39.0`; MCP search verified
working with that pair on 2026-11-20. **Always pin the MCP version**: an unpinned `npx -y firecrawl-mcp`
silently picks up a new release when the npx cache refreshes. Workaround that always works: curl
`POST localhost:3002/v1/search` directly (that is what `search.py` and `fetch.sh` do).

**6. SearXNG needs the JSON format turned on**, otherwise Firecrawl cannot parse its answers
(`search.formats: [html, json]` in `settings.yml`). The default engine trio (duckduckgo, brave,
startpage) rate-limits or CAPTCHAs under sustained agent load and returns empty result sets, so the
config adds wikipedia, mojeek, bing, qwant, marginalia, seznam and dogpile with timeouts.

**7. Docker Desktop does not start itself** unless "Start Docker Desktop when you sign in" is on.
`open -a Docker`, then wait for `docker info` to succeed, then `docker compose up -d`.

**8. Pin Firecrawl to a commit or tag.** Upstream ships rolling patch tags, no GitHub release since v2.11.0 (as of 2026-11-11).
To update: `git pull --ff-only && docker compose build && docker compose up -d`. Before that, tag the
current images (`docker tag firecrawl-api:latest firecrawl-api:bak-<commit>`, same for
`playwright-service` and `nuq-postgres`) so you can roll back with `git checkout <commit>` and the tags.

## Scrapling

**9. 0.4 → 0.5 renamed everything.** (2026-11-11)
CLI `stealthy-fetch` → `fetch`. MCP `stealthy_fetch` → `browser_fetch_once`, `get` → `make_request`;
the bulk tools are gone, sessions are `browser_open` / `open_request_session`. Old agent briefs that
name the 0.4 tools will fail.

**10. Install the browser after install.** `uv tool install "scrapling[ai]==0.5.1"` then
`~/.local/share/uv/tools/scrapling/bin/patchright install chromium`. Rung 4 (`--real-chrome`) also
needs a normal Google Chrome installation.

**11. (Historical) `mcp<2` pin.** Scrapling 0.4.12 imported `mcp.server.fastmcp`, which mcp 2.0 renamed.
The pin was needed then; 0.5.1 requires mcp 2, so drop it.

## Content and agents

**12. HTTP 200 is not content.** See the benchmark: six "OK" pages in run 1 were wall pages. Every rung's
output goes through `check.py`. Its known blind spot is long login and cookie walls (Instagram).

**13. Agents forget rungs they are not told about.** A research brief that named Firecrawl and
Playwright but not Scrapling ended with an agent burning turns in a visible browser against a Cloudflare
wall that `--solve-cloudflare` passes in seconds. Paste the full ladder into every brief
(`docs/agent-brief-template.md`).

**14. Big MCP results overflow the tool-result limit** and get written to a JSON file under
`tool-results/`. Parse that file (`{status, content: [string], url}`) instead of fetching again.

**15. A "Loading…" page** means the content renders async. Fetch again with a wait
(`fetch.sh <url> <out> 20000`) or, better, wait for a selector (`--wait-selector`), as `yt.sh` does: a
fixed wait worked once and failed the next run.

**16. The Mac sleeps mid-run.** Start `caffeinate -i` (or `caffeinate -i <command>`) for long runs.

**17. Measuring free RAM on macOS:** use `memory_pressure` (last line, "free percentage"), and
`ps -Ao rss,comm -r | head` for the biggest consumers. Summing free + inactive pages from `vm_stat`
badly understates available memory and leads to closing apps for nothing.

## Downloads

**18. curl_cffi ships its own CA bundle**, which lacks some government issuers (the Swedish and German
parliaments' data hosts failed with "unable to get local issuer certificate"). `tools/dl.py` falls back
to the system curl (OS trust store) with certificate checks still on.

**19. Fresh browser profiles look like new visitors every time.** An Imperva-protected site answered
403 after four fresh-profile downloads in a minute. `tools/dl.py` keeps one persistent Chrome profile
per host under `~/.cache/scrape-dl-profiles/` so the challenge cookies carry over.

## YouTube

**20. yt-dlp and headless youtube.com were bot-blocked** from the reference IP (yt-dlp: "confirm you're
not a bot"; youtube.com's `get_transcript` returned 400). `yt.sh` goes through youtubetotranscript.com
instead. Try `yt-dlp --skip-download --write-auto-subs --sub-langs '<lang>.*'` on your own IP first; if
blocked, the bgutil PO-token provider container with the `mweb` client is the documented next step
(not tested here).
