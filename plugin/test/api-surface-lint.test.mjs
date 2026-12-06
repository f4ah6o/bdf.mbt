// Mechanically enforces the plugin API surface, TypeScript declaration parity,
// zero-collision adapter registration, universal adapter behavioral contracts,
// BDF envelope validity, convert immutability, and ConverterHost round-trip.
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import {
  FORMAT_PLUGIN_API_VERSION,
  createConverterHost,
  createFormatRegistry,
  defineFormatPlugin,
  pluginContext,
} from "../src/index.js";
import { parseBdfEnvelope } from "./bdf-envelope.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PLUGIN_ROOT = path.resolve(__dirname, "..");
const enc = new TextEncoder();

const SAMPLE_INPUTS = {
  excalidraw: JSON.stringify({
    type: "excalidraw",
    version: 2,
    elements: [{ id: "r1", type: "rectangle", x: 10, y: 10, width: 80, height: 40 }],
  }),
  mermaid: "flowchart LR\n  A[Start] --> B[End]\n",
};

function parseDtsValueExports(dtsText) {
  const names = new Set();
  for (const match of dtsText.matchAll(
    /^\s*export\s+(?:declare\s+)?(?:const|let|var|function|class)\s+([A-Za-z_$][A-Za-z0-9_$]*)/gm,
  )) {
    names.add(match[1]);
  }
  for (const match of dtsText.matchAll(/^\s*export\s*\{([^}]+)\}/gm)) {
    if (/^\s*export\s+type\s*\{/.test(match[0])) continue;
    for (const part of match[1].split(",")) {
      const cleaned = part.trim();
      if (!cleaned || cleaned.startsWith("type ")) continue;
      const asParts = cleaned.split(/\s+as\s+/);
      names.add((asParts[1] ?? asParts[0]).trim());
    }
  }
  return names;
}

test("package.json export map matches runtime ESM exports and .d.ts declarations 1:1", async () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(PLUGIN_ROOT, "package.json"), "utf8"));
  assert.ok(pkg.exports && typeof pkg.exports === "object", "exports map required");

  for (const [subpath, target] of Object.entries(pkg.exports)) {
    assert.equal(typeof target.default, "string", `${subpath}: missing default entry`);
    assert.equal(typeof target.types, "string", `${subpath}: missing types entry`);

    const jsPath = path.resolve(PLUGIN_ROOT, target.default);
    const dtsPath = path.resolve(PLUGIN_ROOT, target.types);
    assert.ok(fs.existsSync(jsPath), `${subpath}: runtime file missing (${target.default})`);
    assert.ok(fs.existsSync(dtsPath), `${subpath}: types file missing (${target.types})`);

    const mod = await import(pathToFileURL(jsPath).href);
    const runtimeExports = new Set(Object.keys(mod));
    const dtsExports = parseDtsValueExports(fs.readFileSync(dtsPath, "utf8"));

    const missingInDts = [...runtimeExports].filter((k) => !dtsExports.has(k)).sort();
    const extraInDts = [...dtsExports].filter((k) => !runtimeExports.has(k)).sort();

    assert.deepEqual(
      missingInDts,
      [],
      `${subpath}: runtime exports missing from ${target.types}: ${missingInDts.join(", ")}`,
    );
    assert.deepEqual(
      extraInDts,
      [],
      `${subpath}: ${target.types} declares non-existent runtime exports: ${extraInDts.join(", ")}`,
    );
  }
});

async function loadAllAdapters() {
  const adaptersDir = path.join(PLUGIN_ROOT, "src", "adapters");
  const files = fs
    .readdirSync(adaptersDir)
    .filter((f) => f.endsWith(".js"))
    .sort();
  const adapters = [];
  for (const file of files) {
    const mod = await import(pathToFileURL(path.join(adaptersDir, file)).href);
    const factoryName = Object.keys(mod).find(
      (k) => k.endsWith("Plugin") && typeof mod[k] === "function",
    );
    assert.ok(factoryName, `${file}: must export a *Plugin() factory function`);
    const descriptor =
      file === "docuworks.js"
        ? mod[factoryName]({
            delegate: {
              detect: () => false,
              convert: async () => ({
                bdf: new Uint8Array([0x62, 0x64, 0x66, 0x00]),
                summary: "stub",
                warnings: [],
              }),
            },
          })
        : mod[factoryName]();
    adapters.push({ file, factoryName, descriptor });
  }
  return adapters;
}

