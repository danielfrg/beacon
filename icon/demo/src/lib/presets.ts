export type FrameMode = "free" | "square" | "squircle";
export type CameraPreset = "hero" | "lantern" | "front" | "low" | "top";

export interface StudioConfig {
  presetName: string;
  background: string;
  frameMode: FrameMode;
  // Top "moon" directional light (spherical coordinates in degrees)
  moonIntensity: number;
  moonAzimuth: number;
  moonElevation: number;
  moonColor: string;
  // Supporting studio lights
  rimIntensity: number;
  ambientIntensity: number;
  // Lantern, beam, doorway
  playing: boolean;
  speed: number;
  beamAngleDeg: number;
  lanternIntensity: number;
  beamIntensity: number;
  doorIntensity: number;
  showBeam: boolean;
  showSpot: boolean;
  // Bloom ("gloom") & exposure
  bloomEnabled: boolean;
  bloomStrength: number;
  bloomRadius: number;
  bloomThreshold: number;
  exposure: number;
  // Camera
  autoOrbit: boolean;
}

export const MOON_SWATCHES = [
  { label: "Moon Blue", hex: "#b8d4ff" },
  { label: "Crisp White", hex: "#ffffff" },
  { label: "Warm Gold", hex: "#ffd99c" },
  { label: "Blood Tint", hex: "#ff6b7e" },
] as const;

export const BG_SWATCHES = [
  { label: "Carbon", hex: "#080808" },
  { label: "Midnight", hex: "#1b2438" },
  { label: "Obsidian", hex: "#141414" },
  { label: "Light Sand", hex: "#ece3da" },
] as const;

export const PRESETS: Record<string, StudioConfig> = {
  moonlit: {
    presetName: "Moonlit Carbon",
    background: "#080808",
    frameMode: "squircle",
    moonIntensity: 2.6,
    moonAzimuth: 28,
    moonElevation: 72,
    moonColor: "#b8d4ff",
    rimIntensity: 1.9,
    ambientIntensity: 0.35,
    playing: true,
    speed: 1.0,
    beamAngleDeg: 52,
    lanternIntensity: 3.1,
    beamIntensity: 1.1,
    doorIntensity: 2.0,
    showBeam: true,
    showSpot: true,
    bloomEnabled: true,
    bloomStrength: 0.58,
    bloomRadius: 0.48,
    bloomThreshold: 0.85,
    exposure: 1.08,
    autoOrbit: false,
  },
  midnight: {
    presetName: "Midnight Icon",
    background: "#1b2438",
    frameMode: "squircle",
    moonIntensity: 2.4,
    moonAzimuth: -35,
    moonElevation: 68,
    moonColor: "#ffffff",
    rimIntensity: 2.2,
    ambientIntensity: 0.5,
    playing: false,
    speed: 1.0,
    beamAngleDeg: 55,
    lanternIntensity: 3.4,
    beamIntensity: 1.25,
    doorIntensity: 2.2,
    showBeam: true,
    showSpot: true,
    bloomEnabled: true,
    bloomStrength: 0.62,
    bloomRadius: 0.5,
    bloomThreshold: 0.82,
    exposure: 1.12,
    autoOrbit: false,
  },
  daylight: {
    presetName: "Daylight Sand",
    background: "#ece3da",
    frameMode: "squircle",
    moonIntensity: 3.4,
    moonAzimuth: 42,
    moonElevation: 64,
    moonColor: "#fff4e0",
    rimIntensity: 1.2,
    ambientIntensity: 1.05,
    playing: false,
    speed: 1.0,
    beamAngleDeg: 48,
    lanternIntensity: 2.4,
    beamIntensity: 0.85,
    doorIntensity: 1.4,
    showBeam: true,
    showSpot: false,
    bloomEnabled: true,
    bloomStrength: 0.28,
    bloomRadius: 0.35,
    bloomThreshold: 1.05,
    exposure: 1.0,
    autoOrbit: false,
  },
};

export const CAMERA_PRESETS: Record<CameraPreset, { label: string; pos: [number, number, number]; target: [number, number, number] }> = {
  hero: { label: "Hero 3/4", pos: [0, 1.55, 5.1], target: [0, 0.24, 0] },
  lantern: { label: "Lantern #1", pos: [0.06, 1.1, 1.92], target: [0.02, 0.91, 0] },
  front: { label: "Icon Front", pos: [0, 0.65, 5.05], target: [0, 0.26, 0] },
  low: { label: "Low Cliff", pos: [1.65, 0.28, 4.75], target: [0, 0.3, 0] },
  top: { label: "High 3/4", pos: [0, 3.1, 4.1], target: [0, 0.16, 0] },
};

/**
 * Trace a continuous Apple-style superellipse (|x|^n + |y|^n = r^n, n = 4.6)
 * on a 2D canvas context for crisp transparent-corner app-icon PNG exports.
 */
export function traceSquirclePath(ctx: CanvasRenderingContext2D, size: number, inset = 0, exponent = 4.6, steps = 256): void {
  const half = size / 2 - inset;
  const cx = size / 2;
  const cy = size / 2;
  const p = 2 / exponent;

  ctx.beginPath();
  for (let i = 0; i <= steps; i++) {
    const a = (i / steps) * Math.PI * 2;
    const ca = Math.cos(a);
    const sa = Math.sin(a);
    const x = cx + Math.sign(ca) * Math.pow(Math.abs(ca), p) * half;
    const y = cy + Math.sign(sa) * Math.pow(Math.abs(sa), p) * half;
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  }
  ctx.closePath();
}
