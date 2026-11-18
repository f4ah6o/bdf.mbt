# Fixed-upstream standalone Value fixtures

Run from the repository root:

```sh
python3 compat/html/values/generate.py /path/to/shibukawa-bdf-a5e4d7a6
```

The generator verifies SHA-256 of upstream `encoding/htmlro/value.go`,
`entity.go`, and `table.go`, copies only those files into a temporary Go package,
and executes a synthetic test using the original `Value.AppendTo` and
`NeedsDecoding`. No module download or network is required. Go 1.25.5 was used.
Output is `encoding/htmlro/value_fixtures_wbtest.mbt` (203 cases).

Inputs include the fixed upstream TestValueDecoding examples, single-pass
boundaries, malformed references, BOM, NUL, CRLF and invalid UTF-8. The seven
flag combinations are recorded in the generator and correspond to the package
README. The test does not execute the upstream Reader: it tests these explicit
Value flags. Comment/Doctype flags were determined from pinned `Reader.Text()`
and `scan.next`, not from generic HTML assumptions.

Source: `shibukawa/bdf` commit `a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22`.
The generator does not distribute upstream source. See
[upstream repository MIT](../../../licenses/Shibukawa-bdf.txt), the
[package Go Authors BSD license](../../../encoding/htmlro/LICENSE) and the
[entity table attribution](../entities/LICENSE).