test("all builtin adapters register together without name or extension collisions", async () => {
  const adapters = await loadAllAdapters();
  assert.ok(adapters.length >= 3, "expected at least docuworks, excalidraw, mermaid adapters");

  const registry = createFormatRegistry();
  for (const { file, descriptor } of adapters) {
    const validated = defineFormatPlugin(descriptor);
    assert.equal(validated.apiVersion, FORMAT_PLUGIN_API_VERSION, `${file}: apiVersion must be 1`);
    registry.register(validated, file);
  }
  assert.equal(registry.length, adapters.length);
});

test("every adapter's detect is synchronous, total, and read-only on untrusted bytes", async () => {
  const adapters = await loadAllAdapters();
  const ctx = pluginContext();
  const probes = [
    new Uint8Array(0),
    new Uint8Array([0x00, 0xff, 0xfe, 0x80, 0x01]),
    enc.encode("not a valid diagram or document"),
    enc.encode('{"type": "unknown"}'),
  ];

  for (const { file, descriptor } of adapters) {
    if (typeof descriptor.detect !== "function") continue;
    for (const sample of probes) {
      const copy = new Uint8Array(sample);
      const verdict = descriptor.detect(copy, ctx);
      assert.equal(typeof verdict, "boolean", `${file}: detect must return boolean synchronously`);
      assert.deepEqual(copy, sample, `${file}: detect must not mutate input bytes`);
    }
  }
});

test("every non-delegate adapter rejects unknown params and non-empty passwords loudly", async () => {
  const adapters = await loadAllAdapters();
  const ctx = pluginContext();
  const dummy = enc.encode("flowchart LR\nA --> B\n");

  for (const { file, descriptor } of adapters) {
    if (file === "docuworks.js") continue;

    await assert.rejects(
      async () =>
        descriptor.convert(
          dummy,
          {
            format: descriptor.name,
            name: "",
            password: "",
            pages: "",
            params: { __unknown_lint_param__: "1" },
            detectedVia: "format-option",
          },
          ctx,
        ),
      (err) => err && err.code === "invalid-options",
      `${file}: must reject unknown params with code "invalid-options"`,
    );

    await assert.rejects(
      async () =>
        descriptor.convert(
          dummy,
          {
            format: descriptor.name,
            name: "",
            password: "secret",
            pages: "",
            params: {},
            detectedVia: "format-option",
          },
          ctx,
        ),
      (err) => err && err.code === "invalid-options",
      `${file}: must reject non-empty password with code "invalid-options"`,
    );
  }
});

test("diagram adapters preserve input/options immutability, emit valid BDF envelopes, and work via ConverterHost", async () => {
  const adapters = await loadAllAdapters();
  const ctx = pluginContext();

  for (const { file, descriptor } of adapters) {
    const sampleText = SAMPLE_INPUTS[descriptor.name];
    if (!sampleText) continue;

    const input = enc.encode(sampleText);
    const snapshot = new Uint8Array(input);
    const frozenOpts = Object.freeze({
      format: descriptor.name,
      name: `sample${descriptor.extensions[0] ?? ""}`,
      password: "",
      pages: "",
      params: Object.freeze({}),
      detectedVia: "format-option",
    });

    const r1 = await descriptor.convert(input, frozenOpts, ctx);
    const r2 = await descriptor.convert(input, frozenOpts, ctx);
    assert.deepEqual(input, snapshot, `${file}: convert must not mutate input bytes`);
    assert.equal(
      Buffer.compare(Buffer.from(r1.bdf), Buffer.from(r2.bdf)),
      0,
      `${file}: convert must be byte-deterministic`,
    );
    parseBdfEnvelope(r1.bdf);

    // End-to-end ConverterHost round-trip
    const registry = createFormatRegistry({ plugins: [descriptor] });
    const replies = [];
    const host = createConverterHost({ registry, postMessage: (msg) => replies.push(msg) });
    await host.handle({ type: "init" });
    await host.handle({ type: "convert", id: 1, data: input, options: { name: "auto.txt" } });
    assert.equal(replies.length, 2, `${file}: expected init + convert replies`);
    assert.equal(replies[1].ok, true, `${file}: host convert failed: ${replies[1].error}`);
    assert.equal(replies[1].result.format, descriptor.name);
    parseBdfEnvelope(replies[1].result.bdf);
  }
});
