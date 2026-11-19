"""Check DATA export using pinned Parquet values and two separate Go references."""

import argparse
import base64
from copy import deepcopy
import csv
from hashlib import sha256
import io
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
PUBLIC_PROFILES = ("default", "keep-running", "internal-links", "images-none", "tables-files", "tables-none")
RELATED_PROFILES = ("default", "tables-files", "tables-none")
FIXTURES = ("basic", "codecs", "duckdb", "encodings", "geo", "legacy", "nested", "types", "variant")
BOUNDARIES = (99, 100, 101)
PREVIEW_LINE_ENDINGS = (("\r",), ("\r\n",), ("\r", "\r\n", "\n"))


def load_csv(raw):
    return list(csv.reader(io.StringIO(raw.decode("utf-8"), newline=""), strict=True))


def attachment(result):
    assert [item["name"] for item in result["files"]] == ["data.csv"], result["files"]
    return base64.b64decode(result["files"][0]["bytes"], validate=True)


def table_lines(result):
    return [line for line in result["markdown"].split("\n") if line.startswith("|")]


def preview_row(values):
    cells = []
    for value in values:
        escaped = "".join("\\" + char if char in "\\*_`[]<>|~" else char for char in value)
        cells.append(escaped.replace("\r\n", "\n").replace("\r", "\n").replace("\n", "<br>"))
    return "| " + " | ".join(cells) + " |"


def utc_projection(value):
    if not value:
        return value
    date, time = value.split(" ")
    seconds, _, fraction = time.partition(".")
    fraction = fraction.rstrip("0")
    return f"{date}T{seconds}" + ("." + fraction if fraction else "") + "Z"


def full_csv_reference(name, text):
    rows = load_csv(text.encode("utf-8"))
    columns = rows[0]
    timestamp_columns = {
        "basic": ("updated",),
        "legacy": ("ts",),
        "types": ("ts_s", "ts_ms", "ts_us", "ts_ns"),
    }[name]
    for row in rows[1:]:
        for column in timestamp_columns:
            index = columns.index(column)
            row[index] = utc_projection(row[index])
    if name == "types":
        index = columns.index("f64")
        rows[2][index], rows[3][index] = "+Inf", "-Inf"
        rows[2][columns.index("f64b")] = "1.23456789125e+08"
    return rows


def binary_values():
    source = bytes(range(40))
    complete = "0x" + source.hex()
    preview = "0x" + source[:32].hex() + f"… ({len(source)} bytes)"
    return complete, preview


def normalize_markdown_newlines(markdown):
    return markdown.replace("\r\n", "\n").replace("\r", "\n")


def check_preview(markdown, table, name, rendered_tables):
    shown = table[1:101]
    expected_columns = [len(table[0])] * (len(shown) + 1)
    assert len(rendered_tables) == 1 and rendered_tables[0]["columns"] == expected_columns, (
        name, "GFM table shape", rendered_tables, expected_columns
    )
    # The parsed table selects the source block to compare, not the other way around.
    row_lines = rendered_tables[0]["row_lines"]
    start = row_lines[0]
    end = start + len(shown) + 2
    assert row_lines == [start, *range(start + 2, end)], (name, "GFM table row positions", row_lines)
    lines = markdown.split("\n")[start:end]
    assert start >= 0 and len(lines) == len(shown) + 2, (name, "GFM table source block")
    assert lines[0] == preview_row(table[0]), (name, "GFM table header at parsed location", start)
    assert lines[1] == "|" + "---|" * len(table[0]), (name, "GFM table separator at parsed location", start)
    for index, (line, row) in enumerate(zip(lines[2:], shown, strict=True), start=1):
        expected = [preview_row(row)]
        if name == "types" and index == 3:
            # The bounded preview may keep its accurate abbreviation even after CSV improves.
            column = table[0].index("bin")
            expected = [preview_row(row[:column] + [value] + row[column + 1:])
                        for value in binary_values()]
        assert line in expected, (name, index, line, expected)


def matches_cells(table, expected):
    by_column = [dict(zip(table[0], row, strict=True)) for row in table[1:]]
    for (row, column), want in expected.items():
        assert by_column[row - 1][column] == want, (row, column, by_column[row - 1][column], want)


