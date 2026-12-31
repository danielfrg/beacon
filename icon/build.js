/**
 * Entrypoint for building Beacon's 3D animated icon scene in Baku (headless Blender 5.3).
 *
 * Run from the repo root:
 *   ba --session beacon-icon script icon/build.js \
 *      --root "$PWD/icon" --module_paths "$PWD/icon" \
 *      --params "{\"out_dir\":\"$PWD/icon/out\"}"
 */

import { createMaterials } from "./lib/materials.js";
import { buildSquircle } from "./lib/squircle.js";
import { buildLighthouse } from "./lib/lighthouse.js";
import { setupStage } from "./lib/stage.js";

const totalFrames = params?.total_frames ?? 48;
const width = params?.width ?? 1024;
const height = params?.height ?? 1024;
const fps = params?.fps ?? 24;
const outDir = params?.out_dir;

if (!outDir) {
  throw new Error('Pass --params \'{"out_dir":"/abs/path/to/icon/out"}\'');
}

// 1. Start from a clean scene so every build is 100% deterministic
await ba.session.reset({ width, height, fps });

// 2. Build materials, squircle tile, lighthouse + rotating beam, and studio stage
const materials = createMaterials(D);
const tile = await buildSquircle(D, C, bulk, materials);
const lighthouse = buildLighthouse(D, C, bpy, materials, { totalFrames });
const stage = setupStage(D, C, { width, height, fps, totalFrames });

// Set hero frame (frame 6 aims the beam slightly forward-right for an expressive still)
const heroFrame = params?.hero_frame ?? 6;
C.scene.frame_set(heroFrame);
C.view_layer.update();

// 3. Validate scene health, intersections & framing
const validation = await ba.scene.validate({});
if (!validation.ok || validation.error_count > 0) {
  throw new Error(`Scene validation failed: ${JSON.stringify(validation.issues)}`);
}

const overlaps = await ba.scene.overlaps({
  objects: ["IconTile", "BasePlinth", "GalleryDeck", "BeamCone", "LanternCore", "RoofCap"],
  exact: true,
});
if (overlaps.overlap_count > 0) {
  throw new Error(`Unexpected mesh overlaps detected: ${JSON.stringify(overlaps.pairs)}`);
}

const projection = await ba.camera.project({
  objects: ["IconTile", "BasePlinth", "RoofCap", "Finial"],
  exact: true,
});

// 4. Save inspectable .blend (can be opened directly in desktop Blender 5.3)
const blendPath = `${outDir}/lighthouse.blend`;
await ba.session.save({ path: blendPath });

// 5. Render fast 4-angle Workbench contact sheet for geometry/silhouette QA
const sheetPath = `${outDir}/sheet.png`;
const sheet = await ba.render.contact_sheet({
  path: sheetPath,
  preset: "workbench",
  tile_width: 480,
  tile_height: 480,
  views: [
    { label: "Hero 3/4", location: [0.0, -4.4, 2.75], target: [0.0, 0.0, 0.42], lens: 68 },
    { label: "Side", location: [4.2, 0.0, 0.7], target: [0.0, 0.0, 0.55], lens: 65 },
    { label: "Top", location: [0.0, -0.01, 5.0], target: [0.0, 0.0, 0.0], lens: 65 },
    { label: "Lantern", location: [0.9, -1.35, 1.15], target: [0.0, 0.0, 0.96], lens: 65 },
  ],
});

// 6. Render EEVEE hero still
const heroPath = `${outDir}/hero.png`;
const hero = await ba.render.frame({ path: heroPath });

return {
  blendPath,
  sheetPath,
  heroPath,
  heroFrame,
  tileVerts: tile.data.vertices.length,
  lighthouseParts: lighthouse.parts.length,
  camera: stage.camera.name,
  validation,
  overlaps,
  projection,
  heroStats: hero.stats,
  sheetCells: sheet.cells,
};
