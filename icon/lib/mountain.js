/**
 * Deterministic stylized faceted coastal mountain headland (`MountainIsland`)
 * plus pine trees and rocky boulders seated flush on the upper slope.
 *
 * Pure mesh math (`MOUNTAIN_SPECS`, `sampleMountainZ`, `generateMountainMeshData`)
 * has zero Blender imports so it can be unit-tested directly in Node.
 */

const TAU = Math.PI * 2;
const PLATEAU_RADIUS = 0.44;
const APEX_Z = -0.82;
const DEFAULT_SEGMENTS = 28;
const MOSS_BAND_COUNT = 3;
const SHOULDER_RING = 5;

const RADIAL_HARMONICS = [
  { k: 2, amp: 0.45, phase: 0.35 },
  { k: 3, amp: 0.25, phase: -0.8 },
  { k: 5, amp: 0.18, phase: 1.9 },
  { k: 7, amp: 0.12, phase: -2.4 },
];

const VERTICAL_HARMONICS = [
  { k: 3, amp: 0.45, phase: 0.0, step: 0.6 },
  { k: 5, amp: 0.28, phase: 1.1, step: -0.45 },
  { k: 7, amp: 0.17, phase: -0.7, step: 0.3 },
  { k: 2, amp: 0.1, phase: 0.0, step: 0.15 },
];

const RING_PROFILE = [
  { radius: 0.0, z: 0.0, rAmp: 0.0, zAmp: 0.0 },
  { radius: 0.56, z: -0.045, rAmp: 0.03, zAmp: 0.012 },
  { radius: 0.7, z: -0.1, rAmp: 0.045, zAmp: 0.02 },
  { radius: 0.85, z: -0.185, rAmp: 0.055, zAmp: 0.03 },
  { radius: 0.975, z: -0.3, rAmp: 0.062, zAmp: 0.042 },
  { radius: 1.018, z: -0.46, rAmp: 0.05, zAmp: 0.05 },
  { radius: 1.01, z: -0.6, rAmp: 0.045, zAmp: 0.045 },
  { radius: 0.75, z: -0.71, rAmp: 0.04, zAmp: 0.035 },
  { radius: 0.42, z: -0.79, rAmp: 0.035, zAmp: 0.025 },
];

const radialRidge = (theta) => {
  let v = 0;
  for (let i = 0; i < RADIAL_HARMONICS.length; i++) {
    const h = RADIAL_HARMONICS[i];
    v += h.amp * Math.cos(h.k * theta + h.phase);
  }
  return v;
};

const verticalRidge = (theta, ring) => {
  let v = 0;
  for (let i = 0; i < VERTICAL_HARMONICS.length; i++) {
    const h = VERTICAL_HARMONICS[i];
    v += h.amp * Math.cos(h.k * theta + h.phase + h.step * ring);
  }
  return v;
};

const ringRadius = (ring, theta) => ring.radius * (1 + ring.rAmp * radialRidge(theta));
const ringHeight = (ring, theta, index) => ring.z + ring.zAmp * verticalRidge(theta, index);
const capCircumradius = (segments) => PLATEAU_RADIUS / Math.cos(Math.PI / segments);

export const MOUNTAIN_SPECS = {
  summitPlateauRadius: PLATEAU_RADIUS,
  outerRadius: 1.05,
  minZ: APEX_Z,
  maxZ: 0,
  segments: DEFAULT_SEGMENTS,
  ringCount: RING_PROFILE.length,
  mossBandCount: MOSS_BAND_COUNT,
  materialRock: 0,
  materialMoss: 1,
  rings: RING_PROFILE,
  pines: [
    { x: 0.570657, y: 0.185446, scale: 0.115, rotZ: 0.6 },
    { x: 0.023731, y: 0.679586, scale: 0.105, rotZ: 2.1 },
    { x: -0.262904, y: 0.494451, scale: 0.098, rotZ: 3.6 },
    { x: -0.695467, y: 0.18635, scale: 0.11, rotZ: 5.0 },
  ],
  boulders: [
    { x: 0.404956, y: 0.482607, scale: 0.072, rotZ: 0.9 },
    { x: -0.398343, y: 0.334333, scale: 0.064, rotZ: 2.7 },
    { x: -0.563816, y: -0.205212, scale: 0.068, rotZ: 4.4 },
  ],
};

/**
 * Analytic Z elevation on the island's upper surface.
 * Returns exactly 0 across the flat summit disc (r <= 0.44) so the lighthouse sits flush.
 */