# Source-derived expected CSV rows for compression and encoder coverage.
codec_columns = ["none", "snappy", "gzip", "brotli", "zstd", "lz4"]
codec_rows = [codec_columns] + [
    [f"value {index % 10} " + "repeated text " * (index % 4) if index % 9 else ""] * 6
    for index in range(200)
]
encoding_columns = ["delta_i32", "delta_i64", "delta_length", "delta_bytes",
                    "split_f32", "split_f64", "split_i32", "rle_bool"]
encoding_rows = [[name for column in encoding_columns for name in (column, "plain_" + column)]]
for index in range(300):
    integer = "" if index % 17 == 5 else str((index * index * 7919) % 100003 - 50000)
    scalar = "" if index % 13 == 4 else f"{index * 0.25 - 10:g}"
    values = [
        integer,
        "" if index % 23 == 3 else str((index - 150) * 12345678901),
        "" if index % 19 == 7 else f"word-{index % 37}-" + "x" * (index % 5),
        f"prefix/{index // 3:04d}/{'abc'[index % 3]}",
        scalar,
        scalar,
        integer,
        "" if index % 11 == 2 else str(index % 3 == 0).lower(),
    ]
    encoding_rows.append([value for value in values for _ in range(2)])


# Samples selected from the pinned generator's values and verified with the extracted Parquet.
EXPECTED_CELLS = {
    "basic": {(1, "price"): "1200.00", (2, "price"): "35.50", (1, "tags"): '["red", "blue"]',
              (2, "tags"): "[]", (3, "tags"): "", (1, "size"): '{"w": 1920, "h": 1080}'},
    "duckdb": {(1, "v"): "42", (2, "v"): '"text"', (1, "u"): "b5f3c2de-0a41-4d4b-9f3e-1c2d3e4f5a6b",
               (1, "iv"): "P3D", (2, "iv"): "P1Y2M3DT4H5M6.5S", (1, "g"): "POINT (1 2)"},
    "geo": {(1, "geometry"): "POINT (139.767 35.681)", (2, "geometry"): "LINESTRING (0 0, 1.5 2, 3 0)",
            (7, "geometry"): "POINT Z (1 2 3)", (8, "geometry"): "POINT EMPTY", (9, "geometry"): ""},
    "legacy": {(1, "ts"): "2024-01-01T20:34:56.123456Z", (2, "ts"): "1900-01-01T00:00:00Z",
               (1, "list"): "[1, 2]", (2, "list"): "[]", (3, "list"): ""},
    "nested": {(1, "list"): "[1, 2]", (2, "list"): "[]", (3, "list"): "", (2, "list_list"): "[[], null]",
               (1, "map_struct"): '{1: {"ok": true}}', (1, "deep"): "[[[1, 2], [3]], [[4]]]"},
    "types": {(3, "u64"): str(2**64 - 1), (1, "dec30"): "-12345678901234567890123456.7890",
              (3, "dec30"): "42.0000", (2, "bin"): "0x000102ff", (2, "ts_ns"): "1969-12-31T23:59:59.999999999Z"},
    "variant": {(1, "obj"): '{"a": 1, "b": "x"}', (1, "arr"): "[1, 2]", (3, "arr"): "[]",
                (4, "obj"): "5", (4, "arr"): '"not a list"', (5, "arr"): "[4, null]"},
}
GO_WARNINGS = {
    "codecs": 'column "brotli": the Brotli codec',
    "encodings": 'column "delta_i32": the encoding 5',
    "types": 'column "i8": the Zstandard codec',
}

