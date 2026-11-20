#!/bin/bash
# verify.sh [skill_dir]   (default: ~/.claude/skills/scrape)
# Checks every component of the ladder and prints PASS / WARN / FAIL per line, then a summary.
# FAIL = the ladder is broken at that point. WARN = optional piece missing; the ladder still works without it.
# Makes a handful of real web requests (one search, two page fetches). Read-only otherwise.
set -u
SK="${1:-$HOME/.claude/skills/scrape}"
FC="${FIRECRAWL_URL:-http://localhost:3002}"
OS="${OPENSERP_URL:-http://127.0.0.1:7000}"
SC="${SCRAPLING_BIN:-$(command -v scrapling || echo "$HOME/.local/bin/scrapling")}"
T="$(mktemp -d)"
P=0; W=0; F=0
pass() { echo "PASS $*"; P=$((P+1)); }
warn() { echo "WARN $*"; W=$((W+1)); }
fail() { echo "FAIL $*"; F=$((F+1)); }

# 1. Docker
if docker info >/dev/null 2>&1; then pass "docker daemon up"; else fail "docker daemon down (macOS: open -a Docker)"; fi

# 2. Firecrawl API, and that it is NOT published beyond loopback
c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$FC/")
[ "$c" = 200 ] && pass "firecrawl api $FC -> 200" || fail "firecrawl api $FC -> $c (cd ~/src/firecrawl && docker compose up -d)"
if docker port firecrawl-api-1 2>/dev/null | grep -qE '0\.0\.0\.0|\[::\]'; then
  fail "firecrawl api is published on all interfaces with auth off; apply the ports override in docker-compose.override.yml"
elif docker port firecrawl-api-1 >/dev/null 2>&1; then pass "firecrawl api published on loopback only"; fi

# 3. Search through Firecrawl -> SearXNG
n=$(curl -s --max-time 60 -X POST "$FC/v1/search" -H 'Content-Type: application/json' -d '{"query":"web scraping","limit":3}' |
    python3 -c 'import json,sys
try: print(len(json.load(sys.stdin).get("data") or []))
except Exception: print(0)')
[ "${n:-0}" -gt 0 ] && pass "firecrawl /v1/search returned $n results (SearXNG)" || fail "firecrawl /v1/search returned nothing (docker logs firecrawl-searxng)"

# 4. openserp (optional)
n=$(curl -s --max-time 45 "$OS/duckduckgo/search?text=web+scraping&limit=3" |
    python3 -c 'import json,sys
try: print(len(json.load(sys.stdin).get("results") or []))
except Exception: print(0)')
[ "${n:-0}" -gt 0 ] && pass "openserp duckduckgo returned $n results" || warn "openserp not answering on $OS (scripts/openserp.sh); search.py still works with SearXNG alone"

# 5. Scrapling
v=$("$SC" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
case "$v" in 0.5.*) pass "scrapling $v at $SC";; "") fail "scrapling not found (uv tool install 'scrapling[ai]==0.5.1')";; *) warn "scrapling $v; this setup was verified on 0.5.1 (CLI/MCP names changed in 0.5)";; esac

# 6. Google Chrome for the real-Chrome rung (optional)
if [ -d "/Applications/Google Chrome.app" ] || command -v google-chrome >/dev/null 2>&1 || command -v google-chrome-stable >/dev/null 2>&1; then
  pass "Google Chrome installed (rung 4)"; else warn "Google Chrome not found; rung 4 (--real-chrome) will fail"; fi

# 7. Skill files
for f in SKILL.md fetch.sh check.py search.py yt.sh; do [ -f "$SK/$f" ] || fail "missing $SK/$f"; done
[ -x "$SK/fetch.sh" ] && pass "skill files in $SK" || fail "fetch.sh not executable in $SK (chmod +x)"

# 8. check.py gate: must reject a wall page and accept real text
printf 'Just a moment...\nChecking your browser before accessing the site. Ray ID: 123\n' >"$T/wall.md"
python3 -c 'print(("Real paragraph about the topic with enough words to count as content. " * 40))' >"$T/real.md"
python3 -I "$SK/check.py" "$T/wall.md" 403 >/dev/null && fail "check.py accepted a wall page" || pass "check.py rejects a wall page"
python3 -I "$SK/check.py" "$T/real.md" 200 >/dev/null && pass "check.py accepts real content" || fail "check.py rejected real content"

# 9. End-to-end: an easy page (should be rung 1) and a Cloudflare-walled one (usually rung 2)
r=$("$SK/fetch.sh" "https://en.wikipedia.org/wiki/Web_scraping" "$T/easy.md" 2>/dev/null)
case "$r" in OK*) pass "fetch.sh easy page: ${r#OK   }";; *) fail "fetch.sh easy page: $r";; esac
r=$("$SK/fetch.sh" "https://www.crunchbase.com/organization/supercell" "$T/cf.md" 2>/dev/null)
case "$r" in OK*) pass "fetch.sh Cloudflare page: ${r#OK   }";; *) warn "fetch.sh Cloudflare page: $r (walls change; rerun once before debugging)";; esac

# 10. MCP servers registered in Claude Code (user scope)
if [ -f "$HOME/.claude.json" ]; then
  for s in firecrawl-local scrapling playwright; do
    python3 -I -c 'import json,os,sys; d=json.load(open(os.path.expanduser("~/.claude.json"))); sys.exit(0 if sys.argv[1] in (d.get("mcpServers") or {}) else 1)' "$s" \
      && pass "MCP server '$s' registered" || warn "MCP server '$s' not in user scope of ~/.claude.json (README step 6)"
  done
else
  warn "no ~/.claude.json; MCP registration not checked (not using Claude Code?)"
fi

rm -rf "$T"
echo "---- $P pass, $W warn, $F fail"
[ "$F" = 0 ]
