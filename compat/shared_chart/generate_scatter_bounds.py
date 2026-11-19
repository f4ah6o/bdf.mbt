"""Derive scatter boundary fixtures from the three generated scatter routes."""

import json
from pathlib import Path
import sys
from zipfile import ZipFile

if len(sys.argv) != 3:
    raise SystemExit("usage: generate_scatter_bounds.py INPUT_DIRECTORY NEW_OUTPUT_DIRECTORY")
source, output = map(Path, sys.argv[1:])
output.mkdir()

routes = {
    "scatter-numeric.pptx": "ppt/charts/chart1.xml",
    "scatter-numeric.xlsx": "xl/charts/chart1.xml",
    "scatter-numeric-sheet.xlsx": "xl/charts/chart1.xml",
}
variants = {
    "limit": "1000000000000",
    "above-limit": "1000000000001",
    "unix-ms": "1700000000000",
}
cases = []
for name, chart_path in routes.items():
    for variant, value in variants.items():
        case = f"{variant}-{name}"
        with ZipFile(source / name) as before, ZipFile(output / case, "x") as after:
            for entry in before.infolist():
                data = before.read(entry)
                if entry.filename == chart_path:
                    tag = b'<c:pt idx="0"><c:v>0</c:v></c:pt>'
                    start = data.index(b"<c:xVal>")
                    end = data.index(b"</c:xVal>", start)
                    cache = data[start:end]
                    assert cache.count(tag) == 1
                    data = data[:start] + cache.replace(tag, tag.replace(b">0<", f">{value}<".encode())) + data[end:]
                after.writestr(entry, data)
        cases.append({"name": case, "legacy": variant != "limit"})
(output / "cases.json").write_text(json.dumps(cases, indent=2) + "\n")
