/**
 * Procedural 3D Beacon lighthouse blockout + seamlessly looping rotating lantern beam rig.
 * Dimensions derived to match `ios/Beacon/Assets.xcassets/AppIcon.appiconset/icon-dark.png`,
 * grounded flush at z = 0 on top of `IconTile`.
 */

import { loopAngle, loopPulse } from "./curves.js";

const DEG = Math.PI / 180;

export const LIGHTHOUSE_SPECS = {
  totalHeight: 1.358,
  plinth: { z0: 0.0, z1: 0.1, rBottom: 0.34, rTop: 0.28 },
  bands: [
    { name: "TowerBand_0", z0: 0.1, z1: 0.24, rBottom: 0.25, rTop: 0.232, color: "white" },
    { name: "TowerBand_1", z0: 0.24, z1: 0.38, rBottom: 0.232, rTop: 0.214, color: "red" },
    { name: "TowerBand_2", z0: 0.38, z1: 0.52, rBottom: 0.214, rTop: 0.196, color: "white" },
    { name: "TowerBand_3", z0: 0.52, z1: 0.66, rBottom: 0.196, rTop: 0.178, color: "red" },
    { name: "TowerBand_4", z0: 0.66, z1: 0.8, rBottom: 0.178, rTop: 0.16, color: "white" },
  ],
  doorway: {
    width: 0.1,
    depth: 0.07,
    height: 0.13,
    center: [0, -0.245, 0.165],
  },
  gallery: { z0: 0.8, z1: 0.86, rBottom: 0.245, rTop: 0.225 },
  lanternCore: { z0: 0.86, z1: 1.06, radius: 0.135 },
  mullions: {
    anglesDeg: [45, 135, 225, 315],
    radius: 0.018,
    z0: 0.86,
    z1: 1.06,
    radialOffset: 0.135,
  },
  roofCollar: { z0: 1.06, z1: 1.085, rBottom: 0.17, rTop: 0.165 },
  roof: { z0: 1.085, z1: 1.3, rBottom: 0.21, rTop: 0.022 },
  finial: { centerZ: 1.322, radius: 0.036 },
  beamRig: {
    centerZ: 0.96,
    pitchDeg: -6,
    spotRadialOffset: 0.16,
    spotPitchDeg: -38,
    spotSizeDeg: 48,
    spotBlend: 0.65,
    spotEnergy: 180,
    coneNearOffset: 0.145,
    coneLength: 0.95,
    coneNearRadius: 0.038,
    coneFarRadius: 0.21,
  },
};

function applySmoothWithSharpEdges(ob, splitAngleDeg = 35) {
  ob.data.shade_smooth();
  const mod = ob.modifiers.new("EdgeSplit", "EDGE_SPLIT");
  mod.split_angle = splitAngleDeg * DEG;
  mod.use_edge_angle = true;
}

function addFrustum(C, bpy, { name, z0, z1, rBottom, rTop, vertices = 64, material, parent, endFill = "NGON" }) {
  const depth = z1 - z0;
  bpy.ops.mesh.primitive_cone_add({
    vertices,
    radius1: rBottom,
    radius2: rTop,
    depth,
    end_fill_type: endFill,
    location: [0, 0, (z0 + z1) / 2],
  });
  const ob = C.active_object;
  ob.name = name;
  applySmoothWithSharpEdges(ob);
  if (material) ob.data.materials.append(material);
  if (parent) ob.parent = parent;
  return ob;
}

function addCylinder(C, bpy, { name, z0, z1, radius, x = 0, y = 0, vertices = 48, material, parent }) {
  const depth = z1 - z0;
  bpy.ops.mesh.primitive_cylinder_add({
    vertices,
    radius,
    depth,
    location: [x, y, (z0 + z1) / 2],
  });
  const ob = C.active_object;
  ob.name = name;
  applySmoothWithSharpEdges(ob);
  if (material) ob.data.materials.append(material);
  if (parent) ob.parent = parent;
  return ob;
}

function addSphere(C, bpy, { name, centerZ, radius, material, parent }) {
  bpy.ops.mesh.primitive_uv_sphere_add({
    segments: 32,
    ring_count: 16,
    radius,
    location: [0, 0, centerZ],
  });
  const ob = C.active_object;
  ob.name = name;
  ob.data.shade_smooth();
  if (material) ob.data.materials.append(material);
  if (parent) ob.parent = parent;
  return ob;
}

