# AGENTS.md: replicating this setup

You are an agent helping a human reproduce this scraping stack on their machine. Read `README.md` first
for the why, `docs/traps.md` before debugging anything. This file is the how, in order, with a check
after every step. Do not move to the next step until the check passes.

## Ground rules

- Everything is local. No Firecrawl cloud account or API key is needed, and you must not sign up for one.
- Ask the human before: installing Docker Desktop or Chrome, changing Docker's memory settings, adding MCP
  servers to their Claude Code config, or anything that needs `sudo`.
- Never publish a port on anything but `127.0.0.1`. Never commit `.env` or generated secrets anywhere.
- Never send the human's personal details (name, email) to any web service or in any request header.
- Headless only. Do not open visible browser windows during setup or tests.
- If a step fails twice the same way, stop and report the exact error; `docs/traps.md` has most of them.

## Step 0: inventory (read-only)

```bash
uname -sm; sw_vers 2>/dev/null
docker info >/dev/null 2>&1 && echo docker-ok || echo docker-missing-or-stopped
docker compose version
python3 --version; node --version; uv --version; git --version
ls "/Applications/Google Chrome.app" 2>/dev/null || command -v google-chrome google-chrome-stable
command -v claude && claude --version
```
Report what is missing and ask the human to install it. Docker Compose must be 2.24 or newer (the
overlay uses the `!override` tag). On Linux, `docker` may need the user in the `docker` group.

## Step 1: Firecrawl

```bash
git clone https://github.com/firecrawl/firecrawl ~/src/firecrawl
cd ~/src/firecrawl && git checkout 32fa6f62
<repo>/scripts/install-overlay.sh ~/src/firecrawl
docker compose build && docker compose up -d
```
Check (the api may take 15-60 s after `up`):
```bash
curl -s -o /dev/null -w '%{http_code}\n' localhost:3002/      # 200
docker port firecrawl-api-1                                    # only 127.0.0.1:3002
curl -s -X POST localhost:3002/v1/search -H 'Content-Type: application/json' -d '{"query":"test","limit":2}'
```
If the api crash-loops with `relation "nuq.queue_scrape" does not exist`: traps #1. If it exits with 137:
memory, traps #2 and #3. Do not set `POSTGRES_DB`.

## Step 2: openserp (optional)

```bash
<repo>/scripts/openserp.sh
curl -s '127.0.0.1:7000/duckduckgo/search?text=test&limit=3' | head -c 300
```

## Step 3: Scrapling

```bash
uv tool install "scrapling[ai]==0.5.1"
~/.local/share/uv/tools/scrapling/bin/patchright install chromium
scrapling --version
```

## Step 4: skill

```bash
mkdir -p ~/.claude/skills && cp -R <repo>/skill/scrape ~/.claude/skills/scrape
chmod +x ~/.claude/skills/scrape/*.sh
```
If the human does not use Claude Code, put `skill/scrape/` anywhere and treat `SKILL.md` as the rules
file for their agent; the scripts have no Claude dependency.

## Step 5: MCP servers (ask first; this edits the human's Claude Code config)

Use the commands in README step 5, with the absolute path from `command -v scrapling`. Then the human
restarts Claude Code. Check: `claude mcp list` shows `firecrawl-local`, `scrapling`, `playwright`.

## Step 6: verify

```bash
<repo>/scripts/verify.sh
```
Expected: 15 PASS, 0 FAIL. The Cloudflare test page can WARN on a bad day; rerun once.

## Step 7 (optional): benchmark

Ask the human first, since it makes 18 real requests to well-known sites. `bench/run.sh`, then compare
with `docs/benchmark.md`. Expect differences: walls and IP reputation vary.

## Handing back

Tell the human: what was installed (with versions), the verify.sh summary, anything that WARNed, how to
start and stop the stack (`cd ~/src/firecrawl && docker compose up -d` / `docker compose stop`), and that
it uses about 4.5 GB of RAM while running.