export function sampleMountainZ(x, y) {
  const r = Math.hypot(x, y);
  if (!(r > PLATEAU_RADIUS)) return 0;

  const theta = Math.atan2(y, x);
  const rimRadius = capCircumradius(DEFAULT_SEGMENTS);

  for (let i = 0; i < RING_PROFILE.length - 1; i++) {
    const upper = RING_PROFILE[i];
    const lower = RING_PROFILE[i + 1];
    const rUpper = i === 0 ? rimRadius : ringRadius(upper, theta);
    const rLower = ringRadius(lower, theta);
    if (rLower <= rUpper) break;
    if (r <= rLower) {
      const t = Math.min(1, Math.max(0, (r - rUpper) / (rLower - rUpper)));
      const zUpper = ringHeight(upper, theta, i + 1);
      const zLower = ringHeight(lower, theta, i + 2);
      return zUpper + t * (zLower - zUpper);
    }
  }
  return ringHeight(RING_PROFILE[SHOULDER_RING], theta, SHOULDER_RING + 1);
}

/**
 * Generate a closed, watertight, outward-CCW faceted coastal mountain island mesh.
 * Slot 0 = dark slate rock (`BeaconRock`), Slot 1 = Beacon pine green crown (`BeaconMoss`).
 *
 * @returns {{ positions: Float32Array, face_vertices: Int32Array, face_sizes: Int32Array, material_indices: Int32Array }}
 */
export function generateMountainMeshData(opts = {}) {
  const segments = Math.max(3, Math.floor(opts.segments ?? DEFAULT_SEGMENTS));
  const rimRadius = capCircumradius(segments);

  const rings = RING_PROFILE.map((ring, i) => (i === 0 ? { ...ring, radius: rimRadius } : ring));
  const ringCount = rings.length;
  const vertexCount = 1 + ringCount * segments + 1;
  const hub = 0;
  const apex = vertexCount - 1;

  const positions = new Float32Array(vertexCount * 3);
  positions[hub * 3] = 0;
  positions[hub * 3 + 1] = 0;
  positions[hub * 3 + 2] = 0;

  const vertexAt = (ring, j) => 1 + ring * segments + (((j % segments) + segments) % segments);

  for (let i = 0; i < ringCount; i++) {
    const ring = rings[i];
    for (let j = 0; j < segments; j++) {
      const theta = (TAU * j) / segments;
      const radius = ringRadius(ring, theta);
      const k = (1 + i * segments + j) * 3;
      positions[k] = radius * Math.cos(theta);
      positions[k + 1] = radius * Math.sin(theta);
      positions[k + 2] = ringHeight(ring, theta, i + 1);
    }
  }
  positions[apex * 3] = 0;
  positions[apex * 3 + 1] = 0;
  positions[apex * 3 + 2] = APEX_Z;

  const faces = [];

  // 1. Flat summit cap (normal +Z, Beacon moss)
  for (let j = 0; j < segments; j++) {
    faces.push([hub, vertexAt(0, j), vertexAt(0, j + 1), MOUNTAIN_SPECS.materialMoss]);
  }

  // 2. Ring bands split cleanly into outward CCW triangles
  for (let i = 0; i < ringCount - 1; i++) {
    const material = i < MOSS_BAND_COUNT ? MOUNTAIN_SPECS.materialMoss : MOUNTAIN_SPECS.materialRock;
    for (let j = 0; j < segments; j++) {
      const a0 = vertexAt(i, j);
      const a1 = vertexAt(i, j + 1);
      const b0 = vertexAt(i + 1, j);
      const b1 = vertexAt(i + 1, j + 1);
      faces.push([a0, b0, b1, material]);
      faces.push([a0, b1, a1, material]);
    }
  }

  // 3. Tapered floating rock underside fan (normal -Z, dark slate rock)
  for (let j = 0; j < segments; j++) {
    faces.push([apex, vertexAt(ringCount - 1, j + 1), vertexAt(ringCount - 1, j), MOUNTAIN_SPECS.materialRock]);
  }

  const faceCount = faces.length;
  const face_vertices = new Int32Array(faceCount * 3);
  const face_sizes = new Int32Array(faceCount);
  const material_indices = new Int32Array(faceCount);
  for (let i = 0; i < faceCount; i++) {
    const f = faces[i];
    face_vertices[i * 3] = f[0];
    face_vertices[i * 3 + 1] = f[1];
    face_vertices[i * 3 + 2] = f[2];
    face_sizes[i] = 3;
    material_indices[i] = f[3];
  }

  return { positions, face_vertices, face_sizes, material_indices };
}

