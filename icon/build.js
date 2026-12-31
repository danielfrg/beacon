/**
 * Entrypoint for building Beacon's 3D animated logo scene in Baku (headless Blender 5.3).
 * Produces:
 *   - out/lighthouse.blend         (inspectable desktop Blender 5.3 scene)
 *   - out/sheet.png                (4-angle workbench QA sheet)
 *   - out/hero.png                 (1024x1024 EEVEE hero still)
 *   - out/beacon-lighthouse.glb    (animated binary glTF 2.0 for <model-viewer> / Three.js)
 *
 * Run from the repo root:
 *   ba --session beacon-icon script icon/build.js \
 *      --root "$PWD/icon" --module_paths "$PWD/icon" \
 *      --params "{\"out_dir\":\"$PWD/icon/out\"}"
 */

import { createMaterials, prepareMaterialsForGltf } from "./lib/materials.js";
import { buildMountain } from "./lib/mountain.js";
import { buildLighthouse } from "./lib/lighthouse.js";
import { HERO_CAM, setupStage } from "./lib/stage.js";

const totalFrames = params?.total_frames ?? 48;
const width = params?.width ?? 1024;
const height = params?.height ?? 1024;
const fps = params?.fps ?? 24;
const outDir = params?.out_dir;

if (!outDir) {
  throw new Error('Pass --params \'{"out_dir":"/abs/path/to/icon/out"}\'');
}

function selectTree(ob) {
  if (!ob) return;
  ob.select_set(true);
  for (const child of Array.from(ob.children)) {
    selectTree(child);
  }
}

// 1. Start from a clean scene so every build is 100% deterministic
await ba.session.reset({ width, height, fps });

// 2. Build materials, sculpted mountain island, upgraded lighthouse, and studio stage
const materials = createMaterials(D);
const mountain = await buildMountain(D, C, bpy, bulk, materials);
const lighthouse = buildLighthouse(D, C, bpy, materials, { totalFrames });
const stage = setupStage(D, C, { width, height, fps, totalFrames });

// Set hero frame (frame 7 aims the golden beam forward-right across the pines and cliff)
const heroFrame = params?.hero_frame ?? 7;
C.scene.frame_set(heroFrame);
C.view_layer.update();

// 3. Validate scene health, intersections & framing
const validation = await ba.scene.validate({});
if (!validation.ok || validation.error_count > 0) {
  throw new Error(`Scene validation failed: ${JSON.stringify(validation.issues)}`);
}

const overlaps = await ba.scene.overlaps({
  objects: ["MountainIsland", "BasePlinth", "GalleryDeck", "GalleryRail", "BeamCone", "LanternCore", "RoofCap"],
  exact: true,
});
if (overlaps.overlap_count > 0) {
  throw new Error(`Unexpected mesh overlaps detected: ${JSON.stringify(overlaps.pairs)}`);
}

const projection = await ba.camera.project({
  objects: ["MountainIsland", "BasePlinth", "RoofCap", "Finial"],
  exact: true,
});
for (const entry of projection.objects ?? []) {
  if (!entry.in_frame || (entry.cropped && entry.cropped.length > 0)) {
    throw new Error(`Object out of frame or cropped: ${JSON.stringify(entry)}`);
  }
}

// 4. Save inspectable .blend (preserves full EEVEE animated shaders & 1..48 range)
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
    { label: "Hero 3/4", location: HERO_CAM.location, target: HERO_CAM.target, lens: HERO_CAM.lens },
    { label: "Side", location: [4.8, 0.0, 0.35], target: [0.0, 0.0, 0.2], lens: 62 },
    { label: "Top", location: [0.0, -0.01, 5.4], target: [0.0, 0.0, 0.0], lens: 62 },
    { label: "Lantern & Rail", location: [0.95, -1.35, 1.18], target: [0.0, 0.0, 0.95], lens: 65 },
  ],
});

// 6. Render EEVEE hero still
const heroPath = `${outDir}/hero.png`;
const hero = await ba.render.frame({ path: heroPath });

// Capture summary counts before snapshot.restore invalidates pre-restore RNA references
const mountainVerts = mountain.island.data.vertices.length;
const pinesCount = mountain.pines.length;
const bouldersCount = mountain.boulders.length;
const lighthouseParts = lighthouse.parts.length;
const cameraName = stage.camera.name;

// 7. Export animated glTF 2.0 (.glb) using a snapshot so EEVEE materials stay untouched for render.sequence
const glbPath = `${outDir}/beacon-lighthouse.glb`;
await ba.snapshot.save({ name: "eevee_ready" });

prepareMaterialsForGltf(D);
C.scene.frame_start = 1;
C.scene.frame_end = totalFrames + 1; // 49 keys (0.0s .. 2.000s) for exact glTF LoopRepeat wrap
C.scene.frame_set(1);
bpy.ops.object.select_all({ action: "DESELECT" });
selectTree(D.objects.get("MountainRoot"));
selectTree(D.objects.get("LighthouseRoot"));
C.view_layer.objects.active = D.objects.get("MountainRoot");

await bpy.ops.export_scene.gltf({
  filepath: glbPath,
  export_format: "GLB",
  use_selection: true,
  use_active_collection: false,
  use_visible: false,
  use_renderable: false,
  export_cameras: false,
  export_lights: false,
  export_apply: true,
  export_normals: true,
  export_texcoords: true,
  export_tangents: false,
  export_yup: true,
  export_animations: true,
  export_animation_mode: "ACTIONS",
  export_frame_range: true,
  export_frame_step: 1,
  export_force_sampling: true,
  export_anim_slide_to_zero: true,
  export_optimize_animation_size: false,
  export_materials: "EXPORT",
  export_image_format: "NONE",
  export_extras: true,
});

// Restore live EEVEE scene cleanly so subsequent `ba render.sequence` renders frames 1..48 with EEVEE shaders
await ba.snapshot.restore({ name: "eevee_ready" });

return {
  blendPath,
  sheetPath,
  heroPath,
  glbPath,
  heroFrame,
  mountainVerts,
  pines: pinesCount,
  boulders: bouldersCount,
  lighthouseParts,
  camera: cameraName,
  validation,
  overlaps,
  projection,
  heroStats: hero.stats,
  sheetCells: sheet.cells,
};
