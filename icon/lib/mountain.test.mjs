import test from "node:test";
import assert from "node:assert/strict";
import { MOUNTAIN_SPECS, sampleMountainZ, generateMountainMeshData } from "./mountain.js";

function signedTetraVolume(positions, i0, i1, i2) {
  const ax = positions[i0 * 3], ay = positions[i0 * 3 + 1], az = positions[i0 * 3 + 2];
  const bx = positions[i1 * 3], by = positions[i1 * 3 + 1], bz = positions[i1 * 3 + 2];
  const cx = positions[i2 * 3], cy = positions[i2 * 3 + 1], cz = positions[i2 * 3 + 2];
  const crossX = by * cz - bz * cy;
  const crossY = bz * cx - bx * cz;
  const crossZ = bx * cy - by * cx;
  return (ax * crossX + ay * crossY + az * crossZ) / 6;
}

test("generateMountainMeshData produces a watertight, outward-wound faceted headland with flat z=0 summit", () => {
  const { positions, face_vertices, face_sizes, material_indices } = generateMountainMeshData();

  assert.ok(positions instanceof Float32Array);
  assert.ok(face_vertices instanceof Int32Array);
  assert.ok(face_sizes instanceof Int32Array);
  assert.ok(material_indices instanceof Int32Array);
  assert.equal(material_indices.length, face_sizes.length);

  const vertexCount = positions.length / 3;
  assert.ok(Number.isInteger(vertexCount) && vertexCount > 0);

  let minZ = Infinity;
  let maxZ = -Infinity;
  for (let i = 0; i < vertexCount; i++) {
    const x = positions[i * 3];
    const y = positions[i * 3 + 1];
    const z = positions[i * 3 + 2];
    assert.ok(Number.isFinite(x) && Number.isFinite(y) && Number.isFinite(z), `non-finite vertex ${i}`);
    minZ = Math.min(minZ, z);
    maxZ = Math.max(maxZ, z);
  }

  assert.ok(Math.abs(maxZ - 0) < 1e-5, `expected flat summit maxZ ~ 0, got ${maxZ}`);
  assert.ok(minZ >= -0.95 && minZ <= -0.65, `expected minZ in [-0.95, -0.65], got ${minZ}`);

  // Half-edge manifold check + signed volume + material slot check
  const directedEdges = new Map();
  let signedVolume = 0;
  let rockFaces = 0;
  let mossFaces = 0;
  let cursor = 0;

  for (let f = 0; f < face_sizes.length; f++) {
    const n = face_sizes[f];
    assert.ok(n === 3 || n === 4, `unexpected face size ${n}`);
    const matIdx = material_indices[f];
    assert.ok(matIdx === 0 || matIdx === 1, `unexpected material index ${matIdx}`);
    if (matIdx === 0) rockFaces++;
    if (matIdx === 1) mossFaces++;

    // Every flat top-plateau face (all vertices at z == 0) must be moss (material 1)
    let allTop = true;
    for (let k = 0; k < n; k++) {
      const u = face_vertices[cursor + k];
      const v = face_vertices[cursor + ((k + 1) % n)];
      assert.ok(u >= 0 && u < vertexCount, `out-of-range vertex ${u}`);
      if (Math.abs(positions[u * 3 + 2]) > 1e-5) allTop = false;
      const key = `${u}->${v}`;
      assert.equal(directedEdges.has(key), false, `duplicate directed half-edge ${key}`);
      directedEdges.set(key, true);
    }
    if (allTop) {
      assert.equal(matIdx, 1, `summit plateau face ${f} should use moss material (1)`);
    }

    const i0 = face_vertices[cursor];
    for (let k = 1; k + 1 < n; k++) {
      signedVolume += signedTetraVolume(positions, i0, face_vertices[cursor + k], face_vertices[cursor + k + 1]);
    }
    cursor += n;
  }

  assert.equal(cursor, face_vertices.length);
  for (const key of directedEdges.keys()) {
    const [u, v] = key.split("->");
    assert.ok(directedEdges.has(`${v}->${u}`), `missing reverse half-edge for ${key}`);
  }
  assert.ok(rockFaces > 0 && mossFaces > 0, `expected both rock (${rockFaces}) and moss (${mossFaces}) faces`);
  assert.ok(signedVolume > 0.5, `expected positive outward volume > 0.5, got ${signedVolume}`);
});

test("sampleMountainZ keeps summit flat at z=0 and seats all pines and boulders cleanly outside plinth", () => {
  assert.equal(sampleMountainZ(0, 0), 0);
  assert.equal(sampleMountainZ(0.35, 0), 0);

  assert.equal(MOUNTAIN_SPECS.pines.length, 4);
  assert.equal(MOUNTAIN_SPECS.boulders.length, 3);

  for (const [label, list] of [["pine", MOUNTAIN_SPECS.pines], ["boulder", MOUNTAIN_SPECS.boulders]]) {
    for (const item of list) {
      const r = Math.hypot(item.x, item.y);
      const z = sampleMountainZ(item.x, item.y);
      assert.ok(r > 0.42, `${label} at (${item.x}, ${item.y}) intrudes into plinth (r=${r.toFixed(3)})`);
      assert.ok(z > -0.22 && z <= 0, `${label} at (${item.x}, ${item.y}) has out-of-range crown z=${z.toFixed(3)}`);
    }
  }
});
