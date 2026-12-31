/**
 * Pure deterministic animation curve helpers for Beacon's 3D icon studio.
 * Zero Blender/Node imports so these run identically in `node --test` and Baku Psychoscript.
 */

const TAU = Math.PI * 2;

/**
 * Clamp a number to the closed unit interval [0, 1].
 * @param {number} x
 * @returns {number}
 */
export function clamp01(x) {
  return x < 0 ? 0 : x > 1 ? 1 : x;
}

/**
 * C1 Hermite smoothstep ramp from 0 to 1 across [edge0, edge1].
 * Reversed edges (edge1 < edge0) produce a descending ramp.
 * Degenerate edge0 === edge1 returns `x < edge0 ? 0 : 1`.
 * @param {number} edge0
 * @param {number} edge1
 * @param {number} x
 * @returns {number}
 */
export function smoothstep(edge0, edge1, x) {
  if (edge0 === edge1) return x < edge0 ? 0 : 1;
  const t = clamp01((x - edge0) / (edge1 - edge0));
  return t * t * (3 - 2 * t);
}

/**
 * Smooth 0 -> 1 -> 0 envelope (rise over [inStart, inEnd], hold, fall over [outStart, outEnd]).
 * @param {number} t
 * @param {number} inStart
 * @param {number} inEnd
 * @param {number} outStart
 * @param {number} outEnd
 * @returns {number}
 */
export function lift(t, inStart, inEnd, outStart, outEnd) {
  return smoothstep(inStart, inEnd, t) * (1 - smoothstep(outStart, outEnd, t));
}

/**
 * Normalized [0, 1] periodic sine wave across t in [0, 1].
 * Seamless at t = 0 and t = 1 whenever `cycles` is an integer.
 * @param {number} t
 * @param {number} [cycles=1]
 * @param {number} [phase=0] - Phase offset in radians.
 * @returns {number}
 */
export function wave(t, cycles = 1, phase = 0) {
  return 0.5 + 0.5 * Math.sin(TAU * cycles * t + phase);
}

/**
 * Seamless 360-degree loop rotation angle in radians.
 * Frame `startFrame` (1) -> 0, frame `startFrame + totalFrames - 1` (48) -> (47/48) * 2π,
 * frame `startFrame + totalFrames` (49) -> 2π so rendering frames 1..48 loops without stutter.
 * @param {number} frame
 * @param {number} [totalFrames=48]
 * @param {number} [startFrame=1]
 * @returns {number}
 */
export function loopAngle(frame, totalFrames = 48, startFrame = 1) {
  if (!(totalFrames > 0)) return 0;
  return TAU * ((frame - startFrame) / totalFrames);
}

/**
 * Seamless periodic float pulse in [min, max] whose value and slope match at frame 1 and frame totalFrames + 1.
 * @param {number} frame
 * @param {number} [totalFrames=48]
 * @param {number} [min=0.85]
 * @param {number} [max=1.15]
 * @param {number} [cycles=2]
 * @returns {number}
 */
export function loopPulse(frame, totalFrames = 48, min = 0.85, max = 1.15, cycles = 2) {
  if (!(totalFrames > 0)) return min;
  const t = (frame - 1) / totalFrames;
  return min + (max - min) * wave(t, cycles, -Math.PI / 2);
}
