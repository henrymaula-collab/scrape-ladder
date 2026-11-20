#!/usr/bin/env python3
"""shot.py <url> <out.png> [wait_ms] [--full] [--scroll N]
Screenshot of a public page via scrapling StealthyFetcher (solves Cloudflare), 1440x900.
--scroll N : scroll N viewport heights first (lazy images), screenshot that position.
Prints OK/FAIL. Check the PNG afterwards: a bot wall can still slip through."""
import sys
from scrapling.fetchers import StealthyFetcher
args = [a for a in sys.argv[1:] if not a.startswith("--") and not a.isdigit() or (a.isdigit() and sys.argv.index(a) == 3)]
url, out = sys.argv[1], sys.argv[2]
wait = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].isdigit() else 4000
full = "--full" in sys.argv
scroll = int(sys.argv[sys.argv.index("--scroll") + 1]) if "--scroll" in sys.argv else 0
def act(page):
    page.set_viewport_size({"width": 1440, "height": 900})
    page.wait_for_timeout(wait)
    for _ in range(scroll):
        page.mouse.wheel(0, 900); page.wait_for_timeout(700)
    page.screenshot(path=out, full_page=full)
    return page
try:
    StealthyFetcher.fetch(url, headless=True, solve_cloudflare=True, network_idle=False,
                          timeout=120000, page_action=act)
    print(f"OK {url} -> {out}")
except Exception as e:
    print(f"FAIL {url}: {e}"); sys.exit(1)
