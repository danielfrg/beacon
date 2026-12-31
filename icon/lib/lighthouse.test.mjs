import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LIGHTHOUSE_SPECS } from "./lighthouse.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const iconDir = path.resolve(__dirname, "..");

test("BeamCone clears GalleryDeck outer rim without intersecting", () => {
  const { beamRig, gallery } = LIGHTHOUSE_SPECS;
  const pitchRad = (beamRig.pitchDeg * Math.PI) / 180;
  const galleryOuterR = Math.max(gallery.rBottom, gallery.rTop);
  const d = galleryOuterR / Math.cos(pitchRad);
  const t = Math.max(0, (d - beamRig.coneNearOffset) / beamRig.coneLength);
  const centerZ = beamRig.centerZ + d * Math.sin(pitchRad);
  const coneR = beamRig.coneNearRadius + t * (beamRig.coneFarRadius - beamRig.coneNearRadius);
  const lowestZ = centerZ - coneR * Math.cos(pitchRad);

  assert.ok(
    lowestZ > gallery.z1 + 0.005,
    `BeamCone underside (${lowestZ.toFixed(4)}) clips GalleryDeck top (${gallery.z1})`
  );
});

test("BeamSpot sits outside LanternCore radius and its cone reaches IconTile", () => {
  const { beamRig, lanternCore } = LIGHTHOUSE_SPECS;
  const spotOffset = beamRig.spotRadialOffset ?? 0.14 * Math.cos((beamRig.pitchDeg * Math.PI) / 180);
  assert.ok(
    spotOffset > lanternCore.radius + 0.01,
    `BeamSpot radial offset (${spotOffset.toFixed(4)}) is inside LanternCore (${lanternCore.radius})`
  );

  const spotPitchDeg = beamRig.spotPitchDeg ?? beamRig.pitchDeg;
  const steepestDeg = Math.abs(spotPitchDeg) + beamRig.spotSizeDeg / 2;
  const hitRadius = spotOffset + beamRig.centerZ / Math.tan((steepestDeg * Math.PI) / 180);
  assert.ok(
    hitRadius < 0.92,
    `BeamSpot steepest ray misses IconTile flat top (hits z=0 at r=${hitRadius.toFixed(3)})`
  );
});

test("build.js fails on validation errors and checks BeamCone/GalleryDeck overlaps", () => {
  const src = fs.readFileSync(path.join(iconDir, "build.js"), "utf8");
  assert.match(src, /!validation\.ok|validation\.error_count\s*>\s*0/, "build.js must guard on validation errors");
  assert.match(src, /ba\.scene\.overlaps\(/, "build.js must run ba.scene.overlaps");
});

test("render-loop.sh traps INT and TERM signals to prevent leaked Baku daemons", () => {
  const src = fs.readFileSync(path.join(iconDir, "render-loop.sh"), "utf8");
  assert.match(src, /trap\s+['"][^'"]*['"]\s+INT/, "render-loop.sh must trap INT");
  assert.match(src, /trap\s+['"][^'"]*['"]\s+TERM/, "render-loop.sh must trap TERM");
});