function addTieredPine(D, C, bpy, materials, { name, x, y, scale, rotZ, parent }) {
  const baseZ = sampleMountainZ(x, y) - 0.02;
  const pineRoot = D.objects.new(name, null);
  pineRoot.location = [x, y, baseZ];
  pineRoot.rotation_euler = [0, 0, rotZ];
  pineRoot.parent = parent;
  C.scene.collection.objects.link(pineRoot);

  // Dark trunk cylinder rooted into the slope
  const trunkH = scale * 0.7;
  bpy.ops.mesh.primitive_cylinder_add({
    vertices: 6,
    radius: scale * 0.16,
    depth: trunkH,
    location: [0, 0, trunkH * 0.5],
  });
  const trunk = C.active_object;
  trunk.name = `${name}_Trunk`;
  trunk.data.name = trunk.name;
  trunk.data.shade_flat();
  trunk.data.materials.append(materials.iron);
  trunk.parent = pineRoot;

  // Three crisp faceted foliage cones in alternating Beacon pine/moss greens
  const tiers = [
    { z: scale * 0.95, r: scale * 0.85, h: scale * 1.1, mat: materials.pineDark },
    { z: scale * 1.55, r: scale * 0.66, h: scale * 0.95, mat: materials.moss },
    { z: scale * 2.08, r: scale * 0.44, h: scale * 0.8, mat: materials.pineLight },
  ];
  tiers.forEach((tier, idx) => {
    bpy.ops.mesh.primitive_cone_add({
      vertices: 7,
      radius1: tier.r,
      radius2: 0.004,
      depth: tier.h,
      location: [0, 0, tier.z],
      rotation: [0, 0, idx * 0.45],
    });
    const cone = C.active_object;
    cone.name = `${name}_Tier${idx}`;
    cone.data.name = cone.name;
    cone.data.shade_flat();
    cone.data.materials.append(tier.mat);
    cone.parent = pineRoot;
  });

  return pineRoot;
}

function addBoulder(C, bpy, materials, { name, x, y, scale, rotZ, parent }) {
  const baseZ = sampleMountainZ(x, y) - scale * 0.25;
  bpy.ops.mesh.primitive_ico_sphere_add({
    subdivisions: 1,
    radius: scale,
    location: [x, y, baseZ + scale * 0.55],
    rotation: [0.25, -0.18, rotZ],
  });
  const ob = C.active_object;
  ob.name = name;
  ob.data.name = name;
  ob.scale = [1.2, 0.92, 0.68];
  ob.data.shade_flat();
  ob.data.materials.append(materials.rock);
  ob.parent = parent;
  return ob;
}

/**
 * Build the freestanding sculpted coastal mountain headland, 4 pines, and 3 boulders in Blender.
 * @returns {Promise<{ root: object, island: object, pines: object[], boulders: object[] }>}
 */
export async function buildMountain(D, C, bpy, bulk, materials, opts = {}) {
  const root = D.objects.new("MountainRoot", null);
  root.empty_display_type = "PLAIN_AXES";
  root.empty_display_size = 0.2;
  C.scene.collection.objects.link(root);

  const mesh = D.meshes.new("MountainIsland");
  const island = D.objects.new("MountainIsland", mesh);
  island.parent = root;
  C.scene.collection.objects.link(island);

  // Append material slots BEFORE upload: slot 0 = rock, slot 1 = moss
  island.data.materials.append(materials.rock);
  island.data.materials.append(materials.moss);

  const data = generateMountainMeshData(opts);
  await bulk.mesh_upload({
    object: island.name,
    positions: data.positions,
    face_vertices: data.face_vertices,
    face_sizes: data.face_sizes,
    material_indices: data.material_indices,
  });
  island.data.shade_flat();

  const pines = MOUNTAIN_SPECS.pines.map((spec, idx) =>
    addTieredPine(D, C, bpy, materials, { name: `Pine_${idx}`, ...spec, parent: root })
  );

  const boulders = MOUNTAIN_SPECS.boulders.map((spec, idx) =>
    addBoulder(C, bpy, materials, { name: `Boulder_${idx}`, ...spec, parent: root })
  );

  C.view_layer.update();
  return { root, island, pines, boulders };
}
