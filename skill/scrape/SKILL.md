---
name: scrape
description: Local web ladder - firecrawl-local, scrapling stealth (Cloudflare), scrapling get, scrapling real Chrome, playwright, curl. Use for ANY web search, page scrape, crawl, docs harvest or YouTube transcript. Never WebSearch/WebFetch.
argument-hint: <url | question | youtube-url>
---

# /scrape

Task: $ARGUMENTS

## The ladder (in this order, escalate only when a rung fails)
1. **firecrawl-local**: `mcp__firecrawl-local__firecrawl_search`, `_scrape`, `_map`, `_crawl`, `_parse` (PDF). Search runs on local SearXNG. If `curl -s -o /dev/null -w '%{http_code}' localhost:3002` is not 200: start Docker (`open -a Docker` on macOS), wait for `docker info`, then `cd ~/src/firecrawl && docker compose up -d`. If only the api container is down, `docker compose up -d api` is enough. Give it 2-3 tries at most, then skip the rung. If the MCP search tool says "Invalid request body", curl `localhost:3002/v1/search` instead (see the repo's docs/traps.md).
2. **scrapling headless stealth**: `mcp__scrapling__browser_fetch_once` with `solve_cloudflare: true` (CLI: `scrapling extract fetch <url> <out.md> --solve-cloudflare`). Use it for Cloudflare, PerimeterX, 403, "Just a moment". (Scrapling 0.5.x; the 0.4 names `stealthy_fetch`/`stealthy-fetch` are gone.)
3. **scrapling get**: `mcp__scrapling__make_request` (CLI: `scrapling extract get`). TLS impersonation, no browser. Use it for 429s and fingerprint blocks on pages that need no JS.
4. **scrapling real Chrome**: CLI `scrapling extract fetch <url> <out.md> --real-chrome --solve-cloudflare` (headless). Add `--no-headless` only when the human has agreed to a visible window: the headed window is the only rung that passed DataDome (reuters.com, g2.com, measured 2026-11-11); headless real Chrome passes Imperva but not DataDome.
5. **playwright** MCP (`--headless`): only when you must click, scroll or fill forms.
6. `curl -sL -A "Mozilla/5.0 ..."` as the last resort.

Never use WebSearch or WebFetch. Never automate a logged-in social account (accounts get restricted). Paywalls stay off-limits.
Background runs never open visible browser windows; a headed browser is an explicit opt-in (`SCRAPE_ALLOW_WINDOW=1`).
A long run on macOS: start `caffeinate -i` first, the Mac sleeps mid-run otherwise.

## Search broadly
- `python3 -I ~/.claude/skills/scrape/search.py "<query>" [limit]` merges SearXNG (firecrawl-local) and openserp (DuckDuckGo, Google) into de-duplicated TSV: engines, url, title, snippet. Engines that are down are named on stderr. For breadth run several phrasings and languages, not one query with a high limit.
- openserp is the container `openserp` on `127.0.0.1:7000` (`docker start openserp`). Never publish it on another interface.

## Keep the context lean
- If you only need part of a page, run `~/.claude/skills/scrape/fetch.sh <url> <out.md> [wait_ms]`. It runs rungs 1-4 into a file with a provenance header. `check.py` judges every rung (visible text under 600 chars, a 401/403/429/503 on a short page, or a wall marker on a short page = blocked), so a block page is never saved as content, and every rung has a hard time limit. Then grep or read only what you need.
- For many pages, hand the work to subagents and paste the whole ladder above into the brief (template: docs/agent-brief-template.md in the repo). Agents forget the stealth rungs when the brief names only part of the ladder.
- An MCP result too big for the tool limit lands as JSON under `tool-results/`. Parse that file instead of fetching again.

## Checks
- `python3 -I ~/.claude/skills/scrape/check.py <file> [status]` tells you whether a saved page is real content.
- HTTP 200 does not mean content. Look for interstitial text, login walls and empty shells before you trust a page.
- If the page says "Loading" or "Generating", fetch again with a wait (`fetch.sh <url> <out> 20000`, or `wait` in scrapling).
- For a docs site without a map, try `/llms.txt`, `/llms-full.txt` and `/sitemap.xml`.

## Recipes
- **YouTube transcript**: `~/.claude/skills/scrape/yt.sh <url|id> <out.txt>`. Goes through youtubetotranscript.com with scrapling stealth, waiting for the transcript element. Try `yt-dlp --skip-download --write-auto-subs` first if it is not bot-blocked on your IP.
- **Screenshot of a Cloudflare-walled page**: `~/.local/share/uv/tools/scrapling/bin/python -I tools/shot.py <url> <out.png> [wait_ms] [--full] [--scroll N]`.
- **PDF download behind a JS challenge**: `~/.local/share/uv/tools/scrapling/bin/python -I tools/dl.py <url> <out.pdf>` (curl_cffi, then system curl, then headless real Chrome with a persistent per-host profile; accepts only `%PDF-`).
