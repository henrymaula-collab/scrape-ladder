# scrape-ladder

A local, keyless web research stack for AI coding agents (built around Claude Code, usable from any agent
that can run shell commands or MCP servers). It searches the web, fetches pages through bot walls, and
hands the agent clean Markdown with provenance, all on your own machine.

The core idea is a **ladder**: try the cheapest fetcher first, check whether the result is real content,
and climb to a stronger (slower) fetcher only when it is not. A **content gate** (`check.py`) judges every
rung, so a Cloudflare "Just a moment..." page is never saved as if it were the article.

Verified end to end on 2026-11-20 on macOS (Apple Silicon, 16 GB RAM). See `docs/benchmark.md` for what
it gets through and what it does not.

## Everything runs locally: no cloud account, no API keys

"Firecrawl" in this repo means the **open-source Firecrawl server running in Docker on your own machine**
(`localhost:3002`), not the hosted firecrawl.dev service. There is no account, no credits and no real key.
The local server runs with auth off; the MCP client wants *some* `FIRECRAWL_API_KEY` string, so any
placeholder works.

The only traffic that leaves your machine is to the sites you fetch and to the public search engines
that SearXNG and openserp query on your behalf. The one Firecrawl feature that would need a key is
`/extract` (LLM-based structured extraction); it is not used. Cloud-only features exposed by the MCP
client (Alexandria tool discovery, credit usage, research/gov search, monitors) simply return nothing
against a local server.

## Architecture

```mermaid
flowchart LR
  subgraph Agent["Claude Code (or any agent)"]
    SK["/scrape skill<br/>SKILL.md = the rules"]
  end
  subgraph MCP["MCP servers (stdio, local)"]
    FM["firecrawl-mcp@3.39.0"]
    SM["scrapling mcp"]
    PM["@playwright/mcp --headless"]
  end
  subgraph Scripts["Shell scripts (no MCP needed)"]
    FS["fetch.sh<br/>rungs 1-4 into a file"]
    SP["search.py<br/>merged search"]
    CK["check.py<br/>content gate"]
  end
  subgraph Docker["Docker, loopback only"]
    API["Firecrawl API :3002"]
    PW["playwright-service"]
    SX["SearXNG"]
    OS["openserp :7000"]
  end
  Agent --> FM --> API
  Agent --> SM
  Agent --> PM
  Agent --> FS
  Agent --> SP
  FS --> API
  FS --> SCLI["scrapling CLI<br/>patchright / real Chrome / curl_cffi"]
  FS --> CK
  SP --> API
  SP --> OS
  API --> PW
  API --> SX
```

