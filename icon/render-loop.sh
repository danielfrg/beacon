#!/usr/bin/env bash
set -euo pipefail

# Build the deterministic Beacon 3D icon scene and render a seamless 48-frame looping MP4.
# Usage (from repo root or anywhere): ./icon/render-loop.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$SCRIPT_DIR/out"
FRAMES_DIR="$OUT_DIR/frames"
SESSION="beacon-icon"

mkdir -p "$OUT_DIR" "$FRAMES_DIR"

cleanup() {
  ba --session "$SESSION" session.shutdown >/dev/null 2>&1 || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "1/2 Building scene, .blend, workbench sheet, and hero still..."
ba --session "$SESSION" script "$SCRIPT_DIR/build.js" \
  --root "$SCRIPT_DIR" \
  --module_paths "$SCRIPT_DIR" \
  --params "{\"out_dir\":\"$OUT_DIR\"}"

echo "2/2 Rendering 48-frame seamless loop (24 fps, 720x720) -> $OUT_DIR/loop.mp4..."
ba --session "$SESSION" render.sequence \
  --out_dir "$FRAMES_DIR" \
  --frame_start 1 \
  --frame_end 48 \
  --width 720 \
  --height 720 \
  --encode_mp4 "$OUT_DIR/loop.mp4"

echo "Done! Outputs in $OUT_DIR:"
echo "  - $OUT_DIR/lighthouse.blend  (open in desktop Blender 5.3)"
echo "  - $OUT_DIR/sheet.png         (4-angle workbench QA sheet)"
echo "  - $OUT_DIR/hero.png          (1024x1024 EEVEE still)"
echo "  - $OUT_DIR/loop.mp4          (2s seamless 24fps animation)"
