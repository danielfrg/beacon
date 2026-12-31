import test from "node:test";
import assert from "node:assert/strict";
import { clamp01, smoothstep, lift, wave, loopAngle, loopPulse } from "./curves.js";

test("clamp01 clamps out-of-range inputs and preserves [0, 1]", () => {
  assert.equal(clamp01(-0.5), 0);
  assert.equal(clamp01(0), 0);
  assert.equal(clamp01(0.5), 0.5);
  assert.equal(clamp01(1), 1);
  assert.equal(clamp01(1.5), 1);
});

test("smoothstep evaluates smoothly and guards degenerate edge0 === edge1", () => {
  assert.equal(smoothstep(0, 1, -0.2), 0);
  assert.equal(smoothstep(0, 1, 0), 0);
  assert.equal(smoothstep(0, 1, 0.5), 0.5);
  assert.equal(smoothstep(0, 1, 1), 1);
  assert.equal(smoothstep(0, 1, 1.5), 1);
  assert.equal(smoothstep(0.5, 0.5, 0.4), 0);
  assert.equal(smoothstep(0.5, 0.5, 0.5), 1);
  assert.equal(smoothstep(0.5, 0.5, 0.6), 1);
});

test("lift creates a symmetric 0 -> 1 -> 0 envelope", () => {
  assert.equal(lift(0.05, 0.1, 0.3, 0.7, 0.9), 0);
  assert.equal(lift(0.5, 0.1, 0.3, 0.7, 0.9), 1);
  assert.equal(lift(0.95, 0.1, 0.3, 0.7, 0.9), 0);
  assert.ok(Math.abs(lift(0.2, 0.1, 0.3, 0.7, 0.9) - lift(0.8, 0.1, 0.3, 0.7, 0.9)) < 1e-12);
});

test("wave is normalized in [0, 1] and periodic across t in [0, 1]", () => {
  assert.ok(Math.abs(wave(0, 2, 0) - wave(1, 2, 0)) < 1e-12);
  for (let i = 0; i <= 48; i++) {
    const val = wave(i / 48, 2, 0.3);
    assert.ok(val >= -1e-12 && val <= 1 + 1e-12, `wave out of bounds: ${val}`);
  }
});

test("loopAngle wraps seamlessly at frame 49 with no duplicate frame 48 stutter", () => {
  assert.equal(loopAngle(1, 48), 0);
  assert.ok(Math.abs(loopAngle(25, 48) - Math.PI) < 1e-12);
  assert.ok(Math.abs(loopAngle(49, 48) - 2 * Math.PI) < 1e-12);
  const expectedFrame48 = (47 / 48) * 2 * Math.PI;
  assert.ok(Math.abs(loopAngle(48, 48) - expectedFrame48) < 1e-12);
  assert.ok(Math.abs((2 * Math.PI - loopAngle(48, 48)) - (2 * Math.PI / 48)) < 1e-12);
});

test("loopPulse wraps seamlessly between frame 1 and frame 49 within [min, max]", () => {
  const first = loopPulse(1, 48, 0.85, 1.15, 2);
  const wrap = loopPulse(49, 48, 0.85, 1.15, 2);
  assert.ok(Math.abs(first - wrap) < 1e-9, `Expected wrap match, got ${first} vs ${wrap}`);
  for (let f = 1; f <= 48; f++) {
    const v = loopPulse(f, 48, 0.85, 1.15, 2);
    assert.ok(v >= 0.85 - 1e-12 && v <= 1.15 + 1e-12, `frame ${f} out of bounds: ${v}`);
  }
});
