"""Synthetic subprocess contract checks; no real documents or network access."""
import hashlib
import json
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import time
import zlib

artifact = Path(sys.argv[1] if len(sys.argv) > 1 else '_build/wasm/debug/build/cmd/bdf/bdf.wasm').resolve()
limit = 16777216
error = 'bdf: cannot read a valid regular BDF within the input limit\n'
usage = 'bdf: usage: manifest INPUT | ls INPUT | --help | --version\n'
manifest = {'bdf': 1, 'opset': 1, 'parts': [
    {'h': '0' * 32, 't': 'obj', 'enc': 'identity', 'len': 0, 'size': 0, 'off': 0},
    {'h': '1' * 32, 't': 'idx', 'enc': 'identity', 'len': 0, 'size': 0, 'off': 0}],
    'views': [{'id': '日本語\n"\\\t\x1b', 'kind': 'fixed', 'pages': []},
              {'id': 'alpha', 'kind': 'fixed', 'pages': []}]}
plain = json.dumps(manifest, ensure_ascii=False, separators=(',', ':')).encode()
def bdf(body, encoding=0, flags=0):
    return struct.pack('<4sHHQQB7x', b'bdf\0', 1, flags, 32, len(body), encoding) + body
results = []
with tempfile.TemporaryDirectory(prefix='bdf-readonly-') as temp:
    root = Path(temp)
    inputs = root / 'inputs'
    inputs.mkdir()
    good = inputs / '空 白.bdf'
    good.write_bytes(bdf(plain))
    (inputs / 'ascii.bdf').write_bytes(bdf(plain))
    compressor = zlib.compressobj(wbits=-15)
    (inputs / 'compressed.bdf').write_bytes(bdf(compressor.compress(plain) + compressor.flush(), 1))
    (inputs / 'empty').write_bytes(b'')
    (inputs / 'bad').write_bytes(b'not bdf')
    (inputs / 'encrypted.bdf').write_bytes(bdf(plain, flags=1))
    at_limit = bdf(plain).ljust(limit, b'\0')
    (inputs / 'at-limit.bdf').write_bytes(at_limit)
    (inputs / 'oversize.bdf').write_bytes(at_limit + b'\0')
    outside = root / 'outside.bdf'
    outside.write_bytes(bdf(plain))
    policy = root / 'policy.json'
    policy.write_text(json.dumps({'fs': {'read': [str(inputs)]}}))
    before = {p: hashlib.sha256(p.read_bytes()).digest() for p in inputs.iterdir() if p.is_file()}
    before[outside] = hashlib.sha256(outside.read_bytes()).digest()
    base = ['moonrun', '--policy', str(policy), str(artifact), '--']
    def check(name, args, code, stdout=None, stderr='', parsed=None):
        start = time.monotonic()
        p = subprocess.run(base + [str(a) for a in args], capture_output=True, text=True, timeout=6)
        assert p.returncode == code, (name, p.returncode, p.stderr)
        if parsed is not None:
            assert p.stdout.endswith('\n') and len(p.stdout.splitlines()) == 1, (name, 'one JSON line')
            assert all(ord(c) >= 32 for c in p.stdout[:-1]), (name, 'unescaped control character')
            assert json.loads(p.stdout) == parsed, (name, p.stdout)
        else:
            assert p.stdout == (stdout or ''), (name, p.stdout)
        assert p.stderr == stderr, (name, p.stderr)
        results.append({'case': name, 'exit': code, 'seconds': round(time.monotonic() - start, 3)})
    check('help', ['--help'], 0, 'Usage: bdf --help | --version | manifest INPUT | ls INPUT\nRead-only single-file BDF inspection; maximum input 16777216 bytes.\nls emits bdf-ls/1 JSON; no output-file option.\n')
    check('version', ['--version'], 0, 'bdf 0.1.0 (experimental linear-wasm CLI; ls bdf-ls/1)\n')
    for name, args in [('empty-args', []), ('missing-arg', ['manifest']), ('output-option', ['ls', good, '--out', 'x']), ('write-command', ['generate', good]), ('empty-path', ['ls', ''])]:
        check(name, args, 2, stderr=usage)
    for filename in ['空 白.bdf', 'ascii.bdf', 'compressed.bdf', 'at-limit.bdf']:
        check('manifest-' + filename, ['manifest', inputs / filename], 0, parsed=manifest)
    expected = {'schema': 'bdf-ls/1', 'views': [{k: v[k] for k in ['id', 'kind']} for v in manifest['views']], 'parts': [{'hash': p['h'], 'kind': p['t']} for p in manifest['parts']]}
    check('ls-order-escaping', ['ls', good], 0, parsed=expected)
    for filename in ['missing', 'empty', 'bad', 'encrypted.bdf', 'oversize.bdf']:
        check(filename, ['manifest', inputs / filename], 1, stderr=error)
    check('directory', ['ls', inputs], 1, stderr=error)
    check('denied-read', ['ls', outside], 1, stderr=f'Sandbox policy blocked file read: "{outside}"\n' + error)
    if hasattr(os, 'symlink'):
        link = inputs / 'regular-link'
        link.symlink_to(good)
        check('symlink-regular', ['manifest', link], 0, parsed=manifest)
        denied_link = inputs / 'outside-link'
        denied_link.symlink_to(outside)
        check('symlink-outside-policy', ['ls', denied_link], 1, stderr=f'Sandbox policy blocked file read: "{denied_link}"\n' + error)
    if hasattr(os, 'geteuid') and os.geteuid() != 0:
        locked = inputs / 'unreadable.bdf'
        locked.write_bytes(bdf(plain))
        original = locked.read_bytes()
        locked.chmod(0)
        try:
            check('os-permission-denied', ['manifest', locked], 1, stderr=error)
        finally:
            locked.chmod(0o600)
        assert locked.read_bytes() == original
    if hasattr(os, 'mkfifo'):
        fifo = inputs / 'fifo'
        os.mkfifo(fifo)
        check('fifo-no-writer', ['ls', fifo], 1, stderr='bdf: input open/read timed out\n')
        link = inputs / 'fifo-link'
        link.symlink_to(fifo)
        check('symlink-fifo', ['manifest', link], 1, stderr='bdf: input open/read timed out\n')
        assert all(r['seconds'] < 5 for r in results[-2:]), 'internal deadline must finish before outer timeout'
    for p, digest in before.items():
        assert hashlib.sha256(p.read_bytes()).digest() == digest, ('input modified', p)
print(json.dumps({'passed': len(results), 'cases': results, 'input_hashes_unchanged': True}, ensure_ascii=False, indent=2))
