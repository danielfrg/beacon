/**
 * Render Beacon's single Option #1 ("Lantern Head Close-Up") 1024x1024 icon
 * on the unified Twilight Steel (#253656 -> #131D30) background using Baku (Blender 5.3 EEVEE).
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
sc.view_settings.exposure = 0.1;

const mats = createMaterials(D);
buildLighthouse(D, C, bpy, mats, { totalFrames: 48 });

// Twilight Steel (#253656 -> #131D30) backdrop separated from ambient via LightPath
const world = D.worlds.new("IconWorld");
world.use_nodes = true;
{
  const nt = world.node_tree;
  nt.nodes.clear();
  const out = nt.nodes.new("ShaderNodeOutputWorld");
  const mix = nt.nodes.new("ShaderNodeMixShader");
  const lp = nt.nodes.new("ShaderNodeLightPath");

  const bgAmb = nt.nodes.new("ShaderNodeBackground");
  bgAmb.inputs.get("Color").default_value = hexToLinearRGBA("#1d2c47");
  bgAmb.inputs.get("Strength").default_value = 0.55;

  // Smooth top-left (#253656) to bottom-right (#131D30) Twilight Steel gradient in camera space
  const tc = nt.nodes.new("ShaderNodeTexCoord");
  const sep = nt.nodes.new("ShaderNodeSeparateXYZ");
  const invY = nt.nodes.new("ShaderNodeMath");
  invY.operation = "SUBTRACT";
  invY.inputs[0].default_value = 1.0;
  const mulX = nt.nodes.new("ShaderNodeMath");
  mulX.operation = "MULTIPLY";
  mulX.inputs[1].default_value = 0.34;
  const mulY = nt.nodes.new("ShaderNodeMath");
  mulY.operation = "MULTIPLY";
  mulY.inputs[1].default_value = 0.66;
  const addFac = nt.nodes.new("ShaderNodeMath");
  addFac.operation = "ADD";
  addFac.use_clamp = true;

  const colMix = nt.nodes.new("ShaderNodeMix");
  colMix.data_type = "RGBA";
  colMix.inputs.get("A").default_value = hexToLinearRGBA("#253656");
  colMix.inputs.get("B").default_value = hexToLinearRGBA("#131d30");

  nt.links.new(tc.outputs.get("Window"), sep.inputs.get("Vector"));
  nt.links.new(sep.outputs.get("X"), mulX.inputs[0]);
  nt.links.new(sep.outputs.get("Y"), invY.inputs[1]);
  nt.links.new(invY.outputs.get("Value"), mulY.inputs[0]);
  nt.links.new(mulX.outputs.get("Value"), addFac.inputs[0]);
  nt.links.new(mulY.outputs.get("Value"), addFac.inputs[1]);
  nt.links.new(addFac.outputs.get("Value"), colMix.inputs.get("Factor"));

  const bgCam = nt.nodes.new("ShaderNodeBackground");
  bgCam.inputs.get("Strength").default_value = 1.35;
  nt.links.new(colMix.outputs.get("Result"), bgCam.inputs.get("Color"));

  nt.links.new(lp.outputs.get("Is Camera Ray"), mix.inputs.get("Fac"));
  nt.links.new(bgAmb.outputs.get("Background"), mix.inputs[1]);
  nt.links.new(bgCam.outputs.get("Background"), mix.inputs[2]);
  nt.links.new(mix.outputs.get("Shader"), out.inputs.get("Surface"));
}
sc.world = world;

// Blender 5.3 compositor bloom
{
  const tree = D.node_groups.new("IconComp", "CompositorNodeTree");
  tree.interface.new_socket({ name: "Image", in_out: "OUTPUT", socket_type: "NodeSocketColor" });
  const rl = tree.nodes.new("CompositorNodeRLayers");
  const glare = tree.nodes.new("CompositorNodeGlare");
  const out = tree.nodes.new("NodeGroupOutput");
  glare.inputs.get("Type").default_value = "Bloom";
  glare.inputs.get("Quality").default_value = "High";
  glare.inputs.get("Threshold").default_value = 1.05;
  glare.inputs.get("Size").default_value = 0.55;
  glare.inputs.get("Strength").default_value = 0.56;
  tree.links.new(rl.outputs.get("Image"), glare.inputs.get("Image"));
  tree.links.new(glare.outputs.get("Image"), out.inputs.get("Image"));
  sc.compositing_node_group = tree;
}

const cd = D.cameras.new("IconCamData");
cd.lens = LANTERN_ICON_CAM.lens;
cd.sensor_width = 36;
const cam = D.objects.new("IconCam", cd);
cam.location = [...LANTERN_ICON_CAM.location];
aim(cam, LANTERN_ICON_CAM.target);
sc.collection.objects.link(cam);
sc.camera = cam;

addArea("KeyLight", [2.1, -2.5, 2.5], [0, 0, 0.92], 210, [1.0, 0.97, 0.93], 1.8);
addArea("RimLight", [-2.2, 2.0, 2.1], [0, 0, 0.95], 230, [0.72, 0.85, 1.0], 2.0);
addArea("FillLight", [-2.2, -2.2, 1.2], [0, 0, 0.88], 45, [0.95, 0.95, 0.98], 2.2);

sc.frame_set(heroFrame);
C.view_layer.update();

const validation = await ba.scene.validate({});
if (!validation.ok || validation.error_count > 0) {
  throw new Error(`Icon validation failed: ${JSON.stringify(validation.issues)}`);
}

const outPath = `${outDir}/icon.png`;
const res = await ba.render.frame({ path: outPath });
return { outPath, stats: res.stats };
