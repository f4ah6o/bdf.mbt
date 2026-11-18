"""Shared immutable-source and offline execution rules for SVG comparisons."""
import os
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
            'GOSUMDB': 'off', 'GOWORK': 'off', 'GOFLAGS': '', 'GOENV': 'off',
            'GOVCS': '*:off'}


def require_same_keys(actual, expected):
    if actual.keys() != expected.keys():
        raise ValueError(f'oracle keys differ: extra={actual.keys()-expected.keys()}, '
                         f'missing={expected.keys()-actual.keys()}')


def materialize_pinned(upstream, directory):
    """Export tracked regular files from the pin, never the mutable worktree."""
    import io
    import tarfile
    archive = subprocess.check_output(['git', '-C', str(upstream), 'archive', PIN])
    root = Path(directory).resolve()
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        for member in tar:
            path = root / member.name
            if not path.resolve().is_relative_to(root):
                raise ValueError('unsafe pinned archive path')
            if member.isdir():
                path.mkdir(parents=True, exist_ok=True)
            elif member.isfile():
                path.parent.mkdir(parents=True, exist_ok=True)
                with tar.extractfile(member) as source:
                    path.write_bytes(source.read())
            else:
                raise ValueError('nonregular pinned archive member')
