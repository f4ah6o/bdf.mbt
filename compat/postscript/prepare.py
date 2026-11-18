#!/usr/bin/env python3
"""Verify an existing fixed upstream extraction and copy audit wrappers; no build/network."""
import hashlib, json, pathlib, shutil, sys
here = pathlib.Path(__file__).resolve().parent
root = pathlib.Path(sys.argv[1]).resolve()
pin = json.loads((here / 'upstream.json').read_text())
checks = {**pin['psbdf_sources'], **pin['fonts'],
          'go.mod': pin['go_mod_sha256'], 'go.sum': pin['go_sum_sha256']}
for name, expected in checks.items():
    data = (root / name).read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise SystemExit('pinned source mismatch: ' + name)
for name in ('fixtures', 'export', 'outlines'):
    if (root / 'cmd' / ('ps-audit-' + name)).exists():
        raise SystemExit('refusing existing wrapper directory: ' + name)
for name in ('fixtures', 'export', 'outlines'):
    shutil.copytree(here / 'oracle' / name, root / 'cmd' / ('ps-audit-' + name))
print('Verified fixed source/fonts and copied three wrappers; no build performed.')