def validate(actual, sources, go_outputs, gfm_shapes):
    assert all(result['ok'] and result['warnings'] == [] for result in actual.values())
    gaps = []
    markdown = {name: normalize_markdown_newlines(actual["associated", name, "default"]["markdown"])
                for name in sources}
    for size in BOUNDARIES:
        name = f"rows{size}"
        markdown[name] = normalize_markdown_newlines(actual["boundary", name, "default"]["markdown"])
    shapes = gfm_shapes(markdown)
    assert shapes.keys() == markdown.keys(), "GFM shape result keys"
    for name, manifest in sources.items():
        columns = [column["name"] for column in manifest["columns"]]
        rows = manifest["rows"]
        public = actual["public", name, "tables-files"]
        related = actual["associated", name, "tables-files"]
        preview = actual["associated", name, "default"]
        payload = attachment(public)
        assert payload == attachment(related), name
        assert public["tables"] == related["tables"] == 1, name
        assert table_lines(public) == table_lines(actual["public", name, "tables-none"]), name
        assert not table_lines(related), name
        assert "(data.csv)" in public["markdown"] and "(data.csv)" in related["markdown"], name
        table = load_csv(payload)
        assert table[0] == columns and len(table) == rows + 1, name
        assert all(len(row) == len(columns) for row in table), name
        if name in EXPECTED_CELLS:
            matches_cells(table, EXPECTED_CELLS[name])

        if name in ("codecs", "encodings"):
            source_table = codec_rows if name == "codecs" else encoding_rows
            assert table == source_table, name
            assert payload == manifest["csv"].encode("utf-8"), name
        if name in ("duckdb", "geo", "nested", "variant"):
            assert payload == manifest["csv"].encode("utf-8"), name
        if name in ("basic", "legacy", "types"):
            reference = full_csv_reference(name, manifest["csv"])
            if name == "types":
                column = columns.index("bin")
                complete, shortened = binary_values()
                emitted = table[3][column]
                assert emitted in (complete, shortened), ("types/bin differs from the source prefix or length", emitted)
                if emitted == shortened:
                    gaps.append({"fixture": name, "row": 3, "column": "bin",
                                 "source_hex": complete, "exported": emitted})
                reference[3][column] = emitted
            assert table == reference, (name, "CSV differs from the source value projection")

        check_preview(markdown[name], table, name, shapes[name])
        assert preview['tables'] == (2 if rows > 100 else 1), name
        if rows > 100:
            assert attachment(preview) == payload and "(data.csv)" in preview["markdown"], name
        else:
            assert not preview["files"] and "(data.csv)" not in preview["markdown"], name

        for profile in PUBLIC_PROFILES:
            if profile == "tables-files":
                continue
            out = actual["public", name, profile]
            assert out["tables"] == 0 and not out["files"] and table_lines(out) == table_lines(actual["public", name, "tables-none"]), (name, profile)
        out = actual["associated", name, "tables-none"]
        assert out["tables"] == 0 and not out["files"] and not table_lines(out), name

        for kind in ("public", "associated"):
            ref = go_outputs[kind, name, "tables-files"]
            if name in GO_WARNINGS:
                assert len(ref["warnings"]) == 1 and GO_WARNINGS[name] in ref["warnings"][0], name
                assert ref["tables"] == 0 and not ref["files"], name
            else:
                assert ref["tables"] == 1 and not ref["warnings"], name
                ref_table = load_csv(attachment(ref))
                assert ref_table[0] == columns and len(ref_table) == rows + 1, name
                source_group_columns = {
                    "basic": ("tags", "size"), "duckdb": ("v",), "geo": (), "legacy": ("list",),
                    "nested": tuple(columns), "variant": ("obj", "arr"),
                }
                for group in source_group_columns[name]:
                    index = columns.index(group)
                    assert all(not row[index] for row in ref_table[1:]), (name, group)

    for size in BOUNDARIES:
        name = f"rows{size}"
        inline = actual["boundary", name, "default"]
        files = actual["boundary", name, "tables-files"]
        none = actual["boundary", name, "tables-none"]
        values = [[f"row-{index}\rnext", f"right-{index}"] for index in range(1, size + 1)]
        check_preview(markdown[name], [["Header", "Right"], *values], name, shapes[name])
        payload = attachment(files)
        assert load_csv(payload) == [["Header", "Right"], *values], name
        assert files["tables"] == 1 and not table_lines(files) and "(data.csv)" in files["markdown"], name
        assert not none["files"] and none["tables"] == 0 and not table_lines(none), name
        assert inline["tables"] == (2 if size > 100 else 1), name
        if size > 100:
            assert attachment(inline) == payload and "(data.csv)" in inline["markdown"], name
        else:
            assert not inline["files"] and "(data.csv)" not in inline["markdown"], name
    return gaps


def edit_csv(result, old, new):
    file = result["files"][0]
    raw = base64.b64decode(file["bytes"], validate=True)
    assert old in raw, old
    file["bytes"] = base64.b64encode(raw.replace(old, new, 1)).decode("ascii")


