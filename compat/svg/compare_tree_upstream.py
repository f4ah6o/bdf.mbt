#!/usr/bin/env python3
"""Compare the restricted tree API with a fixed upstream checkout.

Usage: python3 compat/svg/compare_tree_upstream.py /path/to/bdf [js|wasm-gc|native]
Runs Go with GOPROXY disabled, read-only module mode, and a caller-supplied
GOCACHE. Requires the pinned upstream's Go toolchain and modules already cached.
"""
import json
import os
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[2]
upstream = Path(sys.argv[1]).resolve()
target = sys.argv[2] if len(sys.argv) > 2 else 'js'
sha = subprocess.check_output(['git', '-C', str(upstream), 'rev-parse', 'HEAD'], text=True).strip()
assert sha == 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22', sha
assert not subprocess.check_output(['git', '-C', str(upstream), 'status', '--porcelain'], text=True)
env = {**os.environ, 'GOTOOLCHAIN': 'local', 'GOPROXY': 'off', 'GOSUMDB': 'off'}
expected = json.loads(subprocess.check_output(['go', 'run', '-mod=readonly', str(root/'compat/svg/tree_upstream_oracle.go')], cwd=upstream, env=env, text=True))
actual = json.loads(subprocess.check_output(['moon', 'run', 'compat/svg/tree_probe', '--target', target], cwd=root, text=True))
errors = [(k, expected.get(k), actual.get(k)) for k in sorted(expected.keys() | actual.keys()) if expected.get(k) != actual.get(k)]
if errors:
    for k, e, a in errors: print(f'{k}: upstream={e!r} moon={a!r}', file=sys.stderr)
    sys.exit(1)
print(f'{target}: {len(expected)} fixed-upstream tree comparisons passed')
