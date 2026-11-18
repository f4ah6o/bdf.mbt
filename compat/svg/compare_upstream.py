#!/usr/bin/env python3
"""Compare the SVG value subset against exact upstream a5e4d7a6.

Usage: python3 compat/svg/compare_upstream.py /path/to/shibukawa-bdf [js|wasm-gc|native]
The upstream HEAD must match the pinned commit. Go compiles Git-object copies of
three upstream standard-library-only files and its declaration function in a
fresh temporary directory, ignoring worktree edits and ambient Go overlays.
Cached Go/MoonBit dependencies are required; --frozen disables MoonBit sync.
"""
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from oracle_support import verify_pin, pinned_source, go_environment, require_same_keys

root = Path(__file__).resolve().parents[2]
upstream = Path(sys.argv[1]).resolve()
target = sys.argv[2] if len(sys.argv) > 2 else 'js'
verify_pin(upstream)
with tempfile.TemporaryDirectory(prefix='svg-oracle-') as tmp:
    directory = Path(tmp)
    (directory/'go.mod').write_text('module svg_oracle\n\ngo 1.26\n')
    for name in ['value.go', 'color.go', 'colornames.go']:
        source = pinned_source(upstream, 'image/svg/'+name)
        (directory/name).write_text(source.replace('package svg', 'package main', 1))
    css = pinned_source(upstream, 'image/svg/css.go')
    decls = css[css.index('func parseDecls('):css.index('// Declared returns')]
    (directory/'css_decls.go').write_text('package main\nimport "strings"\n'+decls)
    (directory/'main.go').write_text((root/'compat/svg/upstream_oracle.go').read_text())
    env = go_environment()
    expected = json.loads(subprocess.check_output(['go', 'run', '.'], cwd=directory, env=env, text=True))
actual = json.loads(subprocess.check_output(['moon', 'run', 'compat/svg/probe', '--target', target, '--frozen'], cwd=root, text=True))
require_same_keys(actual, expected)
def equal(a, b):
    if isinstance(a, bool) or isinstance(b, bool): return a == b and type(a) == type(b)
    if isinstance(a, (int,float)) and isinstance(b, (int,float)): return math.isclose(a,b,rel_tol=1e-12,abs_tol=1e-12)
    if isinstance(a, list) and isinstance(b, list): return len(a)==len(b) and all(equal(x,y) for x,y in zip(a,b))
    return a == b
errors = [(k, expected[k], actual[k]) for k in expected if not equal(expected[k], actual[k])]
if errors:
    for k, e, a in errors: print(f'{k!r}: upstream={e!r} moon={a!r}', file=sys.stderr)
    sys.exit(1)
print(f'{target}: {len(expected)} fixed-upstream comparisons passed')
