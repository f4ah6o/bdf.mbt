"""One synthetic 128 pt slide with off-grid opaque pct5 at (37, 73)."""
import sys
from zipfile import ZIP_STORED, ZipFile, ZipInfo

p = "http://schemas.openxmlformats.org/presentationml/2006/main"
a = "http://schemas.openxmlformats.org/drawingml/2006/main"
o = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
r = "http://schemas.openxmlformats.org/package/2006/relationships"
def relationships(key, kind, path):
    return f'<Relationships xmlns="{r}"><Relationship Id="{key}" Type="{o}/{kind}" Target="{path}"/></Relationships>'

files = {
    "_rels/.rels": relationships("root", "officeDocument", "ppt/presentation.xml"),
    "ppt/presentation.xml": f'<p:presentation xmlns:p="{p}" xmlns:r="{o}"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst><p:sldSz cx="{128*12700}" cy="{128*12700}"/></p:presentation>',
    "ppt/_rels/presentation.xml.rels": relationships("rId1", "slide", "slides/slide1.xml"),
    "ppt/slides/slide1.xml": f'''<p:sld xmlns:p="{p}" xmlns:a="{a}">
<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>
<p:sp><p:nvSpPr><p:cNvPr id="2" name="Opaque pct5"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr>
<a:xfrm><a:off x="{37*12700}" y="{73*12700}"/><a:ext cx="{48*12700}" cy="{36*12700}"/></a:xfrm>
<a:prstGeom prst="rect"/><a:pattFill prst="pct5"><a:fgClr><a:srgbClr val="E0142E"/></a:fgClr><a:bgClr><a:srgbClr val="FFF1B0"/></a:bgClr></a:pattFill>
<a:ln><a:noFill/></a:ln></p:spPr></p:sp></p:spTree></p:cSld></p:sld>''',
}
with ZipFile(sys.argv[1], "x", compression=ZIP_STORED) as f:
    for path, contents in files.items():
        f.writestr(ZipInfo(path, (2026, 1, 1, 0, 0, 0)), contents)
