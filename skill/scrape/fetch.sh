#!/bin/bash
# fetch.sh <url> <out.md> [wait_ms]
# The ladder into a file, so page content never floods the agent's context:
#   1 firecrawl-local (self-hosted Firecrawl, default http://localhost:3002)
#   2 scrapling fetch --solve-cloudflare (headless stealth browser, patchright)
#   3 scrapling get (pure HTTP with TLS fingerprint impersonation, no browser)
#   4 scrapling fetch --real-chrome (the installed Google Chrome, headless; a visible window only with
#     SCRAPE_ALLOW_WINDOW=1)
# Every rung is judged by check.py (shape rule: visible text, HTTP status, wall markers), so a block
# page is never saved as content. Every rung has a hard wall-clock limit. Prints one OK/FAIL line.
#
# Env overrides: SCRAPLING_BIN (path to the scrapling CLI), FIRECRAWL_URL, FIRECRAWL_DIR (only used in a hint).
set -u
URL="$1"; OUT="$2"; WAIT="${3:-0}"
DIR="$(cd "$(dirname "$0")" && pwd)"
SC="${SCRAPLING_BIN:-$(command -v scrapling || echo "$HOME/.local/bin/scrapling")}"
FC="${FIRECRAWL_URL:-http://localhost:3002}"
TMP="$(mktemp -d)/page.md"
WHY=""

cap() { perl -e 'alarm shift; exec @ARGV' "$@"; }   # hard timeout: cap <seconds> cmd...
ok() { WHY=$(python3 -I "$DIR/check.py" "$TMP" "${1:-0}"); }
save() {
  { echo "<!-- SOURCE: $URL"; echo "     RETRIEVED (UTC): $(date -u +%FT%TZ)"; echo "     TOOL: $1 -->"; echo; cat "$TMP"; } >"$OUT"
  echo "OK   $1 -> $OUT ($(wc -w <"$OUT" | tr -d ' ') words)"
  exit 0
}

if [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "$FC/")" = 200 ]; then
  BODY=$(python3 -c 'import json,sys; print(json.dumps({"url": sys.argv[1], "formats": ["markdown"], "onlyMainContent": True, "waitFor": int(sys.argv[2])}))' "$URL" "$WAIT")
  ST=$(curl -s --max-time 150 -X POST "$FC/v1/scrape" -H 'Content-Type: application/json' -d "$BODY" |
    python3 -c 'import json,sys
d=(json.load(sys.stdin).get("data") or {})
open(sys.argv[1],"w").write(d.get("markdown") or "")
print((d.get("metadata") or {}).get("statusCode") or 0)' "$TMP" 2>/dev/null)
  ok "${ST:-0}" && save "firecrawl-local"
  echo "..   firecrawl-local: $WHY, escalating" >&2
else
  echo "..   firecrawl-local is down (start Docker, then: cd ${FIRECRAWL_DIR:-~/src/firecrawl} && docker compose up -d), skipping" >&2
fi

rm -f "$TMP"
cap 200 "$SC" extract fetch "$URL" "$TMP" --solve-cloudflare --network-idle --wait "$WAIT" --timeout 120000 --ai-targeted >/dev/null 2>&1
ok && save "scrapling fetch (headless stealth, solve_cloudflare)"
echo "..   scrapling stealth: $WHY, escalating" >&2

rm -f "$TMP"
cap 60 "$SC" extract get "$URL" "$TMP" --ai-targeted >/dev/null 2>&1
ok && save "scrapling get (TLS impersonation)"
echo "..   scrapling get: $WHY, escalating" >&2

rm -f "$TMP"
# Headless by default: no window ever appears on screen. SCRAPE_ALLOW_WINDOW=1 opts in to a visible window for the few
# walls that only a headed browser passes (DataDome: reuters.com, g2.com). Pop-up windows during background agent runs
# are disruptive, so the visible window is an explicit, per-run choice.
HEADED=""; [ "${SCRAPE_ALLOW_WINDOW:-0}" = 1 ] && HEADED="--no-headless"
cap 200 "$SC" extract fetch "$URL" "$TMP" --real-chrome $HEADED --solve-cloudflare --network-idle --wait "$WAIT" --timeout 120000 --ai-targeted >/dev/null 2>&1
ok && save "scrapling fetch (real Chrome${HEADED:+, headed})"
echo "..   scrapling real Chrome: $WHY" >&2

echo "FAIL $URL: rungs 1-4 blocked or thin. Next: playwright MCP, then curl -A 'Mozilla/5.0'."
exit 1
