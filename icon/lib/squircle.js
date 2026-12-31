/**
 * Procedural 3D squircle (superellipse) app-icon tile with pillowed bevels.
 * Pure mesh generator `generateSquircleMeshData` has zero Blender imports so it can be unit-tested in Node.
 */

/**
 * Generate a closed, outward-wound (CCW) 3D squircle tile mesh.
 * Top flat face sits at z = 0 (contact plane for the lighthouse); bottom flat face sits at z = -thickness.
 *
 * @param {object} [opts]
 * @param {number} [opts.halfSize=1.0] - Outer half-width/half-height of the squircle tile.
 * @param {number} [opts.thickness=0.28] - Total tile thickness along -Z.
 * @param {number} [opts.bevel=0.08] - Quarter-circle pillow bevel radius on top and bottom rims.
 * @param {number} [opts.exponent=4.5] - Superellipse exponent (|x|^n + |y|^n = r^n).
 * @param {number} [opts.ringSteps=96] - Perimeter vertices per ring.
 * @param {number} [opts.bevelSteps=6] - Subdivision steps along each bevel quarter-arc.
 * @param {boolean} [opts.triangulate=false] - Emit triangles instead of quads on the bevel/wall skirt.
 * @returns {{ positions: Float32Array, face_vertices: Int32Array, face_sizes: Int32Array }}
 */
export function generateSquircleMeshData({
  halfSize = 1.0,
  thickness = 0.28,
  bevel = 0.08,
  exponent = 4.5,
  ringSteps = 96,
  bevelSteps = 6,
  triangulate = false,
} = {}) {
  const EPS = 1e-12;

  const H = Math.max(Math.abs(halfSize), 1e-6);
  const T = Math.max(Math.abs(thickness), 1e-6);
  const n = Math.max(Math.abs(exponent), 1e-3);
  const R = Math.max(3, Math.floor(ringSteps) || 0);
  const B = Math.max(1, Math.floor(bevelSteps) || 0);
  const b = Math.min(Math.abs(bevel) || 0, 0.5 * T, 0.5 * H);

  const e = 2 / n;
  const sp = (v) => (v === 0 ? 0 : Math.sign(v) * Math.pow(Math.abs(v), e));

  // Profile rings (scale, z) ordered strictly top -> bottom
  const rings = [];
  const pushRing = (s, z) => {
    const p = rings[rings.length - 1];
    if (p && Math.abs(p.s - s) < EPS && Math.abs(p.z - z) < EPS) return;
    rings.push({ s, z });
  };

  const rTop = H - b;
  pushRing(rTop, 0);

  if (b > 1e-9) {
    const half = Math.PI / (2 * B);
    for (let i = 1; i <= B; i++) {
      const phi = i * half;
      pushRing(rTop + b * Math.sin(phi), -b + b * Math.cos(phi));
    }
    if (T - 2 * b > 1e-9) pushRing(H, -(T - b));
    for (let i = B - 1; i >= 1; i--) {
      const phi = i * half;
      pushRing(rTop + b * Math.sin(phi), -T + b - b * Math.cos(phi));
    }
    pushRing(rTop, -T);
  } else {
    pushRing(H, -T);
  }

  const nRings = rings.length;
  const vCount = 1 + nRings * R + 1;
  const TOP_C = 0;
  const BOT_C = vCount - 1;
  const vid = (ring, k) => 1 + ring * R + k;

  const positions = new Float32Array(vCount * 3);
  const TWO_PI = Math.PI * 2;
  const ux = new Float64Array(R);
  const uy = new Float64Array(R);
  for (let k = 0; k < R; k++) {
    const a = (k / R) * TWO_PI;
    ux[k] = sp(Math.cos(a));
    uy[k] = sp(Math.sin(a));
  }

  positions[0] = 0;
  positions[1] = 0;
  positions[2] = 0;
  for (let j = 0; j < nRings; j++) {
    const { s, z } = rings[j];
    for (let k = 0; k < R; k++) {
      const o = vid(j, k) * 3;
      positions[o] = s * ux[k];
      positions[o + 1] = s * uy[k];
      positions[o + 2] = z;
    }
  }
  positions[BOT_C * 3] = 0;
  positions[BOT_C * 3 + 1] = 0;
  positions[BOT_C * 3 + 2] = -T;

  const faceCount = 2 * R + (nRings - 1) * R * (triangulate ? 2 : 1);
  const idxCount = 2 * R * 3 + (nRings - 1) * R * (triangulate ? 6 : 4);
  const face_sizes = new Int32Array(faceCount);
  const face_vertices = new Int32Array(idxCount);

  let fp = 0;
  let fi = 0;

  // 1) Top cap (+Z normal)
  for (let k = 0; k < R; k++) {
    const k2 = (k + 1) % R;
    face_vertices[fp++] = TOP_C;
    face_vertices[fp++] = vid(0, k);
    face_vertices[fp++] = vid(0, k2);
    face_sizes[fi++] = 3;
  }

  // 2) Bevel + vertical wall skirt (outward radial normal)
  for (let j = 0; j < nRings - 1; j++) {
    for (let k = 0; k < R; k++) {
      const k2 = (k + 1) % R;
      const a = vid(j, k);
      const q = vid(j + 1, k);
      const c = vid(j + 1, k2);
      const d = vid(j, k2);
      if (triangulate) {
        face_vertices[fp++] = a;
        face_vertices[fp++] = q;
        face_vertices[fp++] = c;
        face_sizes[fi++] = 3;
        face_vertices[fp++] = a;
        face_vertices[fp++] = c;
        face_vertices[fp++] = d;
        face_sizes[fi++] = 3;
      } else {
        face_vertices[fp++] = a;
        face_vertices[fp++] = q;
        face_vertices[fp++] = c;
        face_vertices[fp++] = d;
        face_sizes[fi++] = 4;
      }
    }
  }

  // 3) Bottom cap (-Z normal, reversed winding)
  const last = nRings - 1;
  for (let k = 0; k < R; k++) {
    const k2 = (k + 1) % R;
    face_vertices[fp++] = BOT_C;
    face_vertices[fp++] = vid(last, k2);
    face_vertices[fp++] = vid(last, k);
    face_sizes[fi++] = 3;
  }

  return { positions, face_vertices, face_sizes };
}

/**
 * Create the `IconTile` mesh object in Blender via Baku's `bulk.mesh_upload`.
 * @returns {Promise<object>} The created Blender Object (`IconTile`).
 */
export async function buildSquircle(D, C, bulk, materials, opts = {}) {
  const mesh = D.meshes.new("IconTileMesh");
  const ob = D.objects.new("IconTile", mesh);
  C.scene.collection.objects.link(ob);

  const data = generateSquircleMeshData(opts);
  await bulk.mesh_upload({
    object: ob.name,
    positions: data.positions,
    face_vertices: data.face_vertices,
    face_sizes: data.face_sizes,
  });

  ob.data.shade_smooth();
  ob.data.materials.append(materials.tile);
  C.view_layer.update();
  return ob;
}
