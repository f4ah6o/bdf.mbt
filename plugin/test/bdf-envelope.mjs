// Zero-dependency BDF single-file envelope verifier for plugin tests.
// Replaces ad-hoc header offset parsing that repeatedly broke across implementations.
import assert from "node:assert/strict";

export function parseBdfEnvelope(bytes) {
  assert.ok(bytes instanceof Uint8Array, "BDF output must be a Uint8Array");
  assert.ok(bytes.byteLength >= 32, `BDF too short (${bytes.byteLength} bytes)`);
  assert.equal(bytes[0], 0x62, "BDF magic byte 0 must be 'b'");
  assert.equal(bytes[1], 0x64, "BDF magic byte 1 must be 'd'");
  assert.equal(bytes[2], 0x66, "BDF magic byte 2 must be 'f'");
  assert.equal(bytes[3], 0x00, "BDF magic byte 3 must be NUL");

  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const version = view.getUint16(4, true);
  const flags = view.getUint16(6, true);
  const manifestLen = view.getUint32(16, true);

  assert.equal(version, 1, `unexpected BDF version ${version}`);
  assert.equal(flags, 0, `unexpected BDF flags ${flags}`);
  assert.ok(
    manifestLen > 0 && 32 + manifestLen <= bytes.byteLength,
    `manifest length ${manifestLen} out of bounds (${bytes.byteLength})`,
  );

  const manifestText = new TextDecoder("utf-8", { fatal: true }).decode(
    bytes.subarray(32, 32 + manifestLen),
  );
  const manifest = JSON.parse(manifestText);
  assert.ok(Array.isArray(manifest.views) && manifest.views.length >= 1, "manifest must have views");
  assert.equal(manifest.views[0].kind, "fixed", "diagram BDF must emit a fixed view");

  const payloadStart = 32 + manifestLen;
  const parts = Array.isArray(manifest.parts) ? manifest.parts : [];
  assert.ok(parts.length >= 1, "manifest must declare at least one part");

  const objPart = parts.find((p) => p.t === "obj");
  assert.ok(objPart, "manifest must contain an obj part");
  assert.ok(
    Number.isInteger(objPart.off) && objPart.off >= 0 && Number.isInteger(objPart.len) && objPart.len >= 4,
    `invalid obj part bounds (off=${objPart.off}, len=${objPart.len})`,
  );
  const objOffset = payloadStart + objPart.off;
  assert.ok(
    objOffset + objPart.len <= bytes.byteLength,
    "obj part exceeds BDF byte length",
  );
  const objBytes = bytes.subarray(objOffset, objOffset + objPart.len);
  const objMagic = new TextDecoder("ascii").decode(objBytes.subarray(0, 4));
  assert.equal(objMagic, "BOBJ", `obj part must start with BOBJ magic, got ${JSON.stringify(objMagic)}`);

  return { version, flags, manifestLen, manifest, objBytes };
}
