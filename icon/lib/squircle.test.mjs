import test from "node:test";
import assert from "node:assert/strict";
import { generateSquircleMeshData } from "./squircle.js";

function signedTetraVolume(positions, i0, i1, i2) {
  const ax = positions[i0 * 3], ay = positions[i0 * 3 + 1], az = positions[i0 * 3 + 2];
  const bx = positions[i1 * 3], by = positions[i1 * 3 + 1], bz = positions[i1 * 3 + 2];
  const cx = positions[i2 * 3], cy = positions[i2 * 3 + 1], cz = positions[i2 * 3 + 2];
  const crossX = by * cz - bz * cy;
  const crossY = bz * cx - bx * cz;
  const crossZ = bx * cy - by * cx;
  return (ax * crossX + ay * crossY + az * crossZ) / 6;
}

test("generateSquircleMeshData returns finite, bounded, watertight outward-wound mesh", () => {
  const opts = {
    halfSize: 1.0,
    thickness: 0.28,
    bevel: 0.08,
    exponent: 4.5,
    ringSteps: 96,
    bevelSteps: 6,
  };
  const { positions, face_vertices, face_sizes } = generateSquircleMeshData(opts);

  assert.ok(positions instanceof Float32Array);
  assert.ok(face_vertices instanceof Int32Array);
  assert.ok(face_sizes instanceof Int32Array);

  const vertexCount = positions.length / 3;
  assert.ok(Number.isInteger(vertexCount) && vertexCount > 0);

  let maxAbsX = 0;
  let maxAbsY = 0;
  let minZ = Infinity;
  let maxZ = -Infinity;
  for (let i = 0; i < vertexCount; i++) {
    const x = positions[i * 3];
    const y = positions[i * 3 + 1];
    const z = positions[i * 3 + 2];
    assert.ok(Number.isFinite(x) && Number.isFinite(y) && Number.isFinite(z), `non-finite vertex ${i}`);
    maxAbsX = Math.max(maxAbsX, Math.abs(x));
    maxAbsY = Math.max(maxAbsY, Math.abs(y));
    minZ = Math.min(minZ, z);
    maxZ = Math.max(maxZ, z);
  }

  assert.ok(Math.abs(maxZ - 0) < 1e-5, `expected maxZ ~ 0, got ${maxZ}`);
  assert.ok(Math.abs(minZ - -opts.thickness) < 1e-5, `expected minZ ~ ${-opts.thickness}, got ${minZ}`);
  assert.ok(Math.abs(maxAbsX - opts.halfSize) < 1e-3, `expected maxAbsX ~ ${opts.halfSize}, got ${maxAbsX}`);
  assert.ok(Math.abs(maxAbsY - opts.halfSize) < 1e-3, `expected maxAbsY ~ ${opts.halfSize}, got ${maxAbsY}`);

  let totalCorners = 0;
  let signedVolume = 0;
  let cursor = 0;
  for (let f = 0; f < face_sizes.length; f++) {
    const n = face_sizes[f];
    assert.ok(n === 3 || n === 4, `unexpected face size ${n}`);
    totalCorners += n;
    for (let k = 0; k < n; k++) {
      const idx = face_vertices[cursor + k];
      assert.ok(idx >= 0 && idx < vertexCount, `out-of-range vertex index ${idx}`);
    }
    const i0 = face_vertices[cursor];
    for (let k = 1; k + 1 < n; k++) {
      signedVolume += signedTetraVolume(positions, i0, face_vertices[cursor + k], face_vertices[cursor + k + 1]);
    }
    cursor += n;
  }

  assert.equal(totalCorners, face_vertices.length);
  assert.ok(signedVolume > 0.5, `expected positive outward volume > 0.5, got ${signedVolume}`);
});
