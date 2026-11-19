from pathlib import Path
from zipfile import ZipFile,ZipInfo,ZIP_DEFLATED
import json,hashlib
import sys
if len(sys.argv)!=2: raise SystemExit('usage: generate.py NEW_INPUT_DIRECTORY')
out=Path(sys.argv[1]);out.mkdir(exist_ok=False)
R='http://schemas.openxmlformats.org/officeDocument/2006/relationships';A='http://schemas.openxmlformats.org/drawingml/2006/main';C='http://schemas.openxmlformats.org/drawingml/2006/chart';P='http://schemas.openxmlformats.org/presentationml/2006/main';S='http://schemas.openxmlformats.org/spreadsheetml/2006/main';X='http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing'
def rel(kind,target):return f'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="{R}/{kind}" Target="{target}"/></Relationships>'
def pack(name,d):
 d['[Content_Types].xml']='<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="xml" ContentType="application/xml"/><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/></Types>'
 with ZipFile(out/name,'x',ZIP_DEFLATED) as z:
  for k,v in sorted(d.items()):
   i=ZipInfo(k,(2020,1,1,0,0,0));i.compress_type=ZIP_DEFLATED;z.writestr(i,v)
for kind in ['bar','line','pie']:
 ser=''
 for j,values in enumerate([[2,4,3]] if kind=='pie' else [[2,4,3],[1,3,5]]):
  pts=lambda vs:''.join(f'<c:pt idx="{i}"><c:v>{v}</c:v></c:pt>' for i,v in enumerate(vs))
  ser+=f'<c:ser><c:idx val="{j}"/><c:order val="{j}"/><c:tx><c:v>Series {j+1}</c:v></c:tx><c:cat><c:strLit><c:ptCount val="3"/>{pts(["A","B","C"])}</c:strLit></c:cat><c:val><c:numLit><c:formatCode>General</c:formatCode><c:ptCount val="3"/>{pts(values)}</c:numLit></c:val></c:ser>'
 extra='<c:barDir val="col"/><c:grouping val="clustered"/>' if kind=='bar' else '<c:grouping val="standard"/>' if kind=='line' else '<c:varyColors val="1"/>'
 chart=f'<c:chartSpace xmlns:c="{C}" xmlns:a="{A}"><c:chart><c:autoTitleDeleted val="1"/><c:plotArea><c:{kind}Chart>{extra}{ser}</c:{kind}Chart></c:plotArea><c:legend><c:legendPos val="r"/></c:legend></c:chart></c:chartSpace>'
 def frame(p):return f'<{p}:graphicFrame><{p}:nvGraphicFramePr><{p}:cNvPr id="2" name="Synthetic"/><{p}:cNvGraphicFramePr/></{p}:nvGraphicFramePr><{p}:xfrm><a:off x="457200" y="457200"/><a:ext cx="5486400" cy="3657600"/></{p}:xfrm><a:graphic><a:graphicData uri="{C}"><c:chart xmlns:c="{C}" r:id="rId1"/></a:graphicData></a:graphic></{p}:graphicFrame>'
 pack(kind+'.pptx',{'_rels/.rels':rel('officeDocument','ppt/presentation.xml'),'ppt/presentation.xml':f'<p:presentation xmlns:p="{P}" xmlns:r="{R}"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst><p:sldSz cx="6400800" cy="4572000"/></p:presentation>','ppt/_rels/presentation.xml.rels':rel('slide','slides/slide1.xml'),'ppt/slides/slide1.xml':f'<p:sld xmlns:p="{P}" xmlns:a="{A}" xmlns:r="{R}"><p:cSld><p:spTree>{frame("p")}</p:spTree></p:cSld></p:sld>','ppt/slides/_rels/slide1.xml.rels':rel('chart','../charts/chart1.xml'),'ppt/charts/chart1.xml':chart})
 pack(kind+'.xlsx',{'_rels/.rels':rel('officeDocument','xl/workbook.xml'),'xl/workbook.xml':f'<workbook xmlns="{S}" xmlns:r="{R}"><sheets><sheet name="Chart" sheetId="1" r:id="rId1"/></sheets></workbook>','xl/_rels/workbook.xml.rels':rel('worksheet','worksheets/sheet1.xml'),'xl/worksheets/sheet1.xml':f'<worksheet xmlns="{S}" xmlns:r="{R}"><sheetData/><drawing r:id="rId1"/></worksheet>','xl/worksheets/_rels/sheet1.xml.rels':rel('drawing','../drawings/drawing1.xml'),'xl/drawings/drawing1.xml':f'<xdr:wsDr xmlns:xdr="{X}" xmlns:a="{A}" xmlns:r="{R}"><xdr:absoluteAnchor><xdr:pos x="457200" y="457200"/><xdr:ext cx="5486400" cy="3657600"/>{frame("xdr")}<xdr:clientData/></xdr:absoluteAnchor></xdr:wsDr>','xl/drawings/_rels/drawing1.xml.rels':rel('chart','../charts/chart1.xml'),'xl/charts/chart1.xml':chart})
(out/'sha256.json').write_text(json.dumps({p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir()},indent=2))
