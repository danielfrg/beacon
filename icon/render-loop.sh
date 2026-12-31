#!/usr/bin/env bash
set -euo pipefail

# Build the deterministic Beacon 3D coastal lighthouse logo, export animated GLB,
# and render a seamless 48-frame looping MP4.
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

rm -f "$OUT_DIR/beacon-lighthouse.glb"
PARAMS_JSON="$(node -e 'process.stdout.write(JSON.stringify({ out_dir: process.argv[1] }))' "$OUT_DIR")"

echo "1/3 Building mountain lighthouse, .blend, workbench sheet, hero still, and animated GLB..."
ba --session "$SESSION" script "$SCRIPT_DIR/build.js" \
  --root "$SCRIPT_DIR" \
  --module_paths "$SCRIPT_DIR" \
  --params "$PARAMS_JSON"

echo "2/3 Verifying animated glTF 2.0 binary ($OUT_DIR/beacon-lighthouse.glb)..."
if [ -d "$SCRIPT_DIR/demo" ]; then
  mkdir -p "$SCRIPT_DIR/demo/public"
  cp "$OUT_DIR/beacon-lighthouse.glb" "$SCRIPT_DIR/demo/public/beacon-lighthouse.glb"
fi
node -e '
const fs = require("fs");
const p = process.argv[1];
const buf = fs.readFileSync(p);
if (buf.length < 20 || buf.readUInt32LE(0) !== 0x46546c67) {
  throw new Error("Invalid GLB header in " + p);
}
if (buf.length > 512 * 1024) {
  throw new Error("GLB exceeds 512 KB budget: " + buf.length + " bytes");
}
const jsonLen = buf.readUInt32LE(12);
const gltf = JSON.parse(buf.slice(20, 20 + jsonLen).toString("utf8"));
const names = (gltf.nodes || []).map((n) => n.name);
if (names.includes("HeroCam")) throw new Error("Studio HeroCam leaked into GLB");
if (!gltf.animations || gltf.animations.length < 1) throw new Error("Missing animation in GLB");
const anim = gltf.animations[0];
const input = gltf.accessors[anim.samplers[0].input];
if (input.count !== 49 || Math.abs(input.max[0] - 2.0) > 1e-4) {
  throw new Error("Expected 49 keys / 2.0s seamless GLB loop, got " + input.count + " keys / " + input.max[0] + "s");
}
console.log(`GLB OK: ${(buf.length / 1024).toFixed(1)} KB, ${(gltf.meshes || []).length} meshes, ${(gltf.materials || []).length} materials, ${gltf.animations.length} animation (${input.count} keys, ${input.max[0]}s)`);
' "$OUT_DIR/beacon-lighthouse.glb"

echo "3/3 Rendering 48-frame seamless loop (24 fps, 720x720) -> $OUT_DIR/loop.mp4..."
ba --session "$SESSION" render.sequence \
  --out_dir "$FRAMES_DIR" \
  --frame_start 1 \
  --frame_end 48 \
  --width 720 \
  --height 720 \
  --encode_mp4 "$OUT_DIR/loop.mp4"

echo "Done! Outputs in $OUT_DIR:"
echo "  - $OUT_DIR/lighthouse.blend       (open in desktop Blender 5.3)"
echo "  - $OUT_DIR/sheet.png              (4-angle workbench QA sheet)"
echo "  - $OUT_DIR/hero.png               (1024x1024 EEVEE still)"
echo "  - $OUT_DIR/loop.mp4               (2s seamless 24fps web video)"
echo "  - $OUT_DIR/beacon-lighthouse.glb  (animated glTF 2.0 for web 3D)"
