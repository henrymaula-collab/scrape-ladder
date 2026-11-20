#!/bin/bash
# install-overlay.sh [firecrawl_dir]   (default: ~/src/firecrawl)
# Copies the local overlay (compose override, SearXNG config, .env) into an upstream Firecrawl checkout,
# generates fresh secrets, and hides the overlay from git so `git pull` stays clean.
# Never overwrites a file that already exists; prints what it skipped.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
FC="${1:-$HOME/src/firecrawl}"
OV="$REPO/firecrawl-overlay"

[ -f "$FC/docker-compose.yaml" ] || { echo "FAIL no Firecrawl checkout at $FC (git clone https://github.com/firecrawl/firecrawl $FC)"; exit 1; }
command -v openssl >/dev/null || { echo "FAIL openssl not found"; exit 1; }

put() {  # put <src> <dst>
  if [ -e "$2" ]; then echo "skip  $2 exists"; else mkdir -p "$(dirname "$2")"; cp "$1" "$2"; echo "copy  $2"; fi
}
put "$OV/docker-compose.override.yml" "$FC/docker-compose.override.yml"
put "$OV/searxng-config/settings.yml" "$FC/searxng-config/settings.yml"
put "$OV/env.example" "$FC/.env"

# Fresh secrets, only where the placeholder is still in place.
for f in "$FC/searxng-config/settings.yml" "$FC/.env"; do
  if grep -q CHANGE_ME "$f"; then
    S="$(openssl rand -hex 32)" perl -pi -e 's/CHANGE_ME/$ENV{S}/g' "$f"; echo "secret $f"
  fi
done

# Keep the overlay out of upstream's git status (.env is already gitignored upstream).
EX="$FC/.git/info/exclude"
if [ -f "$EX" ]; then
  for p in docker-compose.override.yml searxng-config/; do
    grep -qxF "$p" "$EX" || { echo "$p" >>"$EX"; echo "exclude $p"; }
  done
fi
echo "OK   overlay in $FC. Next: cd $FC && docker compose build && docker compose up -d"
