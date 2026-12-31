# Beacon 3D Animated Icon Studio

A deterministic, code-driven **Baku** (headless Blender 5.3) studio for building and iterating on Beacon's 3D animated lighthouse app icon. Every mesh, material, light, camera, and animation keyframe is generated from versioned JavaScript modules — no manual `.blend` edits required.

## Quick Start

From the `beacon/` repository root:

```zsh
./icon/render-loop.sh
```

This starts a `beacon-icon` Baku session, builds the scene from scratch, writes all outputs into `icon/out/` (gitignored), renders a 48-frame seamless looping MP4, and shuts down the Baku daemon cleanly:

- `icon/out/lighthouse.blend` — inspectable directly in desktop Blender 5.3 (`open -a Blender icon/out/lighthouse.blend`)
- `icon/out/sheet.png` — 4-angle `workbench` contact sheet (Hero 3/4, Side, Top, Lantern close-up) for fast geometry checks
- `icon/out/hero.png` — 1024×1024 EEVEE still render
- `icon/out/loop.mp4` — 2-second (48 frames @ 24 fps) seamless 360° looping animation

To run only the pure JavaScript math unit tests (without launching Blender):

```zsh
node --test icon/lib/*.test.mjs
```

## How It Works (File-by-File)

| File | Responsibility |
| --- | --- |
| `lib/curves.js` | Pure math timing helpers (`clamp01`, `smoothstep`, `lift`, `wave`, `loopAngle`, `loopPulse`). Zero Blender imports so they run identically in Node tests and Baku Psychoscript. |
| `lib/materials.js` | Beacon dark-theme PBR materials (`IconTile`, navy trim, coral-red & white tower stripes, glowing amber lantern, soft translucent beam). Uses Blender 5.3 `ShaderNodeAttribute` (`VIEW_LAYER`) to read `C.scene['lantern_pulse']` so EEVEE compiles shaders once. |
| `lib/squircle.js` | Procedural 3D superellipse (`|x|^4.5 + |y|^4.5 = r^4.5`) icon tile with quarter-circle pillow bevels, uploaded via Baku's `bulk.mesh_upload`. Top face sits at exactly `z = 0`. |
| `lib/lighthouse.js` | Procedural lighthouse blockout (base plinth, 5 flush tapered red/white frustum bands, doorway, gallery deck, lantern + 4 mullions, conical roof, finial) and the rotating `BeamRig` (`SpotLight` + soft `BeamCone`). |
| `lib/stage.js` | EEVEE render settings, AgX color management, pure black showcase backdrop, 3-point studio area lighting, elevated 3/4 `HeroCam`, and Blender 5.3 compositor bloom (`CompositorNodeGlare`). |
| `build.js` | Reproducible entrypoint: resets the scene, builds all parts, validates framing/health, saves `out/lighthouse.blend`, and renders `out/sheet.png` + `out/hero.png`. |
| `render-loop.sh` | Runs `build.js`, renders frames `1..48` + encodes `out/loop.mp4`, and shuts down the Baku session on exit. |

## Key Baku & Blender 5.3 Concepts Used Here

1. **Seamless loops without stutter:** `BeamRig` is keyframed at frame `1` (`0 rad`) and frame `49` (`2π rad`) with `LINEAR` interpolation, and we render frames `1..48`. Frame `48` lands at `(47/48) × 2π`, so wrapping back to frame `1` advances by one exact step.
2. **Fast EEVEE animation:** Keying a shader socket directly forces EEVEE to recompile shaders per frame. Instead, `lighthouse.js` keys a float custom property `C.scene['lantern_pulse']` (initialized to `0.5` so Blender stores it as a `FLOAT`, not an `INT`) and `materials.js` reads it with a `ShaderNodeAttribute` (`VIEW_LAYER`).
3. **Blender 5.3 bloom:** EEVEE bloom lives in the scene's `compositing_node_group` via `CompositorNodeGlare` with `Type = 'Bloom'`.
4. **Fast visual QA before full renders:** `build.js` renders a 4-angle `workbench` contact sheet (`out/sheet.png`) in under a second so geometry, proportions, and contact seams are obvious before spending time on full renders.
