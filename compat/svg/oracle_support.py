"""Shared immutable-source and offline execution rules for SVG comparisons."""
import os
import hashlib
from pathlib import Path
import subprocess

PIN = 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22'


def git_environment():
    # Disable replacement refs and lazy object retrieval. Empty protocol allowlist
    # also forbids remote access on older Git versions lacking NO_LAZY_FETCH.
    env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
    env.update(GIT_NO_REPLACE_OBJECTS='1', GIT_NO_LAZY_FETCH='1',
               GIT_ALLOW_PROTOCOL='', GIT_TERMINAL_PROMPT='0')
    return env


def verify_pin(upstream):
    actual = subprocess.check_output(
        ['git', '-C', str(upstream), 'rev-parse', 'HEAD'], text=True, env=git_environment()).strip()
    if actual != PIN:
        raise ValueError(f'upstream HEAD must be {PIN}, got {actual}')


def pinned_source(upstream, name):
    # Never compile checkout files: assume-unchanged and Go overlays must not
    # let mutable worktree content masquerade as the pinned oracle.
    return subprocess.check_output(
        ['git', '-C', str(upstream), 'show', f'{PIN}:{name}'], text=True, env=git_environment())


def go_environment():
    return {**os.environ, 'GOTOOLCHAIN': 'local', 'GOPROXY': 'off',
            'GOSUMDB': 'off', 'GONOPROXY': 'none', 'GOPRIVATE': '', 'GOWORK': 'off', 'GOFLAGS': '', 'GOENV': 'off',
            'GOVCS': '*:off'}


def require_same_keys(actual, expected):
    if actual.keys() != expected.keys():
        raise ValueError(f'oracle keys differ: extra={actual.keys()-expected.keys()}, '
                         f'missing={expected.keys()-actual.keys()}')


def materialize_pinned(upstream, directory):
    """Copy exact tree blobs, ignoring export attributes and replacement refs."""
    root = Path(directory).resolve()
    entries = subprocess.check_output(
        ['git', '-C', str(upstream), 'ls-tree', '--full-tree', '-rz', PIN], env=git_environment())
    records=[]
    for entry in entries.split(b'\0'):
        if not entry:
            continue
        metadata, name = entry.split(b'\t', 1)
        mode, kind, oid = metadata.split()
        path = root / os.fsdecode(name)
        if kind != b'blob' or mode not in (b'100644', b'100755'):
            raise ValueError('nonregular pinned tree member')
        if not path.resolve().is_relative_to(root) or path == root:
            raise ValueError('unsafe pinned tree path')
        records.append((oid, path))
    # One batch process, raw blob bytes: no checkout smudge or archive attributes.
    output = subprocess.check_output(
        ['git', '-C', str(upstream), 'cat-file', '--batch'],
        input=b''.join(oid+b'\n' for oid,_ in records), env=git_environment())
    offset=0
    for oid,path in records:
        end=output.index(b'\n',offset)
        actual,kind,size=output[offset:end].split()
        if actual != oid or kind != b'blob':
            raise ValueError('pinned blob unavailable')
        size=int(size)
        start=end+1
        data=output[start:start+size]
        if len(data) != size or output[start+size:start+size+1] != b'\n':
            raise ValueError('incomplete pinned blob')
        digest = hashlib.sha1(b'blob '+str(size).encode()+b'\0'+data).hexdigest().encode()
        if digest != oid:
            raise ValueError('pinned blob hash mismatch')
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        offset=start+size+1
    if offset != len(output):
        raise ValueError('unexpected pinned batch output')
