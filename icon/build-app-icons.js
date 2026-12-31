/**
 * Render Option #1 ("The Lantern Head Close-Up") iOS & Favicon source icons
 * in both Dark (#131A29) and Light (#ECE3DA) themes using Baku (Blender 5.3 EEVEE).
 *
 * Run via: ./icon/render-icons.sh
 */

import { Vector } from "mathutils";
import { createMaterials, hexToLinearRGBA } from "./lib/materials.js";
import { buildLighthouse } from "./lib/lighthouse.js";

const outDir = params?.out_dir;
const size = params?.size ?? 1024;
const samples = params?.samples ?? 32;
const heroFrame = params?.hero_frame ?? 11; // beam sweeping cleanly to the right

if (!outDir) {
  throw new Error('Pass --params \'{"out_dir":"/abs/path/to/icon/out/icons"}\'');
}

export const LANTERN_ICON_CAM = {
  location: [0.06, -1.92, 1.1],
  target: [0.02, 0.0, 0.91],
  lens: 70,
};

function aim(ob, target) {
  const dir = Vector(target).sub(ob.location);
  ob.rotation_euler = dir.to_track_quat("-Z", "Y").to_euler();
}

function addArea(name, location, target, energy, color, sizeX, sizeY = sizeX) {
  const d = D.lights.new(`${name}Data`, "AREA");
  d.energy = energy;
  d.color = color;
  d.shape = "RECTANGLE";
  d.size = sizeX;
  d.size_y = sizeY;
  const ob = D.objects.new(name, d);
  ob.location = location;
  aim(ob, target);
  C.scene.collection.objects.link(ob);
  return ob;
}

function setupWorld(ambientHex, ambientStrength, camHex, camStrength) {
  const world = D.worlds.new("IconWorld");
  world.use_nodes = true;
  const nt = world.node_tree;
  nt.nodes.clear();
  const out = nt.nodes.new("ShaderNodeOutputWorld");
  const mix = nt.nodes.new("ShaderNodeMixShader");
  const lp = nt.nodes.new("ShaderNodeLightPath");

  const bgAmb = nt.nodes.new("ShaderNodeBackground");
  bgAmb.inputs.get("Color").default_value = hexToLinearRGBA(ambientHex);
  bgAmb.inputs.get("Strength").default_value = ambientStrength;

  const bgCam = nt.nodes.new("ShaderNodeBackground");
  bgCam.inputs.get("Color").default_value = hexToLinearRGBA(camHex);
  bgCam.inputs.get("Strength").default_value = camStrength;

  nt.links.new(lp.outputs.get("Is Camera Ray"), mix.inputs.get("Fac"));
  nt.links.new(bgAmb.outputs.get("Background"), mix.inputs[1]);
  nt.links.new(bgCam.outputs.get("Background"), mix.inputs[2]);
  nt.links.new(mix.outputs.get("Shader"), out.inputs.get("Surface"));
  C.scene.world = world;
}

function setupCompositor(bloomStrength, bloomThreshold, bloomSize = 0.55) {
  const tree = D.node_groups.new("IconComp", "CompositorNodeTree");
  tree.interface.new_socket({ name: "Image", in_out: "OUTPUT", socket_type: "NodeSocketColor" });
  const rl = tree.nodes.new("CompositorNodeRLayers");
  const glare = tree.nodes.new("CompositorNodeGlare");
  const out = tree.nodes.new("NodeGroupOutput");
  glare.inputs.get("Type").default_value = "Bloom";
  glare.inputs.get("Quality").default_value = "High";
  glare.inputs.get("Threshold").default_value = bloomThreshold;
  glare.inputs.get("Size").default_value = bloomSize;
  glare.inputs.get("Strength").default_value = bloomStrength;
  tree.links.new(rl.outputs.get("Image"), glare.inputs.get("Image"));
  tree.links.new(glare.outputs.get("Image"), out.inputs.get("Image"));
  C.scene.compositing_node_group = tree;
}

async function renderVariant({
  name,
  outPath,
  ambientHex,
  ambientStrength,
  camHex,
  camStrength,
  exposure,
  bloomStrength,
  bloomThreshold,
  keyEnergy,
  rimEnergy,
  fillEnergy,
  hideBeam = false,
}) {
  await ba.session.reset({ width: size, height: size, fps: 24 });

  const sc = C.scene;
  sc.render.engine = "BLENDER_EEVEE";
  sc.eevee.taa_render_samples = samples;
  sc.eevee.use_raytracing = false;
  sc.render.resolution_x = size;
  sc.render.resolution_y = size;
  sc.render.resolution_percentage = 100;
  sc.view_settings.view_transform = "AgX";
  sc.view_settings.look = "AgX - Medium High Contrast";
  sc.view_settings.exposure = exposure;

  const mats = createMaterials(D);
  const lh = buildLighthouse(D, C, bpy, mats, { totalFrames: 48 });
  lh.beamCone.hide_render = hideBeam;
  lh.beamSpot.hide_render = hideBeam;

  setupWorld(ambientHex, ambientStrength, camHex, camStrength);
  setupCompositor(bloomStrength, bloomThreshold);

  const cd = D.cameras.new("IconCamData");
  cd.lens = LANTERN_ICON_CAM.lens;
  cd.sensor_width = 36;
  const cam = D.objects.new("IconCam", cd);
  cam.location = [...LANTERN_ICON_CAM.location];
  aim(cam, LANTERN_ICON_CAM.target);
  sc.collection.objects.link(cam);
  sc.camera = cam;

  addArea("KeyLight", [2.1, -2.5, 2.5], [0, 0, 0.92], keyEnergy, [1.0, 0.97, 0.93], 1.8);
  addArea("RimLight", [-2.2, 2.0, 2.1], [0, 0, 0.95], rimEnergy, [0.72, 0.85, 1.0], 2.0);
  if (fillEnergy > 0) {
    addArea("FillLight", [-2.2, -2.2, 1.2], [0, 0, 0.88], fillEnergy, [0.95, 0.95, 0.98], 2.2);
  }

  sc.frame_set(heroFrame);
  C.view_layer.update();

  const validation = await ba.scene.validate({});
  if (!validation.ok || validation.error_count > 0) {
    throw new Error(`${name} validation failed: ${JSON.stringify(validation.issues)}`);
  }

  const res = await ba.render.frame({ path: outPath });
  return { name, outPath, stats: res.stats };
}

const dark = await renderVariant({
  name: "dark",
  outPath: `${outDir}/icon-dark.png`,
  ambientHex: "#131a29",
  ambientStrength: 0.45,
  camHex: "#131a29",
  camStrength: 1.8,
  exposure: 0.1,
  bloomStrength: 0.56,
  bloomThreshold: 1.05,
  keyEnergy: 210,
  rimEnergy: 230,
  fillEnergy: 45,
  hideBeam: false,
});

const light = await renderVariant({
  name: "light",
  outPath: `${outDir}/icon-light.png`,
  ambientHex: "#ece3da",
  ambientStrength: 0.18,
  camHex: "#ece3da",
  camStrength: 1.35,
  exposure: -0.25,
  bloomStrength: 0.22,
  bloomThreshold: 1.4,
  keyEnergy: 220,
  rimEnergy: 140,
  fillEnergy: 45,
  hideBeam: false,
});

const sheetPath = `${outDir}/sheet.png`;
await ba.render.contact_sheet({
  path: sheetPath,
  tile_width: 512,
  tile_height: 512,
  images: [dark.outPath, light.outPath],
});

return { dark, light, sheetPath };
