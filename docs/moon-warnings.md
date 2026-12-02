# MoonBit warning baseline

The npm release workflow requires warning-free JS and Wasm GC bundle builds.
It uses `moon build --deny-warn` for compiler diagnostics and checks the
build output for Moon's package configuration warnings before packaging.
Use a fresh target directory to verify this gate locally. Structural
trait implementations retained for white-box test comparisons are marked
on the corresponding type declarations.

On 2026-11-15 the retained `convert/all` dependency graph was checked on JS
and wasm-gc using `moon 0.1.20261029` and `moonc v0.10.19+97801ee1b`.
Both targets emitted 1,443 repository compiler warnings, with no errors.
The baseline files in this directory contain per-class counts. This is a
fixed toolchain and package selection, not the number of warnings for the
entire repository or for a later compiler. The retained-scope check over all
supported packages measured 1,810 JS and 1,765 wasm-gc compiler warnings on
the same toolchain; those totals use a broader selection than the baselines.

Use fresh target directories: cached builds can omit diagnostics. With the
same toolchain and dependencies installed, from the repository root:

```sh
mkdir -p _scratch
warning_run=$(mktemp -d "$PWD/_scratch/moon-warnings.XXXXXX")
moon check convert/all --target js --output-json --target-dir "$warning_run/js" > "$warning_run/js.jsonl" 2>&1
moon check convert/all --target wasm-gc --output-json --target-dir "$warning_run/wasm" > "$warning_run/wasm.jsonl" 2>&1
node .github/local/moon-warnings.mjs "$warning_run/js.jsonl" docs/moon-warning-baseline-js.json
node .github/local/moon-warnings.mjs "$warning_run/wasm.jsonl" docs/moon-warning-baseline-wasm-gc.json
node --test .github/local/moon-warnings.test.mjs
```

The summary counts structured compiler warnings whose paths are inside this
repository, excluding dependencies and generated directories. It exits 1 if
any class increases, 2 for an invalid or incomplete log, and 0 otherwise.
Counts cannot detect an added warning offset by a removed warning in the same
class; inspect the diagnostics when a change could have that effect. Package
manifest duplicate-import/alias warnings are plain text, outside the JSON
counts, and must be checked separately in the same logs. At this revision the
remaining duplicate import is in the dormant Gerber package and the two
remaining alias warnings are in dormant MML and MusicXML compatibility
packages. The maintained packages' duplicate warnings were removed.

This comparison is advisory rather than a mandatory verification gate:
compiler and dependency updates can change warning vocabulary or counts.
Rebaseline only after reviewing the diagnostics and documenting the toolchain
and scope; never use a lower or incomplete run to hide regressions.

`deprecated_syntax` has multiple causes (for example, deprecated string byte
escapes and inferred error effects), so fix it by diagnostic and package,
with focused tests rather than a blanket `derive` replacement.
`implicit_impl_as_method` changes can alter visible methods: decide per type
whether to declare an extension or avoid promotion, compare `moon info`, and
preserve public APIs. Reserved identifiers require a separate compatibility
review tracked by `issues/done/20261115-moonbit-reserved-keywords.md`.

## Reserved keyword cleanup on 2026-11-15

With the same compiler and fresh target directories, the `convert/all` graph
reports six `reserved_keyword` diagnostics on both JS and wasm-gc, down from
307 in the historical baseline above. A separate check of every retained
package reports eight on each target. They refer to public APIs:
`XlsxWorkbook.package` (2), `ZipEntry.method` (3), `HttpRequest.method` (2),
and `SpecimenNames.local` (1). Keep these names until a compatible migration
and notice for consumers are planned. The diagnostic counts include uses, not
just declarations. The original baseline files remain unchanged as historical
reference. The complete retained test suite passed on all three targets.
