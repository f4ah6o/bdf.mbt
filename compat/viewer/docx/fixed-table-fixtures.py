"""Generate small, local-only progressive DOCX controls without dependencies."""
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

NS = "http://schemas.openxmlformats.org"
HEAD = "<w:p><w:r><w:t>FirstPageInk</w:t></w:r></w:p>"
LEAD = "<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>SecondPageLead</w:t></w:r></w:p>"
TABLE = (
    '<w:tbl><w:tblPr><w:tblW w:w="1800" w:type="dxa"/>'
    '<w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid><w:gridCol w:w="1800"/>'
    '</w:tblGrid><w:tr><w:trPr><w:cantSplit/><w:trHeight w:val="360" w:hRule="exact"/>'
    '</w:trPr><w:tc><w:tcPr><w:tcW w:w="1800" w:type="dxa"/></w:tcPr>'
    '<w:p><w:r><w:t>FixedCellInk</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'
)
SECTION = (
    '<w:sectPr><w:pgSz w:w="8640" w:h="8640"/>'
    '<w:pgMar w:top="720" w:right="720" w:bottom="720" w:left="720"/></w:sectPr>'
)
TYPES = (
    f'<Types xmlns="{NS}/package/2006/content-types">'
    '<Override PartName="/word/document.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>'
)
RELS = (
    f'<Relationships xmlns="{NS}/package/2006/relationships">'
    f'<Relationship Id="rId1" Type="{NS}/officeDocument/2006/relationships/officeDocument" '
    'Target="word/document.xml"/></Relationships>'
)

def write(out, name, body):
    items = {
        "[Content_Types].xml": TYPES,
        "_rels/.rels": RELS,
        "word/document.xml": (
            f'<w:document xmlns:w="{NS}/wordprocessingml/2006/main"><w:body>'
            + body + SECTION + "</w:body></w:document>"
        ),
    }
    with ZipFile(out / (name + ".docx"), "x") as archive:
        for path, xml in items.items():
            item = ZipInfo(path)
            item.compress_type = ZIP_DEFLATED
            archive.writestr(item, xml)

if __name__ == "__main__":
    out = Path(sys.argv[1])
    positive = HEAD + LEAD
    cases = {
        "fixed": positive + TABLE,
        "no-table": positive,
        "overflow": positive + TABLE.replace('w:val="360"', 'w:val="7200"'),
        "auto-height": positive + TABLE.replace('w:hRule="exact"', 'w:hRule="atLeast"'),
        "first-page": HEAD + TABLE + LEAD,
        "uncertain-width": positive + TABLE.replace('<w:gridCol w:w="1800"/>', '<w:gridCol w:w="1700"/>'),
        "missing-cantsplit": positive + TABLE.replace("<w:cantSplit/>", ""),
        "non-ascii-cell": positive + TABLE.replace("FixedCellInk", "日本語"),
        "cell-wrap": positive + TABLE.replace("FixedCellInk", "LongCellInk " * 24),
    }
    for name, body in cases.items():
        write(out, name, body)