/**
 * Build the procedural lighthouse blockout and animate its rotating beam & lantern pulse.
 *
 * @param {object} D - bpy.data
 * @param {object} C - bpy.context
 * @param {object} bpy - bpy module
 * @param {object} materials - BeaconMaterials from `createMaterials(D)`
 * @param {object} [opts]
 * @param {number} [opts.totalFrames=48] - Loop frame count (keys wrap at frame totalFrames + 1).
 * @param {number[]} [opts.location=[0, 0, 0]] - World offset for `LighthouseRoot`.
 * @returns {{ root: object, parts: object[], beamRig: object, beamSpot: object, beamCone: object }}
 */
export function buildLighthouse(D, C, bpy, materials, opts = {}) {
  const totalFrames = opts.totalFrames ?? 48;
  const location = opts.location ?? [0, 0, 0];
  const S = LIGHTHOUSE_SPECS;

  const root = D.objects.new("LighthouseRoot", null);
  root.empty_display_type = "PLAIN_AXES";
  root.empty_display_size = 0.2;
  root.location = location;
  C.scene.collection.objects.link(root);

  const parts = [];

  // 1. Base plinth flush on z = 0
  parts.push(
    addFrustum(C, bpy, {
      name: "BasePlinth",
      ...S.plinth,
      material: materials.navy,
      parent: root,
    })
  );

  // 2. Five alternating white/red tapered tower stripes
  for (const band of S.bands) {
    parts.push(
      addFrustum(C, bpy, {
        name: band.name,
        z0: band.z0,
        z1: band.z1,
        rBottom: band.rBottom,
        rTop: band.rTop,
        material: band.color === "red" ? materials.red : materials.white,
        parent: root,
      })
    );
  }

  // 3. Front navy doorway inset on -Y face of TowerBand_0
  bpy.ops.mesh.primitive_cube_add({ size: 1.0, location: S.doorway.center });
  const doorway = C.active_object;
  doorway.name = "Doorway";
  doorway.scale = [S.doorway.width, S.doorway.depth, S.doorway.height];
  doorway.data.materials.append(materials.navy);
  doorway.parent = root;
  parts.push(doorway);

  // 4. Gallery / balcony deck
  parts.push(
    addFrustum(C, bpy, {
      name: "GalleryDeck",
      ...S.gallery,
      material: materials.navy,
      parent: root,
    })
  );

  // 5. Glowing amber lantern room (non-shadow-casting so internal/adjacent lantern lights pass freely)
  const lanternCore = addCylinder(C, bpy, {
    name: "LanternCore",
    ...S.lanternCore,
    material: materials.lantern,
    parent: root,
  });
  lanternCore.visible_shadow = false;
  parts.push(lanternCore);

  // 6. Four vertical navy mullions framing the lantern
  S.mullions.anglesDeg.forEach((deg, idx) => {
    const rad = deg * DEG;
    parts.push(
      addCylinder(C, bpy, {
        name: `Mullion_${idx}`,
        z0: S.mullions.z0,
        z1: S.mullions.z1,
        radius: S.mullions.radius,
        x: Math.cos(rad) * S.mullions.radialOffset,
        y: Math.sin(rad) * S.mullions.radialOffset,
        vertices: 20,
        material: materials.navy,
        parent: root,
      })
    );
  });

  // 7. Roof rim collar + coral-red conical roof
  parts.push(
    addFrustum(C, bpy, {
      name: "RoofCollar",
      ...S.roofCollar,
      material: materials.navy,
      parent: root,
    })
  );
  parts.push(
    addFrustum(C, bpy, {
      name: "RoofCap",
      ...S.roof,
      material: materials.red,
      parent: root,
    })
  );

  // 8. Top finial sphere
  parts.push(
    addSphere(C, bpy, {
      name: "Finial",
      ...S.finial,
      material: materials.navy,
      parent: root,
    })
  );

  // 9. Rotating beam rig centered inside the lantern room
  const beamRig = D.objects.new("BeamRig", null);
  beamRig.empty_display_type = "ARROWS";
  beamRig.empty_display_size = 0.25;
  beamRig.location = [0, 0, S.beamRig.centerZ];
  beamRig.parent = root;
  C.scene.collection.objects.link(beamRig);

  // Local -Z points along (0, -cos(pitch), sin(pitch)) when rotated around X by -(90 + pitchDeg)
  const pitchRad = S.beamRig.pitchDeg * DEG;
  const beamTiltX = -(Math.PI / 2 + pitchRad);
  const dirY = -Math.cos(pitchRad);
  const dirZ = Math.sin(pitchRad);

  // Real rotating spotlight positioned outside LanternCore and pitched to sweep across IconTile
  const spotPitchRad = S.beamRig.spotPitchDeg * DEG;
  const spotTiltX = -(Math.PI / 2 + spotPitchRad);
  const spotData = D.lights.new("BeamSpotData", "SPOT");
  spotData.color = [1.0, 0.82, 0.35];
  spotData.energy = S.beamRig.spotEnergy;
  spotData.spot_size = S.beamRig.spotSizeDeg * DEG;
  spotData.spot_blend = S.beamRig.spotBlend;
  spotData.shadow_soft_size = 0.06;

  const beamSpot = D.objects.new("BeamSpot", spotData);
  beamSpot.location = [0, -S.beamRig.spotRadialOffset, 0];
  beamSpot.rotation_euler = [spotTiltX, 0, 0];
  beamSpot.parent = beamRig;
  C.scene.collection.objects.link(beamSpot);

  // Soft translucent visible light-beam cone (open ends, no shadows)
  const coneCenterDist = S.beamRig.coneNearOffset + S.beamRig.coneLength / 2;
  bpy.ops.mesh.primitive_cone_add({
    vertices: 48,
    radius1: S.beamRig.coneFarRadius,
    radius2: S.beamRig.coneNearRadius,
    depth: S.beamRig.coneLength,
    end_fill_type: "NOTHING",
    location: [0, dirY * coneCenterDist, dirZ * coneCenterDist],
    rotation: [beamTiltX, 0, 0],
  });
  const beamCone = C.active_object;
  beamCone.name = "BeamCone";
  beamCone.data.shade_smooth();
  beamCone.data.materials.append(materials.beam);
  beamCone.visible_shadow = false;
  beamCone.parent = beamRig;

  // Seamless 360-degree Z-rotation on BeamRig: frame 1 -> 0, frame 49 -> 2π (LINEAR)
  beamRig.animation_data_create();
  const rotAction = D.actions.new("BeamSpinAction");
  beamRig.animation_data.action = rotAction;
  const rotFc = rotAction.fcurve_ensure_for_datablock(beamRig, "rotation_euler", { index: 2 });
  rotFc.keyframe_points.add(2);
  rotFc.keyframe_points.foreach_set("co", [
    1,
    loopAngle(1, totalFrames),
    totalFrames + 1,
    loopAngle(totalFrames + 1, totalFrames),
  ]);
  for (let i = 0; i < rotFc.keyframe_points.length; i++) {
    rotFc.keyframe_points[i].interpolation = "LINEAR";
  }
  rotFc.update();

  // Seamless float custom property `lantern_pulse` driving EEVEE ShaderNodeAttribute
  const sc = C.scene;
  sc["lantern_pulse"] = 0.5; // initialize with non-integer so Blender creates a FLOAT property
  sc.animation_data_create();
  const pulseAction = D.actions.new("LanternPulseAction");
  sc.animation_data.action = pulseAction;
  const pulseFc = pulseAction.fcurve_ensure_for_datablock(sc, '["lantern_pulse"]');
  const keyCount = totalFrames + 1;
  const pulseCo = new Float32Array(keyCount * 2);
  for (let i = 0; i < keyCount; i++) {
    const f = i + 1;
    pulseCo[i * 2] = f;
    pulseCo[i * 2 + 1] = loopPulse(f, totalFrames, 0.85, 1.15, 2);
  }
  pulseFc.keyframe_points.add(keyCount);
  pulseFc.keyframe_points.foreach_set("co", pulseCo);
  for (let i = 0; i < pulseFc.keyframe_points.length; i++) {
    pulseFc.keyframe_points[i].interpolation = "LINEAR";
  }
  pulseFc.update();

  C.view_layer.update();
  return { root, parts, beamRig, beamSpot, beamCone };
}
