#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "usage: render-check.sh <page.html> <out-dir>" >&2
  exit 1
fi

page="$(realpath "$1")"
out="$2"
mkdir -p "$out"

chrome=""
for c in google-chrome google-chrome-stable chromium chromium-browser; do
  if command -v "$c" >/dev/null 2>&1; then
    chrome="$c"
    break
  fi
done

if [ -z "$chrome" ]; then
  echo "no chrome or chromium found; open the page by hand and look at it in light and dark" >&2
  exit 2
fi

"$chrome" --headless=new --hide-scrollbars --window-size=1280,14000 --screenshot="$out/light.png" "file://$page" 2>/dev/null
"$chrome" --headless=new --hide-scrollbars --force-dark-mode --blink-settings=preferredColorScheme=0 --window-size=1280,14000 --screenshot="$out/dark.png" "file://$page" 2>/dev/null
"$chrome" --headless=new --hide-scrollbars --window-size=600,14000 --screenshot="$out/narrow.png" "file://$page" 2>/dev/null

python3 - "$out" <<'PY'
import sys
from PIL import Image
out = sys.argv[1]
for name in ("light", "dark", "narrow"):
    im = Image.open(f"{out}/{name}.png").convert("RGB")
    w, h = im.size
    bg = im.getpixel((2, h - 2))
    last = 0
    for y in range(h - 1, 0, -10):
        if any(abs(sum(im.getpixel((x, y))) - sum(bg)) > 30 for x in range(0, w, 8)):
            last = y
            break
    if last > h - 60:
        print(f"WARN {name}: content may be cut off at {h}px; raise --window-size height")
    parts = 0
    for i, y in enumerate(range(0, last + 40, 2200)):
        im.crop((0, y, w, min(y + 2200, last + 40))).save(f"{out}/{name}-{i}.png")
        parts += 1
    print(f"{name}: {parts} slices, content height {last}px")
PY

echo "--- text checks"
echo "em dashes: $(grep -cP '\x{2014}' "$page" || true)"
{ grep -oE '(src|href)="https?://[^"]+\.(css|js|woff2?|png|jpg|svg)"' "$page" || true; } | sed 's/^/external asset: /'
{ grep -oE '<script[^>]*src=' "$page" || true; } | sed 's/^/external script: /'
echo "slices in $out; Read each one and look for overflow, clipped code, collisions, unreadable dark-mode colors"