def validate_mutations(actual, validate_results):
    actual = {key: {**result, "markdown": normalize_markdown_newlines(result["markdown"])}
              for key, result in actual.items()}

    def reject(case, expected_error=None):
        try:
            validate_results(case)
        except AssertionError as error:
            if expected_error:
                assert expected_error in str(error), error
        else:
            raise AssertionError("validator accepted a data regression")

    changed = deepcopy(actual)
    changed["associated", "codecs", "default"]["files"] = []
    reject(changed)

    changed = deepcopy(actual)
    for kind in ("associated", "public"):
        edit_csv(changed[kind, "basic", "tables-files"], b"1200.00", b"1200")
    reject(changed, "1200.00")

    changed = deepcopy(actual)
    for kind in ("associated", "public"):
        edit_csv(changed[kind, "basic", "tables-files"], b",-8.25,", b",,")
    reject(changed, "CSV differs from the source value projection")

    changed = deepcopy(actual)
    preview = changed["associated", "geo", "default"]
    assert "POINT (139.767 35.681)" in preview["markdown"]
    preview["markdown"] = preview["markdown"].replace("POINT (139.767 35.681)", "", 1)
    reject(changed, "geo")

    original = actual["associated", "geo", "default"]
    header, separator, first, *rows = table_lines(original)
    block = "\n".join((header, separator, first, *rows))
    decoy = "\n".join(("Other | columns", "--- | ---", *(["Unrelated | values"] * (len(rows) + 1))))
    fenced = "```markdown\n" + block + "\n```"
    for replacement, error in (
        ("\n".join((header, "", separator, first, *rows)), "GFM table shape"),
        ("\n".join((header, separator, first, "", *rows)), "GFM table shape"),
        ("\n".join((header, separator, first, "", "A separate paragraph.", "", *rows)),
         "GFM table shape"),
        (fenced, "GFM table shape"),
        ("~~~\n\n" + block + "\n~~~", "GFM table shape"),
        ("<!--\n" + block + "\n-->", "GFM table shape"),
        ("\n".join("    " + line for line in block.split("\n")), "geo"),
        ("\n".join("\t" + line for line in block.split("\n")), "geo"),
        ("\n".join("> " + line for line in block.split("\n")), "geo"),
        ("<div>\n" + block + "\n</div>", "GFM table shape"),
        (fenced + "\n\n" + decoy, "GFM table header at parsed location"),
        (decoy + "\n\n<!--\n" + block + "\n-->", "GFM table header at parsed location"),
    ):
        changed = deepcopy(actual)
        changed["associated", "geo", "default"]["markdown"] = original["markdown"].replace(block, replacement, 1)
        reject(changed, error)

    for opener, closer in (("<!--", "-->"), ("```markdown", "```")):
        changed = deepcopy(actual)
        changed["associated", "geo", "default"]["markdown"] = (
            "先行文 🧪\r" + opener + "\n\n" + original["markdown"] + "\n" + closer + "\n"
        )
        reject(changed, "GFM table shape")

    for newline in ("\r\n", "\r"):
        changed = deepcopy(actual)
        changed["associated", "geo", "default"]["markdown"] = original["markdown"].replace("\n", newline)
        assert validate_results(changed) == validate_results(actual), newline

    changed = deepcopy(actual)
    preview = changed["boundary", "rows101", "default"]
    line = "| row-100<br>next | right-100 |\n"
    assert line in preview["markdown"]
    preview["markdown"] = preview["markdown"].replace(line, "", 1)
    reject(changed, "rows101")

    complete, truncated = binary_values()
    prefix, _, _ = truncated.partition("…")
    # Construct both supported states independently of the candidate's current binary output.
    table = load_csv(attachment(actual["public", "types", "tables-files"]))
    original = table[3][table[0].index("bin")]

    def binary_case(value):
        changed = deepcopy(actual)
        for kind in ("associated", "public"):
            edit_csv(changed[kind, "types", "tables-files"], original.encode(), value.encode())
        return changed

    assert len(validate_results(binary_case(truncated))) == 1
    for value in ("", prefix[:-1] + "0… (40 bytes)", prefix + "… (41 bytes)"):
        reject(binary_case(value), "types/bin differs from the source prefix or length")
    assert validate_results(binary_case(complete)) == []


def validate_suite(actual, validate_results):
    gaps = validate_results(actual)
    validate_mutations(actual, validate_results)
    return gaps


def validate_line_endings(actual, validate_results, gaps):
    for endings in PREVIEW_LINE_ENDINGS:
        changed = deepcopy(actual)
        for (kind, _, profile), result in changed.items():
            if kind not in ("associated", "boundary") or profile != "default":
                continue
            lines = normalize_markdown_newlines(result["markdown"]).split("\n")
            result["markdown"] = "".join(
                line + endings[index % len(endings)] for index, line in enumerate(lines[:-1])
            ) + lines[-1]
        assert validate_suite(changed, validate_results) == gaps, endings


