#!/usr/bin/env python3
"""search.py "<query>" [limit] -> merged, de-duplicated web search as TSV lines: engines<TAB>url<TAB>title<TAB>snippet
Backends, all local and keyless: firecrawl-local /v1/search (SearXNG, :3002) and openserp (:7000; duckduckgo, google).
A backend that is down or blocked is skipped and named on stderr. Use for breadth: run several phrasings.
Env overrides: FIRECRAWL_URL, OPENSERP_URL."""
import json, os, sys, urllib.request, urllib.parse, concurrent.futures as cf
FC = os.environ.get("FIRECRAWL_URL", "http://localhost:3002")
OS = os.environ.get("OPENSERP_URL", "http://127.0.0.1:7000")
q = sys.argv[1]; limit = int(sys.argv[2]) if len(sys.argv) > 2 else 10

def http(url, body=None, t=45):
    req = urllib.request.Request(url, data=json.dumps(body).encode() if body else None,
                                 headers={"Content-Type": "application/json"})
    return json.load(urllib.request.urlopen(req, timeout=t))

def searxng():
    d = http(f"{FC}/v1/search", {"query": q, "limit": limit})
    return [(r.get("url"), r.get("title"), r.get("description")) for r in d.get("data") or []]

def openserp(engine):
    d = http(f"{OS}/{engine}/search?" + urllib.parse.urlencode({"text": q, "limit": limit}))
    if d.get("error"): raise RuntimeError(d.get("message") or d["error"])
    return [(r.get("url"), r.get("title"), r.get("snippet")) for r in d.get("results") or [] if r.get("type") == "organic"]

jobs = {"searxng": searxng, "ddg": lambda: openserp("duckduckgo"), "google": lambda: openserp("google")}
seen = {}
with cf.ThreadPoolExecutor(3) as ex:
    futs = {ex.submit(f): name for name, f in jobs.items()}
    for fu in cf.as_completed(futs):
        name = futs[fu]
        try:
            rows = fu.result()
        except Exception as e:
            print(f"..   {name}: {str(e)[:80]}", file=sys.stderr); continue
        print(f"..   {name}: {len(rows)} results", file=sys.stderr)
        for rank, (url, title, snip) in enumerate(rows):
            if not url or "google.com/goto" in url: continue
            key = url.split("#")[0].rstrip("/").replace("://www.", "://")
            e = seen.setdefault(key, {"url": url, "title": title or "", "snip": snip or "", "src": [], "score": 0.0})
            e["src"].append(name); e["score"] += 1.0 / (rank + 1)
            if len(snip or "") > len(e["snip"]): e["snip"] = snip
clean = lambda s: " ".join((s or "").split())
for e in sorted(seen.values(), key=lambda e: -e["score"]):
    print("\t".join([",".join(e["src"]), e["url"], clean(e["title"]), clean(e["snip"])[:300]]))
