/**
 * Studio stage setup: BLENDER_EEVEE render settings, dark showcase world,
 * 3-point area lighting, hero camera, and Blender 5.3 compositor bloom.
 */

import { Vector } from "mathutils";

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
 * In Blender 5.3 EEVEE no longer has `eevee.use_bloom`; bloom lives in the scene's
 * `compositing_node_group` via a Glare node with `Type = 'Bloom'`.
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
  if (thresholdSock) thresholdSock.default_value = 1.1;
  const sizeSock = glare.inputs.get("Size");
  if (sizeSock) sizeSock.default_value = 0.6;
  const strengthSock = glare.inputs.get("Strength");
  if (strengthSock) strengthSock.default_value = 0.55;

  tree.links.new(rl.outputs.get("Image"), glare.inputs.get("Image"));
  tree.links.new(glare.outputs.get("Image"), out.inputs.get("Image"));

  C.scene.compositing_node_group = tree;
}

/**
 * Configure EEVEE, black world backdrop, 3-point studio lighting, HeroCam, and bloom compositor.
 *
 * @param {object} D - bpy.data
 * @param {object} C - bpy.context
 * @param {object} [opts]
 * @param {number} [opts.width=1024]
 * @param {number} [opts.height=1024]
 * @param {number} [opts.fps=24]
 * @param {number} [opts.totalFrames=48]
 * @param {number} [opts.samples=32]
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

  // Color management: AgX with subtle punchy contrast
  sc.view_settings.view_transform = "AgX";
  sc.view_settings.look = "AgX - Medium High Contrast";
  sc.view_settings.exposure = 0.0;

  // Pure black studio backdrop matching dark showcase presentation
  const world = D.worlds.new("StudioBlack");
  world.use_nodes = true;
  const bg = world.node_tree.nodes.get("Background");
  if (bg) {
    bg.inputs.get("Color").default_value = [0.0, 0.0, 0.0, 1.0];
    bg.inputs.get("Strength").default_value = 0.0;
  }
  sc.world = world;

  // Hero camera: elevated front 3/4 view showing both the squircle tile and upright lighthouse
  const camData = D.cameras.new("HeroCamData");
  camData.lens = 68;
  camData.sensor_width = 36;
  camData.clip_start = 0.1;
  camData.clip_end = 100;

  const camera = D.objects.new("HeroCam", camData);
  camera.location = [0.0, -4.4, 2.75];
  aimObjectAt(camera, [0.0, 0.0, 0.42]);
  sc.collection.objects.link(camera);
  sc.camera = camera;

  // Soft 3-point studio lighting to carve out the squircle bevel & lighthouse stripes
  const target = [0.0, 0.0, 0.5];
  const lights = [
    addAreaLight(D, C, {
      name: "KeyLight",
      location: [2.6, -2.8, 3.6],
      target,
      energy: 260,
      color: [1.0, 0.97, 0.93],
      size: 2.2,
      sizeY: 1.8,
    }),
    addAreaLight(D, C, {
      name: "RimLight",
      location: [-2.4, 2.6, 2.8],
      target,
      energy: 190,
      color: [0.76, 0.86, 1.0],
      size: 2.4,
      sizeY: 1.4,
    }),
    addAreaLight(D, C, {
      name: "FillLight",
      location: [-2.8, -2.2, 1.8],
      target,
      energy: 65,
      color: [0.78, 0.85, 1.0],
      size: 2.6,
      sizeY: 2.0,
    }),
  ];

  setupBloomCompositor(D, C);
  C.view_layer.update();
  return { camera, lights };
}
