/**
 * Studio stage setup: BLENDER_EEVEE render settings, Beacon carbon #080808 backdrop,
 * UniFi-inspired moody 3-point architectural lighting, shared HERO_CAM, and Blender 5.3 bloom.
 */

import { Vector } from "mathutils";
import { hexToLinearRGBA, PALETTE } from "./materials.js";

/** Single source of truth for HeroCam and the contact sheet's Hero tile. */
export const HERO_CAM = {
  location: [0.0, -5.1, 1.55],
  target: [0.0, 0.0, 0.24],
  lens: 65,
};

function aimObjectAt(ob, target) {
  const dir = Vector(target).sub(ob.location);
  ob.rotation_euler = dir.to_track_quat("-Z", "Y").to_euler();
}

function addAreaLight(D, C, { name, location, target, energy, color, size, shape = "RECTANGLE", sizeY = null }) {
  const data = D.lights.new(`${name}Data`, "AREA");
  data.energy = energy;
  data.color = color;
  data.shape = shape;
  data.size = size;
  if (shape === "RECTANGLE" && sizeY !== null) {
    data.size_y = sizeY;
  }
  const ob = D.objects.new(name, data);
  ob.location = location;
  aimObjectAt(ob, target);
  C.scene.collection.objects.link(ob);
  return ob;
}

/**
 * Attach a Blender 5.3 compositor bloom pass (`CompositorNodeTree` + `CompositorNodeGlare`).
 */
function setupBloomCompositor(D, C) {
  const tree = D.node_groups.new("IconCompositor", "CompositorNodeTree");
  tree.interface.new_socket({
    name: "Image",
    in_out: "OUTPUT",
    socket_type: "NodeSocketColor",
  });

  const rl = tree.nodes.new("CompositorNodeRLayers");
  const glare = tree.nodes.new("CompositorNodeGlare");
  const out = tree.nodes.new("NodeGroupOutput");

  const typeSock = glare.inputs.get("Type");
  if (typeSock) typeSock.default_value = "Bloom";
  const qualitySock = glare.inputs.get("Quality");
  if (qualitySock) qualitySock.default_value = "High";
  const thresholdSock = glare.inputs.get("Threshold");
  if (thresholdSock) thresholdSock.default_value = 1.05;
  const sizeSock = glare.inputs.get("Size");
  if (sizeSock) sizeSock.default_value = 0.62;
  const strengthSock = glare.inputs.get("Strength");
  if (strengthSock) strengthSock.default_value = 0.58;

  tree.links.new(rl.outputs.get("Image"), glare.inputs.get("Image"));
  tree.links.new(glare.outputs.get("Image"), out.inputs.get("Image"));

  C.scene.compositing_node_group = tree;
}

/**
 * Configure EEVEE, dark carbon #080808 backdrop, moody 3-point lighting, HeroCam, and bloom.
 *
 * @param {object} D - bpy.data
 * @param {object} C - bpy.context
 * @param {object} [opts]
 * @returns {{ camera: object, lights: object[] }}
 */
export function setupStage(D, C, opts = {}) {
  const width = opts.width ?? 1024;
  const height = opts.height ?? 1024;
  const fps = opts.fps ?? 24;
  const totalFrames = opts.totalFrames ?? 48;
  const samples = opts.samples ?? 32;

  const sc = C.scene;
  sc.render.engine = "BLENDER_EEVEE";
  sc.eevee.taa_render_samples = samples;
  sc.eevee.use_raytracing = false;

  sc.render.resolution_x = width;
  sc.render.resolution_y = height;
  sc.render.resolution_percentage = 100;
  sc.render.fps = fps;
  sc.frame_start = 1;
  sc.frame_end = totalFrames;

  // Color management: AgX for rich highlight roll-off on Beacon gold & Blood crimson
  sc.view_settings.view_transform = "AgX";
  sc.view_settings.look = "AgX - Medium High Contrast";
  sc.view_settings.exposure = 0.1;

  // Carbon studio ground matching Beacon's dark UI (--bg: #080808) & blood-lang.org (#090909).
  // Separate camera rays via LightPath so AgX - Medium High Contrast outputs sRGB #080808 instead of crushing to #000000.
  const world = D.worlds.new("StudioCarbon");
  world.use_nodes = true;
  {
    const nt = world.node_tree;
    nt.nodes.clear();
    const out = nt.nodes.new("ShaderNodeOutputWorld");
    const mix = nt.nodes.new("ShaderNodeMixShader");
    const lp = nt.nodes.new("ShaderNodeLightPath");

    const bgAmbient = nt.nodes.new("ShaderNodeBackground");
    bgAmbient.inputs.get("Color").default_value = hexToLinearRGBA(PALETTE.ground);
    bgAmbient.inputs.get("Strength").default_value = 0.35;

    const bgCamera = nt.nodes.new("ShaderNodeBackground");
    bgCamera.inputs.get("Color").default_value = [1.0, 1.0, 1.0, 1.0];
    // Calibrated so AgX - Medium High Contrast (exposure 0.1) tonemaps camera rays to sRGB #080808
    bgCamera.inputs.get("Strength").default_value = 0.0078;

    nt.links.new(lp.outputs.get("Is Camera Ray"), mix.inputs.get("Fac"));
    nt.links.new(bgAmbient.outputs.get("Background"), mix.inputs[1]);
    nt.links.new(bgCamera.outputs.get("Background"), mix.inputs[2]);
    nt.links.new(mix.outputs.get("Shader"), out.inputs.get("Surface"));
  }
  sc.world = world;

  // Hero camera from shared HERO_CAM spec
  const camData = D.cameras.new("HeroCamData");
  camData.lens = HERO_CAM.lens;
  camData.sensor_width = 36;
  camData.clip_start = 0.1;
  camData.clip_end = 100;

  const camera = D.objects.new("HeroCam", camData);
  camera.location = [...HERO_CAM.location];
  aimObjectAt(camera, HERO_CAM.target);
  sc.collection.objects.link(camera);
  sc.camera = camera;

  // Moody architectural 3-point studio lighting: crisp rim on slate facets, clean key, cool fill
  const target = [0.0, 0.0, 0.28];
  const lights = [
    addAreaLight(D, C, {
      name: "KeyLight",
      location: [2.8, -3.2, 3.2],
      target,
      energy: 240,
      color: [1.0, 0.96, 0.92],
      size: 2.0,
      sizeY: 1.6,
    }),
    addAreaLight(D, C, {
      name: "RimLight",
      location: [-2.8, 2.5, 2.2],
      target,
      energy: 260,
      color: [0.68, 0.82, 1.0],
      size: 2.4,
      sizeY: 1.6,
    }),
    addAreaLight(D, C, {
      name: "UnderFill",
      location: [-2.4, -2.6, -1.2],
      target: [0.0, 0.0, -0.35],
      energy: 85,
      color: [0.62, 0.74, 0.95],
      size: 2.2,
      sizeY: 1.4,
    }),
  ];

  setupBloomCompositor(D, C);
  C.view_layer.update();
  return { camera, lights };
}
