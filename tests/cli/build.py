"""Build the experimental CLI only with its measured, isolated core bundle."""
import os
from pathlib import Path
import subprocess
import sys

expected = 'moon 0.1.20261119 (738607b 2026-11-19)'
try:
    actual = subprocess.check_output(['moon', 'version'], text=True, stderr=subprocess.PIPE).splitlines()[0]
except (OSError, subprocess.CalledProcessError, IndexError):
    sys.exit('Unsupported CLI toolchain: moon version could not be checked; see docs/cli.md.')
core = os.environ.get('MOON_CORE_OVERRIDE')
if actual != expected or not core:
    sys.exit('Unsupported CLI build environment: use moon 0.1.20261119 and an isolated MOON_CORE_OVERRIDE; see docs/cli.md.')
root = Path(core)
try:
    source = (root / 'moon.mod').read_text()
except (OSError, UnicodeError):
    sys.exit('Unsupported CLI core source: readable moon.mod required; see docs/cli.md.')
if 'version = "0.10.22+124d61d05"' not in source:
    sys.exit('Unsupported CLI core version; see docs/cli.md.')
for module in ['async/aqueue/aqueue.mi', 'async/fs/fs.mi', 'bigint/bigint.mi']:
    if not (root / '_build/wasm/release/bundle' / module).is_file():
        sys.exit('Unsupported CLI core bundle: run moon bundle --target wasm in the isolated core copy; see docs/cli.md.')
subprocess.run(['moon', 'build', 'cmd/bdf', '--target', 'wasm'], check=True)
