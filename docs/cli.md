# Experimental read-only BDF CLI

This source-only CLI inspects one unencrypted single-file BDF. It is not a
published Mooncakes executable, does not imply npm CLI availability, and does
not provide conversion, writing, signing, printing, split/join or extraction.

## Measured toolchain and isolated build

The measured environment is Linux, `moon 0.1.20261104 (940aa18 2026-11-04)`,
matching `moonrun 0.1.20261104`, and core `0.10.20+65efd5b93`.
The CLI uses experimental `moonbitlang/core/async/fs` on **linear wasm**.
Its package is not enabled on js, wasm-gc or native; those existing library
backends retain their own checks/tests/builds. Only the module, core and crypto
package target declarations are expanded. No core runtime source is patched.

On the measured standard installation, `moon check cmd/bdf --target wasm`
fails because the core linear-wasm bundle is incomplete (first missing
`bigint/bigint.mi`; an earlier probe also lacked `async/aqueue/aqueue.mi`).
Do not replace global toolchain files or treat a failed build as supported.
Use an isolated copy of the matching core source and bundle it explicitly:

```sh
# CORE_SOURCE must point to the installed matching core source, not a download.
# For the measured installation it is $HOME/.moon/lib/core.
CORE_SOURCE="$HOME/.moon/lib/core"
CORE_COPY=$(mktemp -d)
python3 - "$CORE_SOURCE" "$CORE_COPY" <<'PY'
from pathlib import Path
import shutil, sys
source, dest = map(Path, sys.argv[1:])
assert 'version = "0.10.20+65efd5b93"' in (source / 'moon.mod').read_text()
shutil.copytree(source, dest, dirs_exist_ok=True,
                ignore=shutil.ignore_patterns('_build', '.git'))
PY
(cd "$CORE_COPY" && moon bundle --target wasm)
MOON_CORE_OVERRIDE="$CORE_COPY" python3 tests/cli/build.py
```

The build helper refuses a different moon version, absent override, mismatched
core version, or missing required bundle files with an unsupported-environment
message. It does not obtain dependencies or publish anything. Keep the isolated
copy for your run; the CLI and libraries are still experimental on this backend.

## Read-only execution contract

Create a moonrun policy containing only the input directory, for example:

```json
{"fs":{"read":["./synthetic-inputs"]}}
```

Relative roots are resolved against the policy file. No write, network or
process-spawn permission is required. Restrict the root to the files you intend
to inspect. Commands must use the `--` separator so moonrun does not consume
the CLI's help/version options:

```sh
WASM=_build/wasm/debug/build/cmd/bdf/bdf.wasm
moonrun --policy policy.json "$WASM" -- --help
moonrun --policy policy.json "$WASM" -- --version
moonrun --policy policy.json "$WASM" -- manifest 'synthetic-inputs/空 白.bdf'
moonrun --policy policy.json "$WASM" -- ls 'synthetic-inputs/空 白.bdf'
```

- `--help` and `--version`: stdout, exit 0. Version describes the module source
  version and experimental CLI, not a verified published coordinate.
- `manifest INPUT`: validate using `core.open_single`, then emit the existing
  `core.manifest_json` value as one JSON line. It is not a byte-for-byte copy of
  the original manifest. No decoding of every part or hash authentication is claimed.
- `ls INPUT`: one JSON object with `schema: "bdf-ls/1"`, `views` (id, kind) and
  `parts` (hash, kind). Array order follows the manifest. Strings are JSON-escaped;
  JSON object key ordering is not a separate contract.
- Invalid arguments: fixed usage on stderr, exit 2. No output-file argument exists.
- Read/format/type/size failures: fixed diagnostic on stderr, exit 1. An open/read
  deadline reports `bdf: input open/read timed out`. moonrun can additionally
  report its own sandbox denial on stderr. No input bytes appear in diagnostics.

## Safety boundaries

The reader allocates a fixed **16 MiB + 1 byte** buffer and reads at most that
many bytes before accepting/rejecting the input. It never reads the whole file
and then calls that a size check. Exactly 16 MiB is accepted if valid; one extra
byte fails. A copy of accepted bytes is subsequently allocated for core APIs.

The 2-second async deadline covers **open and read**, not just reads after open.
File type is checked on the opened handle; only regular files are read. A FIFO
without a writer (including a symlink to it) returns exit 1 around that deadline
in the measured linear-wasm runtime. Core's cancellable worker operation is
used without adding runtime code. A path-only precheck would not address a
replacement race, so it is not used as the safety gate. Symlinks to allowed
regular files are accepted; symlinks outside policy roots are denied.
Directory/type rejection and OS permissions remain separate from policy denial.
No write flag or file creation mode is requested.

This is **not a total memory or CPU sandbox**. Core permits manifest expansion
up to 256 MiB, parser allocations can add overhead, and the manifest command
currently parses/inflates twice through the two existing APIs. Synchronous
parsing is outside the async input deadline. The input-size cap does not bound
those resources. Use an external process time/memory limit for hostile files.
Exotic device drivers, network-filesystem stalls and other platforms have not
been established as cancellable by these local FIFO tests. Use policy roots
containing trusted regular files; this CLI is not a general safe device opener.
Concurrent file writers can also change bytes during a read; immutable input
snapshots are needed for a consistent inspection.

## Verification

```sh
MOON_CORE_OVERRIDE="$CORE_COPY" moon test cmd/bdf --target wasm
python3 tests/cli/readonly.py
```

The Python harness creates only synthetic files in a private temporary directory,
uses a read-only policy and checks stdout/stderr, JSON schema/order/escaping,
exit codes and unchanged hashes. It covers help/version, invalid/write options,
ASCII/Japanese/space paths, raw/deflated manifests, exact byte limit, oversize,
missing/empty/malformed/encrypted input, directories, policy denial, symlink
behavior and FIFO deadline/exit. OS permission denial is tested on non-root Unix;
FIFO/symlink cases depend on platform support. Its outer timeout detects a
failure of the internal deadline rather than treating a killed run as success.
The existing js/wasm-gc/native library regressions must also pass before review.
Mooncakes publication and clean-environment registry-coordinate execution remain
separate, unapproved work.

### Measured implementation checks (2026-11-17)

On Linux, a new isolated copy of the installed core source (not the earlier
research bundle) completed `moon bundle --target wasm` with 132 tasks. The build
helper then built the CLI and the [subprocess results](../tests/cli/results-linux.json)
passed all 24 cases, including non-root OS permission denial and both FIFO cases.
The linear-wasm helper unit tests passed 2/2. Existing library check/test/build
passed on js (3620 tests), wasm-gc (3535), and native (3533). No core runtime
source changes or package publication were made. Missing/default bundle and
nonexistent override paths were separately checked to fail, not silently fall back.
