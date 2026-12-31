#!/usr/bin/env bash
set -euo pipefail

# Render Beacon Option #1 ("Lantern Head Close-Up") iOS & Web icon set from Baku:
#   icon/out/icons/ios/      -> icon-dark.png, icon-light.png (1024x1024), preview-{dark,light}-180.png
#   icon/out/icons/web/      -> favicon.ico (16/32/48), favicon-16.png, favicon-32.png, apple-touch-icon.png, icon-192.png, icon-512.png
#
# Usage:
#   ./icon/render-icons.sh
#   ./icon/render-icons.sh --install-ios   # also copies rendered icons into ios/Beacon/Assets.xcassets/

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

echo "1/3 Rendering 1024x1024 Dark & Light Lantern Head icons in Baku..."
ba --session "$SESSION" script "$SCRIPT_DIR/build-app-icons.js" \
  --root "$SCRIPT_DIR" \
  --module_paths "$SCRIPT_DIR" \
  --params "$PARAMS_JSON"

echo "2/3 Generating iOS previews and Web favicons..."
cp "$OUT_DIR/icon-dark.png" "$IOS_DIR/icon-dark.png"
cp "$OUT_DIR/icon-light.png" "$IOS_DIR/icon-light.png"

resize_png() {
  local src="$1" dst="$2" px="$3"
  ffmpeg -v error -y -i "$src" -vf "scale=${px}:${px}:flags=lanczos" "$dst"
}

resize_png "$OUT_DIR/icon-dark.png"  "$IOS_DIR/preview-dark-180.png"  180
resize_png "$OUT_DIR/icon-light.png" "$IOS_DIR/preview-light-180.png" 180

resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/favicon-16.png"       16
resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/favicon-32.png"       32
resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/favicon-48.png"       48
resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/apple-touch-icon.png" 180
resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/icon-192.png"         192
resize_png "$OUT_DIR/icon-dark.png" "$WEB_DIR/icon-512.png"         512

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
  echo "3/3 Installing icons into ios/Beacon/Assets.xcassets/..."
  ASSETS="$REPO_ROOT/ios/Beacon/Assets.xcassets"
  cp "$IOS_DIR/icon-dark.png"  "$ASSETS/AppIcon.appiconset/icon-dark.png"
  cp "$IOS_DIR/icon-light.png" "$ASSETS/AppIcon.appiconset/icon-light.png"
  cp "$IOS_DIR/icon-dark.png"  "$ASSETS/AppIconDark.appiconset/icon.png"
  cp "$IOS_DIR/icon-light.png" "$ASSETS/AppIconLight.appiconset/icon.png"
  cp "$IOS_DIR/preview-dark-180.png"  "$ASSETS/IconDark.imageset/preview.png"
  cp "$IOS_DIR/preview-light-180.png" "$ASSETS/IconLight.imageset/preview.png"
  cp "$IOS_DIR/preview-dark-180.png"  "$ASSETS/IconAuto.imageset/preview.png"
else
  echo "3/3 Skipped iOS xcassets install (pass --install-ios to copy into ios/Beacon/Assets.xcassets/)."
fi

echo "Done! Outputs in $OUT_DIR:"
echo "  - $OUT_DIR/sheet.png"
echo "  - $IOS_DIR/icon-dark.png, icon-light.png, preview-{dark,light}-180.png"
echo "  - $WEB_DIR/favicon.ico, favicon-{16,32,48}.png, apple-touch-icon.png, icon-{192,512}.png"
