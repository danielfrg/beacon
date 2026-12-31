#!/usr/bin/env bash
set -euo pipefail

# Render Beacon's Option #1 ("Lantern Head Close-Up") dark blue-bg iOS & Web icon set from Baku:
#   icon/out/icons/ios/      -> icon.png (1024x1024)
#   icon/out/icons/web/      -> favicon.ico (16/32/48), favicon-{16,32,48}.png, apple-touch-icon.png, icon-{192,512}.png
#
# Usage:
#   ./icon/render-icons.sh
#   ./icon/render-icons.sh --install-ios   # also copies icon.png into ios/Beacon/Assets.xcassets/AppIcon.appiconset/

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$SCRIPT_DIR/out/icons"
IOS_DIR="$OUT_DIR/ios"
WEB_DIR="$OUT_DIR/web"
SESSION="beacon-icons"
INSTALL_IOS=0

for arg in "$@"; do
  case "$arg" in
    --install-ios) INSTALL_IOS=1 ;;
    *) echo "Unknown flag: $arg" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUT_DIR" "$IOS_DIR" "$WEB_DIR"

cleanup() {
  ba --session "$SESSION" session.shutdown >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

PARAMS_JSON="$(node -e 'process.stdout.write(JSON.stringify({ out_dir: process.argv[1], size: 1024, samples: 32 }))' "$OUT_DIR")"

echo "1/3 Rendering 1024x1024 Lantern Head icon (midnight blue bg) in Baku..."
ba --session "$SESSION" script "$SCRIPT_DIR/build-app-icons.js" \
  --root "$SCRIPT_DIR" \
  --module_paths "$SCRIPT_DIR" \
  --params "$PARAMS_JSON"

echo "2/3 Generating iOS and Web favicons..."
cp "$OUT_DIR/icon.png" "$IOS_DIR/icon.png"

resize_png() {
  local src="$1" dst="$2" px="$3"
  ffmpeg -v error -y -i "$src" -vf "scale=${px}:${px}:flags=lanczos" "$dst"
}

resize_png "$OUT_DIR/icon.png" "$WEB_DIR/favicon-16.png"       16
resize_png "$OUT_DIR/icon.png" "$WEB_DIR/favicon-32.png"       32
resize_png "$OUT_DIR/icon.png" "$WEB_DIR/favicon-48.png"       48
resize_png "$OUT_DIR/icon.png" "$WEB_DIR/apple-touch-icon.png" 180
resize_png "$OUT_DIR/icon.png" "$WEB_DIR/icon-192.png"         192
resize_png "$OUT_DIR/icon.png" "$WEB_DIR/icon-512.png"         512

node --input-type=module -e '
import fs from "node:fs";
import { buildIco } from "./icon/demo/src/lib/pack.ts";
const dir = process.argv[1];
const ico = buildIco([
  { size: 16, png: fs.readFileSync(`${dir}/favicon-16.png`) },
  { size: 32, png: fs.readFileSync(`${dir}/favicon-32.png`) },
  { size: 48, png: fs.readFileSync(`${dir}/favicon-48.png`) },
]);
fs.writeFileSync(`${dir}/favicon.ico`, ico);
' "$WEB_DIR"

if [ "$INSTALL_IOS" -eq 1 ]; then
  echo "3/3 Installing icon.png into ios/Beacon/Assets.xcassets/AppIcon.appiconset/..."
  cp "$IOS_DIR/icon.png" "$REPO_ROOT/ios/Beacon/Assets.xcassets/AppIcon.appiconset/icon.png"
else
  echo "3/3 Skipped iOS xcassets install (pass --install-ios to copy into ios/Beacon/Assets.xcassets/AppIcon.appiconset/)."
fi

echo "Done! Outputs in $OUT_DIR:"
echo "  - $IOS_DIR/icon.png (1024x1024)"
echo "  - $WEB_DIR/favicon.ico, favicon-{16,32,48}.png, apple-touch-icon.png, icon-{192,512}.png"
