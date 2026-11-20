#!/usr/bin/env python3
"""check.py <file> [http_status] -> exit 0 if the file is real page content, 1 if blocked/thin.
Prints one reason line. Shape rule, not only phrases: a block page is short AND (bad status or wall marker)."""
import re, sys
path = sys.argv[1]
status = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2].isdigit() else 0
try:
    raw = open(path, encoding="utf-8", errors="ignore").read()
except OSError:
    print("no file"); sys.exit(1)
t = re.sub(r"!\[[^\]]*\]\([^)]*\)", " ", raw)            # images, incl. base64 data URIs
t = re.sub(r"<Base64-Image-Removed>|data:[\w/+.-]+;base64,[A-Za-z0-9+/=]+", " ", t)
t = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", t)           # links -> their text
t = re.sub(r"<[^>]+>", " ", t)
t = re.sub(r"https?://\S+", " ", t)
vis = " ".join(t.split())
n = len(vis)
WALL = re.compile(
    r"performing security verification|just a moment\.\.\.|verify(ing)? (that )?you are (a )?human|"
    r"confirm you.?re not a (bot|robot)|enable javascript and cookies to continue|humans only|"
    r"blocked by network security|unusual activity from your computer network|additional verification required|"
    r"are you a robot|access (to this page has been )?denied|you have been blocked|you.?ve been blocked|"
    r"pardon our interruption|press (&|and) hold|request unsuccessful\. incapsula|captcha-delivery\.com|"
    r"px-captcha|checking (if the site connection is secure|your browser)|attention required|"
    r"please (complete|solve) the (captcha|security check)|bot detection|sign in to continue|log in to continue|"
    r"why (have i|did this happen|was i) (been )?blocked|error 1020|ray id", re.I)
hit = WALL.search(vis)
if n < 600:
    print(f"thin: {n} visible chars"); sys.exit(1)
if status in (401, 403, 407, 429, 503) and n < 4000:
    print(f"blocked: HTTP {status} with {n} visible chars"); sys.exit(1)
if hit and n < 4000:
    print(f"blocked: wall marker '{hit.group(0)[:40]}' in a {n}-char page"); sys.exit(1)
print(f"ok: {n} visible chars"); sys.exit(0)
