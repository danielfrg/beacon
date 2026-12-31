import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { LIGHTHOUSE_SPECS } from "./lighthouse.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const iconDir = path.resolve(__dirname, "..");

test("GalleryDeck flares outward (rTop > rBottom) and carries an 8-post handrail", () => {
  const { gallery, railing } = LIGHTHOUSE_SPECS;
  assert.ok(gallery.rTop > gallery.rBottom, `expected gallery flare rTop (${gallery.rTop}) > rBottom (${gallery.rBottom})`);
  assert.ok(railing, "expected LIGHTHOUSE_SPECS.railing to be defined");
  assert.equal(railing.postCount, 8);
  assert.ok(railing.railRadius + railing.railTubeRadius < gallery.rTop, "handrail must sit inside gallery deck lip");
});

test("Doorway has warm Beacon-gold DoorGlow seated deeply into BasePlinth with zero bottom gap", () => {
  const { doorway, doorGlow, plinth } = LIGHTHOUSE_SPECS;
  const doorBottomZ = doorway.centerZ - (doorway.height / 2) * Math.cos((doorway.tiltDeg * Math.PI) / 180);
  const glowBottomZ = doorGlow.centerZ - (doorGlow.height / 2) * Math.cos((doorGlow.tiltDeg * Math.PI) / 180);
  assert.ok(
    doorBottomZ <= plinth.z1 - 0.008,
    `Doorway bottom (${doorBottomZ.toFixed(4)}) is not seated cleanly into BasePlinth (${plinth.z1})`
  );
  assert.ok(
    glowBottomZ <= plinth.z1 - 0.008,
    `DoorGlow bottom (${glowBottomZ.toFixed(4)}) is not seated cleanly into BasePlinth (${plinth.z1})`
  );
});

test("BeamCone starts inside LanternCore (zero bulb gap) and clears GalleryRail and RoofCollar", () => {
  const { beamRig, railing, lanternCore, roofCollar } = LIGHTHOUSE_SPECS;
  assert.ok(
    beamRig.coneNearOffset < lanternCore.radius,
    `BeamCone near offset (${beamRig.coneNearOffset}) leaves a gap outside LanternCore (${lanternCore.radius})`
  );

  const pitchRad = (beamRig.pitchDeg * Math.PI) / 180;
  const railOuterR = railing.railRadius + railing.railTubeRadius;
  const railTopZ = railing.railZ + railing.railTubeRadius;
  const d = railOuterR / Math.cos(pitchRad);
  const t = Math.max(0, (d - beamRig.coneNearOffset) / beamRig.coneLength);
  const centerZ = beamRig.centerZ + d * Math.sin(pitchRad);
  const coneR = beamRig.coneNearRadius + t * (beamRig.coneFarRadius - beamRig.coneNearRadius);
  const lowestZ = centerZ - coneR * Math.cos(pitchRad);

  assert.ok(
    lowestZ > railTopZ + 0.015,
    `BeamCone underside (${lowestZ.toFixed(4)}) does not clear GalleryRail top (${railTopZ.toFixed(4)}) by >= 15 mm`
  );

  const dCollar = roofCollar.rBottom / Math.cos(pitchRad);
  const tCollar = Math.max(0, (dCollar - beamRig.coneNearOffset) / beamRig.coneLength);
  const collarTopZ = beamRig.centerZ + dCollar * Math.sin(pitchRad) + (beamRig.coneNearRadius + tCollar * (beamRig.coneFarRadius - beamRig.coneNearRadius)) * Math.cos(pitchRad);
  assert.ok(
    collarTopZ < roofCollar.z0 - 0.01,
    `BeamCone top (${collarTopZ.toFixed(4)}) clips RoofCollar bottom (${roofCollar.z0})`
  );
});

test("BeamSpot sits outside GalleryDeck radius and sweeps a pool across the mountain crown", () => {
  const { beamRig, gallery } = LIGHTHOUSE_SPECS;
  assert.ok(
    beamRig.spotRadialOffset > gallery.rTop + 0.01,
    `BeamSpot radial offset (${beamRig.spotRadialOffset}) must clear GalleryDeck lip (${gallery.rTop})`
  );

  const pitchDeg = Math.abs(beamRig.spotPitchDeg);
  const halfSpot = beamRig.spotSizeDeg / 2;
  const nearR = beamRig.spotRadialOffset + beamRig.centerZ / Math.tan(((pitchDeg + halfSpot) * Math.PI) / 180);
  const farR = beamRig.spotRadialOffset + beamRig.centerZ / Math.tan(((pitchDeg - halfSpot) * Math.PI) / 180);
  assert.ok(nearR > 0.38 && farR < 1.05, `BeamSpot pool [${nearR.toFixed(3)}, ${farR.toFixed(3)}] misses mountain crown`);
});

test("build.js reuses HERO_CAM, checks overlaps, and exports animated beacon-lighthouse.glb", () => {
  const src = fs.readFileSync(path.join(iconDir, "build.js"), "utf8");
  assert.match(src, /!validation\.ok|validation\.error_count\s*>\s*0/, "build.js must guard on validation errors");
  assert.match(src, /ba\.scene\.overlaps\(/, "build.js must run ba.scene.overlaps");
  assert.match(src, /HERO_CAM/, "build.js must reuse HERO_CAM from stage.js");
  assert.match(src, /export_scene\.gltf\(/, "build.js must export animated glTF via bpy.ops.export_scene.gltf");
  assert.match(src, /beacon-lighthouse\.glb/, "build.js must write beacon-lighthouse.glb");
});

test("build.js restores EEVEE scene via session.open instead of snapshot.restore so GLB is never rolled back", () => {
  const src = fs.readFileSync(path.join(iconDir, "build.js"), "utf8");
  assert.doesNotMatch(src, /snapshot\.restore\(/, "build.js must not call snapshot.restore after GLB export");
  assert.match(src, /ba\.session\.open\(\s*\{\s*path:\s*blendPath\s*\}\s*\)/, "build.js must reload blendPath via ba.session.open after GLB export");
});

test("stage.js uses ShaderNodeLightPath so camera-ray backdrop targets #080808 without crushing to #000000", () => {
  const src = fs.readFileSync(path.join(iconDir, "lib", "stage.js"), "utf8");
  assert.match(src, /ShaderNodeLightPath/, "stage.js must separate camera-ray backdrop via ShaderNodeLightPath");
});

test("render-loop.sh traps INT and TERM signals to prevent leaked Baku daemons", () => {
  const src = fs.readFileSync(path.join(iconDir, "render-loop.sh"), "utf8");
  assert.match(src, /trap\s+['"][^'"]*['"]\s+INT/, "render-loop.sh must trap INT");
  assert.match(src, /trap\s+['"][^'"]*['"]\s+TERM/, "render-loop.sh must trap TERM");
});
