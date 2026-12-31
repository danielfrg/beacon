import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { execFileSync } from "node:child_process";
import { buildIco, buildZip, crc32 } from "./pack.ts";

test("crc32 matches standard IEEE test vector", () => {
  const bytes = new TextEncoder().encode("123456789");
  assert.equal(crc32(bytes), 0xcbf43926);
});

test("buildIco writes valid multi-resolution ICONDIR header and embedded PNG slices", () => {
  const png16 = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 1, 2, 3, 4]);
  const png32 = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 5, 6, 7, 8, 9, 10]);
  const ico = buildIco([
    { size: 16, png: png16 },
    { size: 32, png: png32 },
  ]);

  const view = new DataView(ico.buffer, ico.byteOffset, ico.byteLength);
  assert.equal(view.getUint16(0, true), 0); // reserved
  assert.equal(view.getUint16(2, true), 1); // type ICO
  assert.equal(view.getUint16(4, true), 2); // 2 images
  assert.equal(ico[6], 16);
  assert.equal(ico[22], 32);

  const off0 = view.getUint32(6 + 12, true);
  const len0 = view.getUint32(6 + 8, true);
  assert.deepEqual(ico.slice(off0, off0 + len0), png16);

  const off1 = view.getUint32(22 + 12, true);
  const len1 = view.getUint32(22 + 8, true);
  assert.deepEqual(ico.slice(off1, off1 + len1), png32);
});

test("buildZip generates a valid archive verified by unzip -t", () => {
  const zip = buildZip([
    { path: "ios/icon-1024.png", bytes: new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a]) },
    { path: "web/favicon.ico", bytes: new Uint8Array([0, 0, 1, 0, 1, 0]) },
    { path: "preset.json", bytes: new TextEncoder().encode('{"preset":"moonlit"}\n') },
  ]);

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "beacon-pack-test-"));
  const zipPath = path.join(tmpDir, "test.zip");
  try {
    fs.writeFileSync(zipPath, zip);
    const out = execFileSync("unzip", ["-t", zipPath], { encoding: "utf8" });
    assert.match(out, /No errors detected/);
    assert.match(out, /ios\/icon-1024\.png/);
    assert.match(out, /web\/favicon\.ico/);
    assert.match(out, /preset\.json/);
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }
});
