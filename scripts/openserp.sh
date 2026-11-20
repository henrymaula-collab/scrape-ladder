#!/bin/bash
# openserp.sh — run openserp (karust/openserp 0.8.17, multi-engine SERP API: DuckDuckGo, Google, ...) as a
# hardened container on 127.0.0.1:7000. search.py merges it with Firecrawl's SearXNG search.
# Hardening follows a static audit of the repo (2026-11-11): loopback publish only, read-only root fs,
# all capabilities dropped, no-new-privileges, CORS off, per-request proxy header off, image pinned by digest.
# Never: publish without the 127.0.0.1 prefix, enable the captcha solver, enable extract.allow_private_networks,
# run `npx -y @openserp/mcp` unpinned. Its /extract endpoint returns arbitrary page text to an agent, which is a
# prompt-injection channel like any scraped page.
set -euo pipefail
if docker inspect openserp >/dev/null 2>&1; then
  echo "openserp container exists; starting it"; docker start openserp >/dev/null; exit 0
fi
docker run -d --name openserp --restart unless-stopped \
  -p 127.0.0.1:7000:7000 \
  --read-only --tmpfs /tmp --tmpfs /home/chrome --shm-size 1g \
  --cap-drop ALL --security-opt no-new-privileges \
  -e OPENSERP_CORS_ENABLED=false \
  -e OPENSERP_PROXIES_ALLOW_REQUEST_PROXY_URL=false \
  -e OPENSERP_SERVER_INSECURE=false \
  -e OPENSERP_APP_SAVE_LOG=false \
  karust/openserp@sha256:526c45d65ae83d3820f43ccbcf4c9a1dcb4c03ce2023c357c57ece9f43d7a917 \
  serve -a 0.0.0.0 -p 7000
echo "OK   openserp on 127.0.0.1:7000 (test: curl -s '127.0.0.1:7000/duckduckgo/search?text=test&limit=3')"
