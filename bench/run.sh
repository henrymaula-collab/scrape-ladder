#!/bin/bash
# run.sh [out_dir]  — benchmark fetch.sh against sites behind different bot walls (bench/sites.txt).
# One fetch per site, sequential, so the load on each site is a single page view.
# Output: <out_dir>/<name>.md per site and <out_dir>/results.txt (name|wall|seconds|fetch.sh output).
# Set SCRAPE_ALLOW_WINDOW=1 to let rung 4 open a visible Chrome window (the only thing that passed DataDome).
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
FETCH="${FETCH:-$HOME/.claude/skills/scrape/fetch.sh}"
OUT="${1:-$HERE/out-$(date +%Y%m%d-%H%M)}"; mkdir -p "$OUT"
while IFS='|' read -r name wall url; do
  [ -z "$name" ] && continue
  s=$(date +%s)
  r=$("$FETCH" "$url" "$OUT/$name.md" 2>&1 | tr '\n' ' ')
  echo "$name|$wall|$(( $(date +%s)-s ))s|$r" | tee -a "$OUT/results.txt"
done <"$HERE/sites.txt"