def invoke(command, cwd=None, env=None, stdin=None, timeout=30):
    return subprocess.run(command, cwd=cwd, env=env, input=stdin, check=True,
                          stdout=subprocess.PIPE, text=True, timeout=timeout).stdout


def check_inputs(upstream):
    pin = json.loads((HERE / "export-audit-upstream.json").read_text())
    extra = json.loads((HERE / "related-data-upstream.json").read_text())
    public = {f"testdata/parquet/{name}.bdf": pin["fixtures"][f"testdata/parquet/{name}.bdf"]
              for name in FIXTURES}
    for name, digest in {**pin["sources"], **public, **extra}.items():
        assert sha256((upstream / name).read_bytes()).hexdigest() == digest, name


def run(args, scratch):
    check_inputs(args.upstream)
    for kind in ("associated", "boundary"):
        (scratch / kind).mkdir()
    env = {**os.environ, "GOTOOLCHAIN": "local", "GOPROXY": "off", "GOSUMDB": "off"}
    go = {name: scratch / name for name in ("related-data-oracle", "export-audit-oracle")}
    for name, path in go.items():
        invoke([args.go, "build", "-o", path, HERE / (name + ".go")],
               cwd=args.upstream, env=env, timeout=180)
    sources = json.loads(invoke([go["related-data-oracle"], args.upstream, scratch, *FIXTURES]))
    assert set(sources) == set(FIXTURES), sources.keys()

    cases = []
    for kind, names, base, profiles in (
        ("public", FIXTURES, args.upstream / "testdata/parquet", PUBLIC_PROFILES),
        ("associated", FIXTURES, scratch / "associated", RELATED_PROFILES),
        ("boundary", tuple(f"rows{size}" for size in BOUNDARIES), scratch / "boundary", RELATED_PROFILES),
    ):
        cases.extend({"kind": kind, "name": name, "profile": profile, "path": str(base / (name + ".bdf"))}
                     for name in names for profile in profiles)
    output = invoke([args.node, HERE / "related-data-probe.mjs", args.candidate], stdin=json.dumps(cases))
    actual = {}
    for line in output.splitlines():
        record = json.loads(line)
        key = (record["kind"], record["name"], record["profile"])
        assert key not in actual, key
        actual[key] = record["result"]
    assert set(actual) == {(item["kind"], item["name"], item["profile"]) for item in cases}
    go_outputs = {}
    for item in cases:
        if item["kind"] != "boundary":
            key = (item["kind"], item["name"], item["profile"])
            go_outputs[key] = json.loads(invoke([go["export-audit-oracle"], item["path"], item["profile"]]))
    assert all(result["ok"] for result in go_outputs.values())
    def gfm_shapes(markdown):
        return json.loads(invoke([go["related-data-oracle"], "table-shapes"], stdin=json.dumps(markdown)))

    def validate_results(results):
        return validate(results, sources, go_outputs, gfm_shapes)

    gaps = validate_suite(actual, validate_results)
    validate_line_endings(actual, validate_results, gaps)
    return len(actual), gaps


def main():
    if not __debug__:
        raise SystemExit("run without Python optimization so assertion checks are enabled")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=lambda path: Path(path).resolve())
    parser.add_argument("--candidate", type=lambda path: Path(path).resolve(), default=
                        HERE.parent.parent / "_build/js/debug/build/compat/markdown/export-audit/export-audit.js")
    parser.add_argument("--go", required=True, help="absolute path to the pinned Go 1.27 toolchain")
    parser.add_argument("--node", default="node")
    parser.add_argument("--strict-binary", action="store_true")
    args = parser.parse_args()
    args.go = str(Path(args.go).resolve())
    with TemporaryDirectory(prefix="bdf-related-data-") as scratch:
        cases, gaps = run(args, Path(scratch))
    print(json.dumps({"source_backed_regression": "PASS", "cases": cases, "mutation_controls": 26,
                      "line_ending_controls": len(PREVIEW_LINE_ENDINGS),
                      "lossless_binary": "FAIL" if gaps else "PASS", "known_fidelity_gaps": gaps},
                     ensure_ascii=False, indent=2))
    return 1 if args.strict_binary and gaps else 0


if __name__ == "__main__":
    raise SystemExit(main())
