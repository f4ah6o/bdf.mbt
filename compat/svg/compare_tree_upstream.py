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
import tempfile
from oracle_support import verify_pin, materialize_pinned, go_environment, require_same_keys

root = Path(__file__).resolve().parents[2]
upstream = Path(sys.argv[1]).resolve()
target = sys.argv[2] if len(sys.argv) > 2 else 'js'
verify_pin(upstream)
with tempfile.TemporaryDirectory(prefix='svg-tree-oracle-') as tmp:
    materialize_pinned(upstream, tmp)
    expected = json.loads(subprocess.check_output(
        ['go', 'run', '-mod=readonly', str(root/'compat/svg/tree_upstream_oracle.go')],
        cwd=tmp, env=go_environment(), text=True))
actual = json.loads(subprocess.check_output(['moon', 'run', 'compat/svg/tree_probe', '--target', target, '--frozen'], cwd=root, text=True))
require_same_keys(actual, expected)
errors = [(k, expected.get(k), actual.get(k)) for k in sorted(expected.keys() | actual.keys()) if expected.get(k) != actual.get(k)]
if errors:
    for k, e, a in errors: print(f'{k}: upstream={e!r} moon={a!r}', file=sys.stderr)
    sys.exit(1)
print(f'{target}: {len(expected)} fixed-upstream tree comparisons passed')
