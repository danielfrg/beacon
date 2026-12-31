# Beacon 3D Animated Logo Studio

A deterministic, code-driven **Baku** (headless Blender 5.3) studio for building and iterating on Beacon's 3D animated coastal lighthouse logo. Every mesh, material, light, camera, keyframe, and web export is generated from versioned JavaScript modules — no manual `.blend` edits required.

## Brand Palette

Colors pull directly from **Blood** (`blood-lang.org`) and **Beacon** (`web/src/app.css` & `ios/Beacon/Theme.swift`):

- **Blood crimson (`#DC1F3A`)** + crisp off-white (`#F4F5F7`) — lighthouse stripes & roof
- **Beacon gold (`#EDB93E` / `#E5BB56`)** — glowing lantern, rotating beam & spotlight pool
- **Beacon pine green (`#2F5A33` / `#3B7541`)** — mossy summit crown & stylized tiered pine trees
- **Dark architectural slate (`#1A1E24`)** & iron (`#141820`) on carbon (`#080808`) — coastal cliff facets, closed iron door, outward-flared railed gallery deck, mullions, and finial

## Quick Start

From the `beacon/` repository root:

```zsh
./icon/render-loop.sh    # Full coastal mountain lighthouse: .blend, hero.png, loop.mp4, beacon-lighthouse.glb
./icon/render-icons.sh   # Option #1 Lantern Head Close-Up: midnight-blue 1024px iOS icon + favicons
                         # Pass --install-ios to copy directly into ios/Beacon/Assets.xcassets/AppIcon.appiconset/
```

This builds the full scene from scratch, verifies the animated `.glb`, renders the 48-frame looping MP4, and shuts down the Baku daemon cleanly:

- `icon/out/lighthouse.blend` — open in desktop Blender 5.3 (`open -a Blender icon/out/lighthouse.blend`)
- `icon/out/sheet.png` — 4-angle `workbench` contact sheet (Hero 3/4, Side, Top, Lantern & Rail)
- `icon/out/hero.png` — 1024×1024 EEVEE still render
- `icon/out/loop.mp4` — 2-second (48 frames @ 24 fps) seamless looping web video on `#080808`
- `icon/out/beacon-lighthouse.glb` — lightweight animated glTF 2.0 model for `<model-viewer>` / Three.js

Fast still + `.glb` iteration without rendering all 48 video frames:

```zsh
ba --session beacon-icon script icon/build.js \
  --root "$PWD/icon" --module_paths "$PWD/icon" \
  --params "{\"out_dir\":\"$PWD/icon/out\"}"
ba --session beacon-icon session.shutdown
```

Run the pure Node unit tests (zero Blender startup):

```zsh
node --test icon/lib/*.test.mjs
```

## Interactive Beacon Icon Studio (`icon/demo/`)

A standalone static **Vite + Svelte 5 + Three.js** Icon Studio lives in `icon/demo/`. It loads `icon/out/beacon-lighthouse.glb` and lets you art-direct and export icons directly from the browser:

- **Presets:** `Moonlit Carbon`, `Midnight Icon`, `Daylight Sand`
- **Frame & Backdrop:** `Squircle`, `1:1 Icon`, or `Full Canvas` with custom background swatches
- **Lighting & Bloom:** Live sliders for the top "Moon" directional light (azimuth, elevation, intensity, color), rim & ambient fill, `UnrealBloomPass` (strength, radius, threshold), exposure, lantern/beam/doorway glow, and exact `0°–360°` beam angle scrubbing
- **One-Click Exports:**
  - **Export Icon Pack (`.zip`)** — bundles `ios/icon-1024.png`, `ios/preview-180.png`, `macos/icon-squircle-1024.png`, `web/favicon.ico` (16/32/48 multi-size), `web/favicon-16.png`, `web/favicon-32.png`, `web/apple-touch-icon.png`, `web/icon-192.png`, `web/icon-512.png`, and `preset.json`
  - **Squircle PNG** / **iOS 1024 PNG** / **Copy Preset JSON**

```zsh
cd icon/demo
pnpm install
pnpm dev      # live Icon Studio (syncs ../out/beacon-lighthouse.glb automatically)
pnpm build    # builds static site to icon/demo/dist/
```

## Using the Outputs on Beacon's Website

1. **Zero-JS looping `<video>` (lightest, exact Blender lighting & bloom):**
   ```html
   <video src="/beacon-logo.mp4" autoplay loop muted playsinline width="360" height="360"></video>
   ```
2. **Interactive 3D `.glb` (`<model-viewer>` or Three.js):**
   ```html
   <model-viewer
     src="/beacon-lighthouse.glb"
     autoplay
     camera-controls
     disable-zoom
     tone-mapping="aces"
     exposure="1.1"
   ></model-viewer>
   ```
   *(In Three.js, set `beam.material.blending = THREE.AdditiveBlending; beam.material.depthWrite = false;` on `BeamCone` for pure additive light blending.)*

## Module Map

| File | Responsibility |
| --- | --- |
| `lib/curves.js` | Pure deterministic timing helpers (`clamp01`, `smoothstep`, `lift`, `wave`, `loopAngle`, `loopPulse`). |
| `lib/materials.js` | Blood + Beacon PBR materials, EEVEE `VIEW_LAYER` `lantern_pulse` shader attribute, additive beam shader, and `prepareMaterialsForGltf(D)` for clean `.glb` export. |
| `lib/mountain.js` | Deterministic faceted coastal mountain island (`bulk.mesh_upload` with slope-based rock/moss `material_indices`), `sampleMountainZ(x, y)`, 4 tiered pines, and 3 rocky boulders. |
| `lib/lighthouse.js` | Procedural lighthouse with outward-flared iron gallery, 8-post handrail (`GalleryRail`), tilted framed doorway + warm `DoorGlow`, Blood-crimson stripes, and 360° rotating `BeamRig`. |
| `lib/stage.js` | Shared `HERO_CAM`, EEVEE settings, AgX, carbon `#080808` studio world, 3-point lighting, and Blender 5.3 compositor bloom. |
| `build.js` | Reproducible entrypoint: builds scene, enforces validation/overlaps/framing, saves `.blend`, renders `sheet.png` + `hero.png`, and exports animated `beacon-lighthouse.glb` via snapshot. |
| `render-loop.sh` | Runs `build.js`, validates the `.glb` binary/animation, renders frames `1..48` into `out/loop.mp4`, and cleans up the Baku session on `EXIT`/`INT`/`TERM`. |
