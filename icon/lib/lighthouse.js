/**
 * Procedural 3D Beacon lighthouse with Blood-crimson & crisp white stripes,
 * outward-flared iron gallery + 8-post handrail, warm Beacon-gold doorway glow,
 * and seamlessly looping 360-degree rotating lantern beam rig.
 */

import { loopAngle, loopPulse } from "./curves.js";

const DEG = Math.PI / 180;

export const LIGHTHOUSE_SPECS = {
  totalHeight: 1.368,
  plinth: { z0: 0.0, z1: 0.1, rBottom: 0.34, rTop: 0.28 },
  bands: [
    { name: "TowerBand_0", z0: 0.1, z1: 0.24, rBottom: 0.25, rTop: 0.232, color: "white" },
    { name: "TowerBand_1", z0: 0.24, z1: 0.38, rBottom: 0.232, rTop: 0.214, color: "crimson" },
    { name: "TowerBand_2", z0: 0.38, z1: 0.52, rBottom: 0.214, rTop: 0.196, color: "white" },
    { name: "TowerBand_3", z0: 0.52, z1: 0.66, rBottom: 0.196, rTop: 0.178, color: "crimson" },
    { name: "TowerBand_4", z0: 0.66, z1: 0.8, rBottom: 0.178, rTop: 0.16, color: "white" },
  ],
  doorway: {
    width: 0.088,
    height: 0.116,
    depth: 0.028,
    centerZ: 0.1725,
    wallRadiusAtCenter: 0.2407,
    faceOffset: 0.008,
    tiltDeg: 7.3265,
  },
  doorGlow: {
    width: 0.058,
    height: 0.088,
    depth: 0.012,
    centerZ: 0.1725,
    wallRadiusAtCenter: 0.2407,
    faceOffset: 0.0095,
    tiltDeg: 7.3265,
  },
  gallery: { z0: 0.8, z1: 0.86, rBottom: 0.195, rTop: 0.255 },
  railing: {
    postCount: 8,
    postPhaseDeg: 22.5,
    postRadius: 0.008,
    postZ0: 0.858,
    postHeight: 0.057,
    railZ: 0.915,
    railRadius: 0.238,
    railTubeRadius: 0.01,
  },
  lanternCore: { z0: 0.86, z1: 1.06, radius: 0.135 },
  mullions: {
    anglesDeg: [45, 135, 225, 315],
    radius: 0.018,
    z0: 0.86,
    z1: 1.06,
    radialOffset: 0.135,
  },
  roofCollar: { z0: 1.06, z1: 1.085, rBottom: 0.175, rTop: 0.17 },
  roof: { z0: 1.085, z1: 1.31, rBottom: 0.225, rTop: 0.022 },
  finial: { centerZ: 1.332, radius: 0.036 },
  beamRig: {
    centerZ: 0.98,
    pitchDeg: 0,
    spotRadialOffset: 0.27,
    spotPitchDeg: -67,
    spotSizeDeg: 26,
    spotBlend: 0.65,
    spotEnergy: 280,
    coneNearOffset: 0.16,
    coneLength: 1.25,
    coneNearRadius: 0.018,
    coneFarRadius: 0.268,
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
  ob.data.name = name;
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
  ob.data.name = name;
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
  ob.data.name = name;
  ob.data.shade_smooth();
  if (material) ob.data.materials.append(material);
  if (parent) ob.parent = parent;
  return ob;
}

function addTiltedDoorPanel(C, bpy, { name, width, height, depth, centerZ, wallRadiusAtCenter, faceOffset, tiltDeg, material, parent }) {
  const tiltRad = tiltDeg * DEG;
  const ny = -Math.cos(tiltRad);
  const nz = Math.sin(tiltRad);
  // Position box center so its outer face sits at faceOffset along the wall normal
  const centerOffset = faceOffset - depth * 0.5;
  bpy.ops.mesh.primitive_cube_add({
    size: 1.0,
    location: [0, -wallRadiusAtCenter + ny * centerOffset, centerZ + nz * centerOffset],
    rotation: [tiltRad, 0, 0],
  });
  const ob = C.active_object;
  ob.name = name;
  ob.data.name = name;
  ob.scale = [width, depth, height];
  if (material) ob.data.materials.append(material);
  if (parent) ob.parent = parent;
  return ob;
}

/**
 * Build the procedural Blood + Beacon lighthouse and animate its rotating beam & lantern pulse.
 *
 * @param {object} D - bpy.data
 * @param {object} C - bpy.context
 * @param {object} bpy - bpy module
 * @param {object} materials - BeaconMaterials from `createMaterials(D)`
 * @param {object} [opts]
 * @param {number} [opts.totalFrames=48] - Loop frame count (keys wrap at frame totalFrames + 1).
 * @param {number[]} [opts.location=[0, 0, 0]] - World offset for `LighthouseRoot`.
 * @returns {{ root: object, parts: object[], galleryRail: object, beamRig: object, beamSpot: object, beamCone: object }}
 */
export function buildLighthouse(D, C, bpy, materials, opts = {}) {
  const totalFrames = opts.totalFrames ?? 48;
  const location = opts.location ?? [0, 0, 0];
  const S = LIGHTHOUSE_SPECS;

  const ironMat = materials.iron ?? materials.navy;
  const crimsonMat = materials.crimson ?? materials.red;

  const root = D.objects.new("LighthouseRoot", null);
  root.empty_display_type = "PLAIN_AXES";
  root.empty_display_size = 0.2;
  root.location = location;
  C.scene.collection.objects.link(root);

  const parts = [];

  // 1. Dark iron base plinth flush on z = 0
  parts.push(
    addFrustum(C, bpy, {
      name: "BasePlinth",
      ...S.plinth,
      material: ironMat,
      parent: root,
    })
  );

  // 2. Five alternating crisp white / Blood-crimson tapered tower bands
  for (const band of S.bands) {
    parts.push(
      addFrustum(C, bpy, {
        name: band.name,
        z0: band.z0,
        z1: band.z1,
        rBottom: band.rBottom,
        rTop: band.rTop,
        material: band.color === "crimson" ? crimsonMat : materials.white,
        parent: root,
      })
    );
  }

  // 3. Framed doorway + recessed warm Beacon-gold glow panel tilted to match band-0 wall slope
  parts.push(
    addTiltedDoorPanel(C, bpy, {
      name: "Doorway",
      ...S.doorway,
      material: ironMat,
      parent: root,
    })
  );
  if (materials.doorGlow) {
    parts.push(
      addTiltedDoorPanel(C, bpy, {
        name: "DoorGlow",
        ...S.doorGlow,
        material: materials.doorGlow,
        parent: root,
      })
    );
  }

  // 4. Outward-flared dark iron gallery deck
  parts.push(
    addFrustum(C, bpy, {
      name: "GalleryDeck",
      ...S.gallery,
      material: ironMat,
      parent: root,
    })
  );

  // 5. Eight vertical iron railing posts + continuous handrail torus ring
  for (let i = 0; i < S.railing.postCount; i++) {
    const deg = S.railing.postPhaseDeg + (360 / S.railing.postCount) * i;
    const rad = deg * DEG;
    parts.push(
      addCylinder(C, bpy, {
        name: `RailingPost_${i}`,
        z0: S.railing.postZ0,
        z1: S.railing.postZ0 + S.railing.postHeight,
        radius: S.railing.postRadius,
        x: Math.cos(rad) * S.railing.railRadius,
        y: Math.sin(rad) * S.railing.railRadius,
        vertices: 12,
        material: ironMat,
        parent: root,
      })
    );
  }

  bpy.ops.mesh.primitive_torus_add({
    major_segments: 48,
    minor_segments: 16,
    major_radius: S.railing.railRadius,
    minor_radius: S.railing.railTubeRadius,
    location: [0, 0, S.railing.railZ],
  });
  const galleryRail = C.active_object;
  galleryRail.name = "GalleryRail";
  galleryRail.data.name = "GalleryRail";
  galleryRail.data.shade_smooth();
  galleryRail.data.materials.append(ironMat);
  galleryRail.parent = root;
  parts.push(galleryRail);

  // 6. Glowing Beacon-gold lantern room (non-shadow-casting so lights pass freely)
  const lanternCore = addCylinder(C, bpy, {
    name: "LanternCore",
    ...S.lanternCore,
    material: materials.lantern,
    parent: root,
  });
  lanternCore.visible_shadow = false;
  parts.push(lanternCore);

  // 7. Four vertical dark iron mullions framing the lantern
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
        material: ironMat,
        parent: root,
      })
    );
  });

  // 8. Roof rim collar + Blood-crimson conical roof
  parts.push(
    addFrustum(C, bpy, {
      name: "RoofCollar",
      ...S.roofCollar,
      material: ironMat,
      parent: root,
    })
  );
  parts.push(
    addFrustum(C, bpy, {
      name: "RoofCap",
      ...S.roof,
      material: crimsonMat,
      parent: root,
    })
  );

  // 9. Top iron finial sphere
  parts.push(
    addSphere(C, bpy, {
      name: "Finial",
      ...S.finial,
      material: ironMat,
      parent: root,
    })
  );

  // 10. Rotating beam rig centered inside the lantern room, cleanly above GalleryRail
  const beamRig = D.objects.new("BeamRig", null);
  beamRig.empty_display_type = "ARROWS";
  beamRig.empty_display_size = 0.25;
  beamRig.location = [0, 0, S.beamRig.centerZ];
  beamRig.parent = root;
  C.scene.collection.objects.link(beamRig);

  const pitchRad = S.beamRig.pitchDeg * DEG;
  const beamTiltX = -(Math.PI / 2 + pitchRad);
  const dirY = -Math.cos(pitchRad);
  const dirZ = Math.sin(pitchRad);

  // Real rotating spotlight positioned outside GalleryDeck lip to sweep across mountain crown
  const spotPitchRad = S.beamRig.spotPitchDeg * DEG;
  const spotTiltX = -(Math.PI / 2 + spotPitchRad);
  const spotData = D.lights.new("BeamSpotData", "SPOT");
  spotData.color = [1.0, 0.82, 0.34];
  spotData.energy = S.beamRig.spotEnergy;
  spotData.spot_size = S.beamRig.spotSizeDeg * DEG;
  spotData.spot_blend = S.beamRig.spotBlend;
  spotData.shadow_soft_size = 0.08;

  const beamSpot = D.objects.new("BeamSpot", spotData);
  beamSpot.location = [0, -S.beamRig.spotRadialOffset, 0];
  beamSpot.rotation_euler = [spotTiltX, 0, 0];
  beamSpot.parent = beamRig;
  C.scene.collection.objects.link(beamSpot);

  // Soft additive translucent visible light-beam cone clearing GalleryRail cleanly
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
  beamCone.data.name = "BeamCone";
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
  sc["lantern_pulse"] = 0.5;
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
  return { root, parts, galleryRail, beamRig, beamSpot, beamCone };
}
