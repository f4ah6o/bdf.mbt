import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { MAX_AGENTS_MD_BYTES, lintAgentDocs } from "./lint-docs-drift.mjs";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, "..", "..");

test("repository docs/ and plugin/ markdown links pass lintAgentDocs", () => {
  const failures = lintAgentDocs(REPO_ROOT);
  assert.deepEqual(failures, []);
});

test("lintAgentDocs rejects oversized AGENTS.md, broken relative links, and missing plugin export targets", (t) => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "bdf-doc-lint-"));
  t.after(() => fs.rmSync(tmp, { recursive: true, force: true }));
  fs.mkdirSync(path.join(tmp, "docs"), { recursive: true });
  fs.mkdirSync(path.join(tmp, "plugin"), { recursive: true });
  fs.writeFileSync(path.join(tmp, "AGENTS.md"), "x".repeat(MAX_AGENTS_MD_BYTES + 10));
  fs.writeFileSync(path.join(tmp, "docs", "sample.md"), "See [missing](./nope.md).\n");
  fs.writeFileSync(
    path.join(tmp, "plugin", "package.json"),
    JSON.stringify({
      exports: {
        ".": { default: "./src/missing.js", types: "./types/missing.d.ts" },
      },
    }),
  );

  const failures = lintAgentDocs(tmp);
  assert.equal(failures.length, 4);
  assert.match(failures[0], /exceeds byte budget/);
  assert.match(failures[1], /broken relative link/);
  assert.match(failures[2], /missing target "\.\/src\/missing\.js"/);
  assert.match(failures[3], /missing target "\.\/types\/missing\.d\.ts"/);
});
