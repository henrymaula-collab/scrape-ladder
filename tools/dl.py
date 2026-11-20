#!/usr/bin/env python
"""dl.py <url> <out.pdf> -> download a PDF; accept only real PDFs (%PDF- magic). Never overwrites an existing file.
Run with: ~/.local/share/uv/tools/scrapling/bin/python -I tools/dl.py <url> <out.pdf>
Rung 1: curl_cffi with Chrome TLS impersonation (fast, no browser).
Rung 1b: system curl (macOS trust store) when curl_cffi fails, e.g. on a certificate chain its CA bundle lacks.
Rung 2 (only when the HTTP rungs get a challenge page or an error status): real Chrome, headless (no window), passes the
        site's JS challenge (Imperva/Incapsula, Cloudflare, DataDome...), then fetches the file from inside the page so
        the request carries the browser's own cookies and fingerprint.
Prints one line: OK <bytes> <pages> <sha256> via=<rung> | FAIL <reason>."""
import sys, os, hashlib, subprocess, base64, tempfile, shutil, time, urllib.parse
url, out = sys.argv[1], sys.argv[2]
if os.path.exists(out):
    print(f"FAIL exists: {out}"); sys.exit(2)

def finish(b, via):
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    open(out, "wb").write(b)
    try:
        info = subprocess.run(["pdfinfo", out], capture_output=True, text=True).stdout
        pages = next((l.split()[1] for l in info.splitlines() if l.startswith("Pages:")), "?")
    except Exception:
        pages = "?"
    print(f"OK {len(b)} {pages} {hashlib.sha256(b).hexdigest()} via={via}"); sys.exit(0)

why = ""
try:
    from curl_cffi import requests
    r = requests.get(url, impersonate="chrome", timeout=180, allow_redirects=True, headers={"Accept": "application/pdf,*/*;q=0.8"})
    if r.status_code == 200 and r.content[:5] == b"%PDF-":
        finish(r.content, "curl_cffi")
    why = f"curl_cffi: http {r.status_code}, starts {r.content[:30]!r}"
    if r.status_code == 404:
        print(f"FAIL http 404"); sys.exit(1)
except SystemExit:
    raise
except Exception as e:
    why = f"curl_cffi: {str(e)[:100]}"

# Rung 1b: the system curl. curl_cffi ships its own CA bundle, which lacks some government issuers (data.riksdagen.se,
# dserver.bundestag.de failed with "unable to get local issuer certificate", 2026-11-11); macOS curl uses the system
# trust store. Certificate checking stays on.
try:
    tmp = out + ".part"
    rc = subprocess.run(["curl", "-sL", "--max-time", "180", "-A",
                         "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
                         "-H", "Accept: application/pdf,*/*;q=0.8", "-o", tmp, url]).returncode
    b = open(tmp, "rb").read() if os.path.exists(tmp) else b""
    if os.path.exists(tmp): os.remove(tmp)
    if rc == 0 and b[:5] == b"%PDF-":
        finish(b, "curl")
    why += f"; curl: rc {rc}, starts {b[:30]!r}"
except SystemExit:
    raise
except Exception as e:
    why += f"; curl: {str(e)[:100]}"

JS = """async (u) => {
  const r = await fetch(u, {credentials: 'include'});
  const a = new Uint8Array(await r.arrayBuffer()); let s = '';
  for (let i = 0; i < a.length; i += 0x8000) s += String.fromCharCode.apply(null, a.subarray(i, i + 0x8000));
  return {status: r.status, ct: r.headers.get('content-type'), b64: btoa(s)};
}"""
# One persistent Chrome profile per host: the challenge cookies earned on the first download are reused by the next,
# so a series of files from one site does not look like a series of brand-new visitors (budget.gouv.fr / Imperva
# answered 403 after four fresh-profile visits in a minute, 2026-11-11).
prof = os.path.join(os.path.expanduser("~/.cache/scrape-dl-profiles"), urllib.parse.urlparse(url).netloc.replace(":", "_"))
os.makedirs(prof, exist_ok=True)
try:
    from patchright.sync_api import sync_playwright
    pu = urllib.parse.urlparse(url); origin = f"{pu.scheme}://{pu.netloc}/"
    with sync_playwright() as p:
        # Headless by default (Chrome's own headless mode, no window). SCRAPE_ALLOW_WINDOW=1 opts in to a visible window.
        headed = os.environ.get("SCRAPE_ALLOW_WINDOW") == "1"
        ctx = p.chromium.launch_persistent_context(prof, channel="chrome", headless=not headed,
                                                   **({"no_viewport": True, "args": ["--window-size=1280,900"]} if headed else {}))
        page = ctx.pages[0] if ctx.pages else ctx.new_page()
        res = None
        for attempt in range(3):
            try:
                page.goto(origin, wait_until="domcontentloaded", timeout=60000)
            except Exception:
                pass
            page.wait_for_timeout(4000 + 4000 * attempt)        # let the challenge script run and set its cookies
            try:
                res = page.evaluate(JS, url)
            except Exception as e:
                res = {"status": 0, "ct": str(e)[:80], "b64": ""}
            b = base64.b64decode(res["b64"]) if res.get("b64") else b""
            if res["status"] == 200 and b[:5] == b"%PDF-":
                ctx.close(); finish(b, "real-chrome")
        ctx.close()
        why += f"; chrome: http {res['status']}, content-type {res['ct']}, starts {b[:30]!r}"
except SystemExit:
    raise
except Exception as e:
    why += f"; chrome: {str(e)[:160]}"
print(f"FAIL {why}"); sys.exit(1)
