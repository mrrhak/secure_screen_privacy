#!/usr/bin/env bash
# Renders the pub.dev images in this folder to ../../doc/screenshots/.
#
#   ./render.sh               all five images
#   ./render.sh 03_app_switcher   just one (name without .html)
#
# Needs Google Chrome or Chromium. Set CHROME to its path if it isn't found.
set -euo pipefail
cd "$(dirname "$0")"
out="$(cd ../../doc/screenshots && pwd)"

chrome="${CHROME:-}"
if [[ -z "$chrome" ]]; then
  for c in "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
           google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$c" >/dev/null 2>&1; then chrome="$c"; break; fi
  done
fi
[[ -n "$chrome" ]] || { echo "Chrome not found: set CHROME=/path/to/chrome" >&2; exit 1; }

render() {
  local name="$1" w=1600 h=1000
  [[ "$name" == 01_cover ]] && w=800 h=800
  "$chrome" --headless=new --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=1 --allow-file-access-from-files \
    --virtual-time-budget=1500 --window-size="$w,$h" \
    --screenshot="$out/$name.png" "file://$PWD/$name.html" 2>/dev/null
  echo "$name.png  ${w}x${h}  $(du -k "$out/$name.png" | cut -f1) KB"
}

if [[ $# -gt 0 ]]; then
  for n in "$@"; do render "${n%.html}"; done
else
  for f in 0*.html; do render "${f%.html}"; done
fi
