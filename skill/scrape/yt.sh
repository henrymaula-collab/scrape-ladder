#!/bin/bash
# yt.sh <youtube-url|video-id> <out.txt>
# YouTube transcript as text with a [mm:ss] marker about once a minute. yt-dlp and headless youtube.com
# were bot-blocked from the reference machine (verified 2026-09-24), so this goes through youtubetotranscript.com:
# Cloudflare-walled and rendered async, hence scrapling stealth + solve_cloudflare + waiting for the
# transcript element itself (a fixed wait worked once and failed the next run).
# Try plain `yt-dlp --skip-download --write-auto-subs` first on your own machine; it may not be blocked there.
set -u
SC="${SCRAPLING_BIN:-$(command -v scrapling || echo "$HOME/.local/bin/scrapling")}"
ID=$(python3 -c 'import re,sys; s=sys.argv[1]; m=re.search(r"(?:v=|youtu\.be/|shorts/|embed/)([\w-]{11})", s); print(m.group(1) if m else s)' "$1")
OUT="$2"
RAW="$(mktemp -d)/page.html"
URL="https://youtubetotranscript.com/transcript?v=$ID"

"$SC" extract fetch "$URL" "$RAW" --solve-cloudflare \
  --wait-selector "#transcript .transcript-segment" --wait 2000 --timeout 150000 >/dev/null 2>&1

python3 - "$RAW" "$OUT" "$ID" "$URL" <<'EOF'
import html, re, sys, datetime
raw, out, vid, via = sys.argv[1:5]
try:
    h = open(raw, encoding="utf-8", errors="ignore").read()
except FileNotFoundError:
    sys.exit(f"FAIL {vid}: fetch produced no page")
segs = re.findall(r'<span data-start="([\d.]+)"[^>]*class="transcript-segment[^"]*"[^>]*>(.*?)</span>', h, re.S)
if len(segs) < 20:
    sys.exit(f"FAIL {vid}: {len(segs)} segments (no captions, or the site changed layout). Raw page: {raw}")
m = re.search(r"<title>(.*?)</title>", h, re.S)
title = re.sub(r"^Transcript of | - YouTubeToTranscript\.com$", "", html.unescape(m.group(1)).strip()) if m else ""
lines, cur, mark = [], [], -60.0
for start, text in segs:
    t = float(start)
    if t - mark >= 60:
        if cur: lines.append(" ".join(cur))
        cur, mark = [f"[{int(t)//60:02d}:{int(t)%60:02d}]"], t
    cur.append(" ".join(html.unescape(re.sub(r"<[^>]+>", "", text)).split()))
lines.append(" ".join(cur))
with open(out, "w") as f:
    f.write(f"SOURCE: https://www.youtube.com/watch?v={vid}\nTITLE: {title}\nVIA: {via} ({datetime.datetime.now(datetime.timezone.utc):%Y-%m-%dT%H:%MZ})\n\n")
    f.write("\n\n".join(lines) + "\n")
words = sum(len(l.split()) for l in lines)
print(f"OK   {vid} -> {out} ({len(segs)} segments, {words} words): {title}")
EOF
