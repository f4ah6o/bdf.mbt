"""Write a deterministic, entirely synthetic workbook; no external asset is read."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
types = 'application/vnd.openxmlformats-officedocument.spreadsheetml.'
parts = {}


def relationships(items):
    return '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + ''.join(
        f'<Relationship Id="rId{i}" Type="{rel}/{kind}" Target="{target}"/>'
        for i, (kind, target) in enumerate(items, 1)) + '</Relationships>'


sheets = [('First', 'worksheets/sheet1.xml'), ('Secret', 'worksheets/sheet2.xml'),
          ('Second', 'worksheets/sheet3.xml'), ('Chart', 'chartsheets/sheet4.xml')]
parts['_rels/.rels'] = relationships([('officeDocument', 'xl/workbook.xml')])
parts['xl/_rels/workbook.xml.rels'] = relationships([
    ('chartsheet' if name == 'Chart' else 'worksheet', part) for name, part in sheets
] + [('styles', 'styles.xml'), ('sharedStrings', 'sharedStrings.xml')])
parts['xl/workbook.xml'] = f'<workbook xmlns="{ns}" xmlns:r="{rel}"><sheets>' + ''.join(
    f'<sheet name="{name}" sheetId="{i}" r:id="rId{i}" state="{("hidden" if name == "Secret" else "visible")}"/>'
    for i, (name, _) in enumerate(sheets, 1)) + '</sheets></workbook>'
parts['xl/styles.xml'] = f'<styleSheet xmlns="{ns}"><fonts count="1"><font><sz val="11"/><name val="Calibri"/></font></fonts><fills count="4">' + ''.join(
    '<fill><patternFill patternType="solid"><fgColor rgb="' + rgb + '"/></patternFill></fill>' if rgb else '<fill><patternFill patternType="none"/></fill>'
    for rgb in ['', 'FFCE3109', 'FF204AE7', 'FF158028']) + '</fills><borders><border/></borders><cellXfs count="4">' + ''.join(
    f'<xf numFmtId="0" fontId="0" fillId="{i}" borderId="0" xfId="0" applyFill="1"/>' for i in range(4)) + '</cellXfs></styleSheet>'
parts['xl/sharedStrings.xml'] = f'<sst xmlns="{ns}"><si><t>Alpha</t></si><si><t>Omega</t></si></sst>'
for i, (name, part) in enumerate(sheets):
    if name == 'Chart':
        parts['xl/'+part] = f'<chartsheet xmlns="{ns}"/>'
        continue
    rows = ''
    for n in [1, 2, 30, 31]:
        style = (1 if n < 30 else 2) if i == 0 else 3
        formula = '<c r="C31"><f>1+1</f></c>' if n == 31 and name == 'Second' else ''
        rows += f'<row r="{n}" ht="28" customHeight="1"><c r="A{n}" s="{style}" t="s"><v>{int(n>=30)}</v></c><c r="B{n}" s="{style}"><v>{n}</v></c>{formula}</row>'
    parts['xl/'+part] = f'<worksheet xmlns="{ns}"><cols><col min="1" max="2" width="16" customWidth="1"/></cols><sheetData>{rows}</sheetData><mergeCells count="1"><mergeCell ref="A2:B2"/></mergeCells><pageSetup paperSize="9"/><rowBreaks count="1" manualBreakCount="1"><brk id="29" min="0" max="16383" man="1"/></rowBreaks></worksheet>'
overrides = [('workbook.xml','sheet.main'),('styles.xml','styles'),('sharedStrings.xml','sharedStrings')] + [
    (part,'chartsheet' if name == 'Chart' else 'worksheet') for name, part in sheets]
parts['[Content_Types].xml'] = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' + ''.join(
    f'<Override PartName="/xl/{part}" ContentType="{types}{kind}+xml"/>' for part, kind in overrides) + '</Types>'
with ZipFile(Path(__file__).with_name('synthetic.xlsx'), 'w') as z:
    for path, xml in sorted(parts.items()):
        z.writestr(ZipInfo(path), xml, compress_type=ZIP_DEFLATED)

# A separate workbook makes a chart on the first sheet read a later sheet.
chart_ns = 'http://schemas.openxmlformats.org/drawingml/2006/chart'
draw_ns = 'http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing'
a_ns = 'http://schemas.openxmlformats.org/drawingml/2006/main'
parts['xl/drawings/shared.xml'] = f'<xdr:wsDr xmlns:xdr="{draw_ns}" xmlns:a="{a_ns}" xmlns:c="{chart_ns}" xmlns:r="{rel}"><xdr:absoluteAnchor><xdr:pos x="0" y="0"/><xdr:ext cx="2200000" cy="1500000"/><xdr:graphicFrame><a:graphic><a:graphicData uri="{chart_ns}"><c:chart r:id="rId1"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:absoluteAnchor></xdr:wsDr>'
parts['xl/drawings/_rels/shared.xml.rels'] = relationships([('chart','../charts/chart.xml')])
parts['xl/charts/chart.xml'] = f'<c:chartSpace xmlns:c="{chart_ns}"><c:chart><c:plotArea><c:barChart><c:barDir val="col"/><c:grouping val="clustered"/><c:ser><c:idx val="0"/><c:order val="0"/><c:val><c:numRef><c:f>Second!$B$1:$B$2</c:f></c:numRef></c:val></c:ser></c:barChart></c:plotArea></c:chart></c:chartSpace>'
for directory, file in [('worksheets','sheet1.xml'), ('chartsheets','sheet4.xml')]:
    parts[f'xl/{directory}/_rels/{file}.rels'] = relationships([('drawing','../drawings/shared.xml')])
    key = f'xl/{directory}/{file}'
    if directory == 'chartsheets':
        parts[key] = f'<chartsheet xmlns="{ns}" xmlns:r="{rel}"><drawing r:id="rId1"/></chartsheet>'
    else:
        parts[key] = parts[key].replace('</worksheet>', f'<drawing xmlns:r="{rel}" r:id="rId1"/></worksheet>')
parts['[Content_Types].xml'] = parts['[Content_Types].xml'].replace('</Types>', '<Override PartName="/xl/drawings/shared.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/><Override PartName="/xl/charts/chart.xml" ContentType="application/vnd.openxmlformats-officedocument.drawingml.chart+xml"/></Types>')
with ZipFile(Path(__file__).with_name('cross-sheet.xlsx'), 'w') as z:
    for path, xml in sorted(parts.items()):
        z.writestr(ZipInfo(path), xml, compress_type=ZIP_DEFLATED)

def variant(name, additions):
    with ZipFile(Path(__file__).with_name('synthetic.xlsx')) as base:
        data = {key:base.read(key) for key in base.namelist()}
    data.update(additions)
    with ZipFile(Path(__file__).with_name(name+'.xlsx'), 'w') as dest:
        for key, value in sorted(data.items()):
            dest.writestr(ZipInfo(key), value, compress_type=ZIP_DEFLATED)

key = 'xl/worksheets/sheet1.xml'
with ZipFile(Path(__file__).with_name('synthetic.xlsx')) as base:
    first = base.read(key).decode()
link = f'<hyperlinks><hyperlink ref="A1" xmlns:r="{rel}" r:id="h1"/></hyperlinks>'
links = '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="h1" Type="'+rel+'/hyperlink" Target="https://example.com/" TargetMode="External"/></Relationships>'
linkpath = 'xl/worksheets/_rels/sheet1.xml.rels'
variant('link',{key:first.replace('</worksheet>',link+'</worksheet>'),linkpath:links})
variant('invalid-url',{key:first.replace('</worksheet>',link+'</worksheet>'),linkpath:links.replace('example.com/', 'example.com/foo%zz')})
variant('duplicate',{linkpath:links.replace('</Relationships>',links[links.index('<Relationship Id='):])})
variant('invalid',{linkpath:'<Relationships'})
variant('broken',{'xl/worksheets/sheet3.xml':b'<worksheet><sheetData><row><c'})
import struct, zlib
def png_chunk(kind, body):
    return struct.pack('>I',len(body))+kind+body+struct.pack('>I',zlib.crc32(kind+body))
png = b'\x89PNG\r\n\x1a\n'+png_chunk(b'IHDR',struct.pack('>IIBBBBB',2,2,8,2,0,0,0))+png_chunk(b'IDAT',zlib.compress(bytes.fromhex('00ff000000ff00000000ffffffff')))+png_chunk(b'IEND',b'')
variant('picture',{'xl/workbook.xml':f'<workbook xmlns="{ns}" xmlns:r="{rel}"><sheets><sheet name="First" sheetId="1" r:id="rId1"/></sheets></workbook>',key:first.replace('</worksheet>',f'<drawing xmlns:r="{rel}" r:id="rId1"/></worksheet>'),
 linkpath:relationships([('drawing','../drawings/picture.xml')]),
 'xl/drawings/picture.xml':f'<wsDr xmlns:a="{a_ns}" xmlns:r="{rel}"><oneCellAnchor><from><col>3</col><colOff>0</colOff><row>1</row><rowOff>0</rowOff></from><ext cx="914400" cy="457200"/><pic><nvPicPr><cNvPr id="1" name="Picture" descr="Synthetic picture"/><cNvPicPr/></nvPicPr><blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></blipFill><spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></spPr></pic><clientData/></oneCellAnchor></wsDr>',
 'xl/drawings/_rels/picture.xml.rels':relationships([('image','../media/synthetic.png')]),'xl/media/synthetic.png':png})

with ZipFile(Path(__file__).with_name('synthetic.xlsx')) as base:
    second = base.read('xl/worksheets/sheet3.xml').decode()
    ct = base.read('[Content_Types].xml').decode()
pad = '<!--' + ' ' * (1024*1024) + '-->'
variant('batched',{key:first+pad,'xl/worksheets/sheet3.xml':second+pad})
variant('ambiguous-type',{'[Content_Types].xml':ct.replace('worksheet+xml','chartsheet+xml')})
variant('internal',{linkpath:links.replace('TargetMode="External"','TargetMode="Internal"')})
variant('mixed-rel',{linkpath:links.replace('</Relationships>','<Relationship Id="x" Type="'+rel+'/comments" Target="../comments.xml"/></Relationships>')})
variant('alias',{'xl/worksheets/SHEET1.XML':first})