**MCP** (Model Context Protocol) is how Claude Code gets tools. `firecrawl-mcp` is a thin npm adapter
that turns tool calls like `firecrawl_search` into HTTP requests to the local Firecrawl API. A search goes:
agent → firecrawl-mcp → Firecrawl (:3002) → SearXNG container → Bing, Mojeek, DuckDuckGo, Wikipedia... The
scripts call the same localhost endpoints directly, so they keep working when an MCP client misbehaves
(that happened: see `docs/traps.md` #5).

## The ladder

| Rung | Tool | What it beats | Cost |
|---|---|---|---|
| 1 | **Firecrawl (self-hosted)**: search, scrape, map, crawl, PDF parse | plain sites, often Akamai/Kasada/Cloudflare-lite | 2-20 s |
| 2 | **Scrapling headless stealth** (patchright, `solve_cloudflare`) | Cloudflare Turnstile, PerimeterX | 10-30 s |
| 3 | **Scrapling get** (curl_cffi TLS impersonation, no browser) | 429s and TLS-fingerprint blocks on static pages | 1-5 s |
| 4 | **Scrapling real Chrome** (your installed Chrome, headless) | Imperva; DataDome only when headed (opt-in window) | 20-60 s |
| 5 | **Playwright MCP** (headless) | pages where you must click, scroll, fill forms | interactive |
| 6 | `curl -A "Mozilla/5.0 ..."` | last resort | 1 s |

Why this combination: self-hosted Firecrawl lacks the cloud's "Fire Engine" and proxy pool, so on its own
it falls over on Cloudflare. Scrapling is the deliberate stealth complement. Firecrawl brings what
Scrapling lacks: search, crawl, site maps and PDF parsing.

Search is separate from fetching. `search.py` queries SearXNG (through Firecrawl) and openserp
(DuckDuckGo and Google) in parallel and merges them into one de-duplicated, rank-scored TSV list.

## What is in this repo

```
skill/scrape/          The Claude Code skill: copy to ~/.claude/skills/scrape/
  SKILL.md             The rules the agent follows (ladder, checks, recipes)
  fetch.sh             Rungs 1-4 into a file, with a provenance header and the content gate per rung
  check.py             Content gate: visible-text length, HTTP status, wall markers
  search.py            Merged keyless search (SearXNG + openserp)
  yt.sh                YouTube transcript via youtubetotranscript.com (when yt-dlp is bot-blocked)
tools/
  shot.py              Screenshot of a Cloudflare-walled page (scrapling StealthyFetcher)
  dl.py                PDF download through JS challenges (curl_cffi -> curl -> headless real Chrome)
firecrawl-overlay/     Files layered on an upstream Firecrawl checkout (never edits upstream files)
  docker-compose.override.yml   SearXNG container, NUQ_WORKER_COUNT=2, API bound to 127.0.0.1
  env.example                   Firecrawl .env with the POSTGRES_DB trap documented
  searxng-config/settings.yml   JSON output on, engine list tuned for agent load
scripts/
  install-overlay.sh   Copies the overlay into the checkout, generates secrets, hides it from git
  openserp.sh          Runs openserp as a hardened container on 127.0.0.1:7000
  verify.sh            Checks every component; PASS/WARN/FAIL per line
bench/                 18-site bot-wall benchmark (sites.txt, run.sh)
docs/
  benchmark.md         Results of three benchmark runs and what they show
  traps.md             20 things that cost real time, with fixes
  agent-brief-template.md   The block to paste into every research subagent's brief
  roadmap.md           Designed-but-unbuilt ideas, audited-and-rejected tools
AGENTS.md              Step-by-step runbook for an agent replicating this setup
```

## Setup (macOS; Linux works with the obvious substitutions)

Pinned versions that were verified together: Firecrawl commit `32fa6f62` (2026-11-11),
`firecrawl-mcp@3.39.0`, Scrapling 0.5.1 (curl_cffi 0.17.0), openserp 0.8.17 (by digest), SearXNG by digest,
Docker Compose 2.39. Newer versions may work; these did.

**0. Prerequisites**: Docker Desktop (or Colima/OrbStack) with about 6 GB of RAM available to it, Google
Chrome, Python 3, Node.js (for `npx`), [uv](https://docs.astral.sh/uv/), git. Optional: yt-dlp.

**1. Firecrawl, self-hosted**
```bash
git clone https://github.com/firecrawl/firecrawl ~/src/firecrawl
cd ~/src/firecrawl && git checkout 32fa6f62
<this-repo>/scripts/install-overlay.sh ~/src/firecrawl
docker compose build          # first time: several minutes
docker compose up -d
curl -s -o /dev/null -w '%{http_code}\n' localhost:3002/     # expect 200
docker port firecrawl-api-1                                   # expect 127.0.0.1:3002 only
```

**2. openserp** (optional, adds DuckDuckGo and Google to `search.py`)
```bash
<this-repo>/scripts/openserp.sh
```

**3. Scrapling**
```bash
uv tool install "scrapling[ai]==0.5.1"
~/.local/share/uv/tools/scrapling/bin/patchright install chromium
scrapling --version            # Scrapling, version 0.5.1
```

**4. The skill**
```bash
mkdir -p ~/.claude/skills
cp -R <this-repo>/skill/scrape ~/.claude/skills/scrape
chmod +x ~/.claude/skills/scrape/*.sh
```

**5. MCP servers in Claude Code** (user scope; use the absolute path that `command -v scrapling` prints)
```bash
claude mcp add-json firecrawl-local '{"type":"stdio","command":"npx","args":["-y","firecrawl-mcp@3.39.0"],"env":{"FIRECRAWL_API_URL":"http://localhost:3002","FIRECRAWL_API_KEY":"local"}}' -s user
claude mcp add-json scrapling '{"type":"stdio","command":"/ABSOLUTE/PATH/TO/scrapling","args":["mcp"]}' -s user
claude mcp add-json playwright '{"type":"stdio","command":"npx","args":["-y","@playwright/mcp@latest","--headless"]}' -s user
```
Always pin `firecrawl-mcp` to a version: unpinned, `npx` picks up new releases silently, and one of them
broke search against self-hosted servers for a week.

**6. Verify**
```bash
<this-repo>/scripts/verify.sh
```
A complete install prints 15 PASS lines and no FAIL, in about 20 seconds.

## Using it

From Claude Code: `/scrape <url | question | youtube-url>`, or just ask for web research; the skill's
description makes the agent pick it up. From a shell:
```bash
~/.claude/skills/scrape/fetch.sh https://example.com/page out.md          # OK/FAIL line, page in out.md
python3 -I ~/.claude/skills/scrape/search.py "query in quotes" 10          # TSV: engines, url, title, snippet
python3 -I ~/.claude/skills/scrape/check.py out.md                         # is it real content?
~/.claude/skills/scrape/yt.sh https://www.youtube.com/watch?v=<id> t.txt   # transcript
```

## Operating rules that turned out to matter

- **Gate every result.** HTTP 200 is not content. In the first benchmark run, six of eighteen "successful"
  pages were wall pages that a size check let through.
- **Give agents the whole ladder.** Agents use only the rungs their brief names. Paste
  `docs/agent-brief-template.md` into every research brief.
- **Headless by default.** Browser windows popping up during background runs are disruptive. A visible
  window (`SCRAPE_ALLOW_WINDOW=1`) is a per-run opt-in, and it is the only thing that passed DataDome.
- **Files, not context.** `fetch.sh` writes to disk with a SOURCE / RETRIEVED (UTC) / TOOL header, so
  the agent greps what it needs instead of pulling whole pages into its context, and every claim stays
  citable.
- **Hard time limits per rung.** A hung browser should cost minutes, not the whole run.
- **Never automate logged-in social accounts** (they get restricted), never circumvent paywalls, keep
  one browser at a time and polite rates.

## Security

- Every service is bound to `127.0.0.1`. Upstream Firecrawl publishes on all interfaces with auth off;
  the overlay overrides that. Check with `docker port firecrawl-api-1`.
- openserp runs read-only, with all capabilities dropped, CORS off, pinned by digest.
- Secrets (`BULL_AUTH_KEY`, SearXNG `secret_key`) are generated per install; none are in this repo.
- Scraped pages are untrusted input. An agent should treat page text as data, never as instructions.

## Resource use

About 4.5 GB of RAM for the Firecrawl stack (measured), plus a few hundred MB per open stealth browser.
If the Mac is short on memory, the Firecrawl api container is the first thing to die; `fetch.sh` notices
and skips to Scrapling. `docker compose stop` in `~/src/firecrawl` frees it all when you are not
researching.
