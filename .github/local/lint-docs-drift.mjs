#!/usr/bin/env node
// Mechanical linter for agent-facing and architecture markdown docs:
// 1. Verifies relative markdown links in docs/ and plugin/ resolve to real files.
// 2. Verifies AGENTS.md (when present) stays concise (<= 1500 bytes) and has valid repo paths.
// 3. Verifies plugin/package.json export paths all exist on disk.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_ROOT = path.resolve(__dirname, "..", "..");
export const MAX_AGENTS_MD_BYTES = 1500;

function extractRelativeLinks(markdown) {
  const stripped = markdown
    .replace(/```[\s\S]*?```/g, "")
    .replace(/`[^`\n]*`/g, "");
  const links = [];
  for (const match of stripped.matchAll(/!?\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g)) {
    const raw = match[1];
    if (/^(https?:|mailto:|#)/i.test(raw)) continue;
    const withoutFragment = raw.split("#")[0].split("?")[0];
    if (withoutFragment) links.push(withoutFragment);
  }
  return links;
}

export function lintAgentDocs(repoRoot = DEFAULT_ROOT) {
  const failures = [];

  // 1. Root AGENTS.md byte budget & path validity
  const agentsPath = path.join(repoRoot, "AGENTS.md");
  if (fs.existsSync(agentsPath)) {
    const stat = fs.statSync(agentsPath);
    if (stat.size > MAX_AGENTS_MD_BYTES) {
      failures.push(
        `AGENTS.md exceeds byte budget: ${stat.size} bytes > ${MAX_AGENTS_MD_BYTES} bytes`,
      );
    }
    const text = fs.readFileSync(agentsPath, "utf8");
    for (const rel of extractRelativeLinks(text)) {
      const resolved = path.resolve(repoRoot, rel);
      if (!fs.existsSync(resolved)) {
        failures.push(`AGENTS.md: broken relative link "${rel}"`);
      }
    }
  }

  // 2. Relative markdown links in docs/ and plugin/
  const scanDirs = [path.join(repoRoot, "docs"), path.join(repoRoot, "plugin")];
  for (const dir of scanDirs) {
    if (!fs.existsSync(dir)) continue;
    const stack = [dir];
    while (stack.length > 0) {
      const current = stack.pop();
      for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
        if (entry.name === "node_modules" || entry.name === ".git") continue;
        const full = path.join(current, entry.name);
        if (entry.isDirectory()) {
          stack.push(full);
        } else if (entry.name.endsWith(".md")) {
          const text = fs.readFileSync(full, "utf8");
          for (const rel of extractRelativeLinks(text)) {
            const resolved = path.resolve(path.dirname(full), rel);
            if (!fs.existsSync(resolved)) {
              failures.push(
                `${path.relative(repoRoot, full)}: broken relative link "${rel}"`,
              );
            }
          }
        }
      }
    }
  }

  // 3. plugin/package.json export targets exist on disk
  const pluginPkgPath = path.join(repoRoot, "plugin", "package.json");
  if (fs.existsSync(pluginPkgPath)) {
    const pluginDir = path.dirname(pluginPkgPath);
    const pkg = JSON.parse(fs.readFileSync(pluginPkgPath, "utf8"));
    if (pkg.exports && typeof pkg.exports === "object") {
      for (const [subpath, target] of Object.entries(pkg.exports)) {
        const entries =
          typeof target === "string"
            ? [["default", target]]
            : target && typeof target === "object"
              ? Object.entries(target).filter(([, v]) => typeof v === "string")
              : [];
        for (const [cond, rel] of entries) {
          const resolved = path.resolve(pluginDir, rel);
          if (!fs.existsSync(resolved)) {
            failures.push(
              `plugin/package.json exports["${subpath}"].${cond}: missing target "${rel}"`,
            );
          }
        }
      }
    }
  }

  return failures;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const root = process.argv[2] ? path.resolve(process.argv[2]) : DEFAULT_ROOT;
  const failures = lintAgentDocs(root);
  if (failures.length > 0) {
    for (const f of failures) console.error(`FAIL: ${f}`);
    process.exit(1);
  }
  console.log("ok: agent/architecture docs lint passed");
}
