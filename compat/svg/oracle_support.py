"""Shared immutable-source and offline execution rules for SVG comparisons."""
import os
from pathlib import Path
import subprocess

PIN = 'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22'


def verify_pin(upstream):
    actual = subprocess.check_output(
        ['git', '-C', str(upstream), 'rev-parse', 'HEAD'], text=True).strip()
    if actual != PIN:
        raise ValueError(f'upstream HEAD must be {PIN}, got {actual}')


def pinned_source(upstream, name):
    # Never compile checkout files: assume-unchanged and Go overlays must not
    # let mutable worktree content masquerade as the pinned oracle.
    return subprocess.check_output(
        ['git', '-C', str(upstream), 'show', f'{PIN}:{name}'], text=True)


def go_environment():
    return {**os.environ, 'GOTOOLCHAIN': 'local', 'GOPROXY': 'off',
            'GOSUMDB': 'off', 'GOWORK': 'off', 'GOFLAGS': '', 'GOENV': 'off',
            'GOVCS': '*:off'}


def require_same_keys(actual, expected):
    if actual.keys() != expected.keys():
        raise ValueError(f'oracle keys differ: extra={actual.keys()-expected.keys()}, '
                         f'missing={expected.keys()-actual.keys()}')
