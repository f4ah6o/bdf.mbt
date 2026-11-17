import hashlib, json, subprocess, sys
from pathlib import Path
base = ["moonrun", "--policy", "probe-policy.json", "_build/wasm/debug/build/cli_probe/cli_probe.wasm", "--"]
# Run from the isolated snapshot. A fresh output avoids deleting earlier evidence.
out = Path(sys.argv[1] if len(sys.argv) > 1 else "probe-data/空 白/rechecked.bdf")
assert not out.exists(), "Use a fresh snapshot/output; never delete existing evidence"
results = []
def check(name, args, code, stdout="", stderr=""):
    p = subprocess.run(base + args, capture_output=True, text=True)
    Path("recheck-" + name + ".stdout").write_text(p.stdout)
    Path("recheck-" + name + ".stderr").write_text(p.stderr)
    assert p.returncode == code, (name, p.returncode)
    assert p.stdout == stdout, (name, "stdout", p.stdout)
    assert p.stderr == stderr, (name, "stderr", p.stderr)
    results.append(dict(case=name, expected=code, actual=p.returncode,
                        stdout_exact=True, stderr_exact=True, passed=True))
check("help", ["--help"], 0, "probe manifest INPUT | csv INPUT OUTPUT (no overwrite)\n")
check("version", ["--version"], 0, "research-only 7c702731\n")
check("usage", [], 2, stderr="usage: probe manifest INPUT | csv INPUT OUTPUT\n")
check("csv", ["csv", "probe-data/空 白/input.csv", str(out)], 0)
before = out.read_bytes()
assert hashlib.sha256(before).hexdigest() == "1cdcb93d73464b1af78b739e7014133d0bcaa27e3d3fe5a7e75e581f83e9515b"
assert before == Path("probe-data/空 白/out-gc.bdf").read_bytes()
check("manifest", ["manifest", str(out)], 0, Path("probe-manifest-gc.stdout").read_text())
check("existing", ["csv", "probe-data/空 白/input.csv", str(out)], 3, stderr="output already exists\n")
assert out.read_bytes() == before
for name, args in [
 ("missing", ["manifest", "probe-data/missing.bdf"]),
 ("invalid", ["manifest", "probe-data/invalid.bdf"]),
 ("empty", ["manifest", "probe-data/empty"]),
 ("write-error", ["csv", "probe-data/空 白/input.csv", "probe-data/no-parent/out.bdf"]),
 ("denied-read", ["manifest", "/etc/hosts"]),
]:
    check(name, args, 1, stderr=('Sandbox policy blocked file read: "/etc/hosts"\n' if name == "denied-read" else "") + "read, conversion, or write error\n")
Path("recheck-results.json").write_text(json.dumps(results, indent=2) + "\n")
print("11/11 PASS: exact stdout/stderr + exit; BDF bytes and wasm-gc manifest match")
