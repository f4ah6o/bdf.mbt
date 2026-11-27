import { execFileSync } from "node:child_process";
import { closeSync, existsSync, mkdtempSync, mkdirSync, openSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const site = import.meta.dirname;
const root = resolve(site, "..");
const scratch = mkdtempSync(join(tmpdir(), "bdf-site-release-"));
const run = (command, args, cwd = root) => execFileSync(command, args, { cwd, stdio: "inherit" });
const gitOutput = (args) => execFileSync("git", args, { cwd: root, encoding: "utf8" }).trim();

function buildExportsFromTag(version) {
  const tag = `refs/tags/${version}`;
  const depth = gitOutput(["rev-parse", "--is-shallow-repository"]) === "true" ? ["--depth", "1"] : [];
  run("git", ["fetch", "--no-tags", ...depth, "origin", `${tag}:${tag}`]);
  const revision = gitOutput(["rev-parse", "--verify", `${tag}^{commit}`]);
  console.log(`Building the site with bdf.mbt@${version} and export bridges from ${revision}`);

  const archive = join(scratch, "source.tar");
  const source = join(scratch, "source");
  mkdirSync(source);
  const output = openSync(archive, "wx");
  try {
    execFileSync("git", ["archive", revision], { cwd: root, stdio: ["ignore", output, "inherit"] });
  } finally {
    closeSync(output);
  }
  run("tar", ["-xf", archive, "-C", source]);
  run("moon", ["update"], source);
  run("moon", ["build", "bridge/wasm", "--target", "js", "--release"], source);
  run("moon", ["build", "bridge/wasm", "--target", "wasm-gc", "--release"], source);
  return source;
}

try {
  run("npm", ["install", "--prefix", scratch, "--no-save", "--no-package-lock", "--ignore-scripts",
    "--no-audit", "--no-fund", "--prefer-online", "bdf.mbt@latest"]);
  const runtime = join(scratch, "node_modules", "bdf.mbt");
  const { name, version } = JSON.parse(readFileSync(join(runtime, "package.json"), "utf8"));
  if (name !== "bdf.mbt" || typeof version !== "string" || !/^\d+\.\d+\.\d+$/.test(version)) {
    throw new Error("Expected a published bdf.mbt release with a YYYY.M.PATCH version");
  }

  const args = [join(site, "build.mjs"), "--release", runtime];
  if (["export.js", "wasm-gc.wasm"].some((asset) => existsSync(join(runtime, "dist", asset)))) {
    console.log(`Building the site with bdf.mbt@${version}, including the published export bridges`);
  } else {
    // Older npm releases shipped neither export bridge.
    args.push(buildExportsFromTag(version));
  }
  run(process.execPath, args);
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
