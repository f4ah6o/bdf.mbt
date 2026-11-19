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
plot_options = {
 "bar": ("bar", '<c:barDir val="col"/><c:grouping val="clustered"/>', [[2,4,3],[1,3,5]]),
 "line": ("line", '<c:grouping val="standard"/>', [[2,4,3],[1,3,5]]),
 "pie": ("pie", '<c:varyColors val="1"/>', [[2,4,3]]),
 "area": ("area", "", [[2,None,-3],[1,3,5]]),
 "area3d-stacked": ("area3D", '<c:grouping val="stacked"/>', [[2,4,None],[1,None,5]]),
 "area-percent": ("area", '<c:grouping val="percentStacked"/>', [[2,4,None],[1,-3,5]]),
 "doughnut": ("doughnut", '<c:dLbls><c:showCatName val="1"/><c:showPercent val="1"/></c:dLbls><c:firstSliceAng val="35"/><c:holeSize val="65"/>', [[2,4,3]]),
}
def points(values):
 return ''.join(f'<c:pt idx="{i}"><c:v>{value}</c:v></c:pt>'
                for i,value in enumerate(values) if value is not None)

aliases = {
 "bar3d": ("bar3D", "bar"),
 "line3d": ("line3D", "line"),
 "stock": ("stock", "line"),
 "pie3d": ("pie3D", "pie"),
 "ofpie": ("ofPie", "pie"),
}
scatter_axes = (
 '<c:valAx><c:axPos val="b"/><c:majorGridlines/><c:scaling>'
 '<c:orientation val="maxMin"/></c:scaling></c:valAx>'
 '<c:valAx><c:axPos val="l"/><c:majorGridlines/></c:valAx>'
)
unsupported_plots = ''.join(
 f'<c:{name}Chart/>' for name in ['radar', 'radar', 'bubble', 'surface', 'surface3D']
)

def series_start(index):
 return (f'<c:ser><c:idx val="{index}"/><c:order val="{index}"/>'
         f'<c:tx><c:v>Series {index+1}</c:v></c:tx>')

def literal(tag, cache, values):
 number_format = '<c:formatCode>General</c:formatCode>' if cache == 'numLit' else ''
 return (f'<c:{tag}><c:{cache}>{number_format}<c:ptCount val="{len(values)}"/>'
         f'{points(values)}</c:{cache}></c:{tag}>')

def category_plot(fixture):
 kind, template = aliases.get(fixture, (None, fixture))
 default_kind, extra, series = plot_options[template]
 kind = kind or default_kind
 parts = [f'<c:{kind}Chart>{extra}']
 for index, values in enumerate(series):
  parts.append(series_start(index))
  if template == "area" and index == 0:
   parts.append('<c:spPr><a:solidFill><a:srgbClr val="4472C4"/></a:solidFill>'
                '<a:ln w="25400"><a:solidFill><a:srgbClr val="223344"/></a:solidFill></a:ln></c:spPr>')
  parts.extend([literal('cat', 'strLit', ['A', 'B', 'C']),
                literal('val', 'numLit', values), '</c:ser>'])
 parts.append(f'</c:{kind}Chart>')
 return ''.join(parts)

def scatter_plot(fixture):
 if fixture == 'scatter-formula':
  values = ('<c:xVal><c:numRef><c:f>Chart!$A$1:$A$3</c:f></c:numRef></c:xVal>'
            '<c:yVal><c:numRef><c:f>Chart!$B$1:$B$3</c:f></c:numRef></c:yVal>')
  parts = [series_start(0) + values + '</c:ser>']
 elif fixture == 'scatter-text':
  parts = [series_start(0) + literal('xVal', 'strLit', ['West', 'North', 'East']) +
           literal('yVal', 'numLit', [2, None, 4]) + '</c:ser>']
 else:
  parts = [
   series_start(index) + literal('xVal','numLit',x) +
   literal('yVal','numLit',y) + '</c:ser>'
   for index,(x,y) in enumerate([([0,None,5],[2,4,3]), ([1,4,6],[1,None,5])])
  ]
 style = 'marker' if fixture == 'scatter-text' else 'lineMarker'
 return f'<c:scatterChart><c:scatterStyle val="{style}"/>' + ''.join(parts) + '</c:scatterChart>'

rotated_titles = {
 "title-rotate-clockwise": (300000, '<a:p><a:r><a:t>Revenue</a:t></a:r></a:p>'),
 "title-rotate-han": (-300000, '<a:p><a:r><a:t>売</a:t></a:r><a:r><a:rPr sz="1400" b="0"/><a:t>上</a:t></a:r></a:p>'),
 "title-rotate-quarter": (5400000, '<a:p><a:r><a:t>Revenue</a:t></a:r></a:p>'),
}
title_cases = {
 "title-han-wrapped": (
  '<a:p><a:r><a:t>' + '四半期売上（国内分）、' * 8 + '</a:t></a:r></a:p>'
 ),
 "title-han-runs": (
  '<a:p><a:r><a:t>四半期</a:t></a:r>'
  '<a:r><a:rPr sz="1600" b="0"><a:solidFill><a:srgbClr val="226644"/></a:solidFill>'
  '</a:rPr><a:t>売上速報</a:t></a:r></a:p>'
 ),
 "title-han-mixed": (
  '<a:p><a:r><a:t>FY 2026 年度売上、地域別集計　国内部門</a:t></a:r>'
  '<a:br/><a:r><a:t>東部、西部実績</a:t></a:r></a:p>'
 ),
 "title-insets": (
  '<a:p><a:pPr algn="l"/><a:r><a:rPr spc="125" b="false"><a:latin typeface="Calibri"/>'
  '</a:rPr><a:t>North-west revenue</a:t></a:r></a:p>'
 ),
 "title-wrapped": '<a:p><a:r><a:t>' + ' '.join(['Units per category and quarter'] * 8) + '</a:t></a:r></a:p>',
 "title-runs": (
  '<a:p><a:r><a:t>Quarterly </a:t></a:r>'
  '<a:r><a:rPr sz="1600" b="0" i="1"><a:solidFill><a:srgbClr val="226644"/></a:solidFill>'
  '</a:rPr><a:t>revenue</a:t></a:r><a:r><a:t> by region</a:t></a:r></a:p>'
 ),
 "title-paragraphs": (
  '<a:p><a:r><a:t>Revenue</a:t></a:r><a:br/><a:r><a:t>Fiscal year</a:t></a:r></a:p>'
  '<a:p><a:pPr algn="r"><a:defRPr sz="900"/></a:pPr><a:r><a:t>North region</a:t></a:r></a:p>'
 ),
}
def chart_title(fixture):
 if fixture in rotated_titles:
  angle, title = rotated_titles[fixture]
  return f'<c:title><c:tx><c:rich><a:bodyPr rot="{angle}"/>{title}</c:rich></c:tx></c:title>'
 if fixture not in title_cases:
  return '<c:autoTitleDeleted val="1"/>'
 body = '<a:bodyPr lIns="127000" tIns="25400" rIns="63500" bIns="38100" wrap="none"/>' if fixture == 'title-insets' else '<a:bodyPr/>'
 return '<c:title><c:tx><c:rich>' + body + title_cases[fixture] + '</c:rich></c:tx></c:title>'

def axis_with_title(kind, position, text):
 return (f'<c:{kind}Ax><c:axPos val="{position}"/><c:title><c:tx><c:rich><a:bodyPr/>'
         f'<a:p><a:r><a:t>{text}</a:t></a:r></a:p></c:rich></c:tx></c:title></c:{kind}Ax>')

def pie_with_leader_flag(enabled):
 labels = ('<c:dLbls><c:showCatName val="1"/><c:showPercent val="1"/>'
           f'<c:showLeaderLines val="{enabled}"/></c:dLbls>')
 return category_plot('pie').replace('<c:varyColors val="1"/>', '<c:varyColors val="1"/>' + labels)

gradient_angles = {
 "bar-gradient-90": 5400000,
 "bar-gradient-180": 10800000,
 "bar-gradient-270": 16200000,
 "bar-gradient-315": 18900000,
}
radial_paths = {
 "bar-radial-circle": '<a:path path="circle"/>',
 "bar-radial-rect": '<a:path path="rect"><a:fillToRect l="12.5%" t="35000" r="7500" b="15%"/></a:path>',
 "bar-radial-shape": '<a:path path="shape"><a:fillToRect r="30%" b="55%"/></a:path>',
}
def gradient_paint(geometry, stops, attrs='', tail=''):
 colors = ''.join(f'<a:gs pos="{pos}"><a:srgbClr val="{rgb}"/></a:gs>' for pos, rgb in stops)
 return f'<a:gradFill{attrs}><a:gsLst>{colors}</a:gsLst>{geometry}{tail}</a:gradFill>'

def gradient_bar(point_override=False, angle=0, radial=''):
 def linear(angle, scaled, stops):
  return gradient_paint(f'<a:lin ang="{angle}" scaled="{scaled}"/>', stops)
 colors = [(0, 'FF0000'), (100000, '0000FF')]
 base = linear(angle, 1, colors)
 if radial == 'bar-radial-circle':
  base = gradient_paint(radial_paths[radial], colors, ' rotWithShape="1"', '<a:tileRect/>')
 elif radial == 'bar-radial-rect':
  base = gradient_paint(radial_paths[radial], colors)
 paint = f'<c:spPr>{base}</c:spPr>'
 if point_override:
  stops = [('0%', '123456'), ('35%', '008800'), ('100%', 'FFFF00')]
  point = (gradient_paint(radial_paths[radial], stops) if radial == 'bar-radial-shape'
           else linear(2700000, 0, stops))
  paint += f'<c:dPt><c:idx val="0"/><c:spPr>{point}</c:spPr></c:dPt>'
  paint += '<c:dPt><c:idx val="1"/><c:spPr><a:solidFill><a:srgbClr val="112233"/></a:solidFill></c:spPr></c:dPt>'
  paint += '<c:dPt><c:idx val="2"/><c:spPr><a:noFill/></c:spPr></c:dPt>'
 series = category_plot('bar').replace(series_start(0), series_start(0) + paint, 1)
 return series.replace('<c:barDir val="col"/>', '<c:barDir val="bar"/>') if point_override else series

gradient_stop_cases = {
 'bar-gradient-system-explicit': (
  '<a:gs pos="0"><a:sysClr val="window" lastClr="1020A0"><a:alpha val="50%"/></a:sysClr></a:gs>'
  '<a:gs pos="100%"><a:sysClr val="windowText" lastClr="e05020"/></a:gs>',
  '<a:lin ang="5400000" scaled="true"/>',
 ),
 'bar-gradient-system-default': (
  '<a:gs pos="0"><a:sysClr val="menu"/></a:gs>'
  '<a:gs pos="100000"><a:sysClr val="windowText"><a:alpha val="75000"/></a:sysClr></a:gs>',
  '<a:path path="circle"/>',
 ),
 'bar-gradient-linear-rgb': (
  '<a:gs pos="0"><a:scrgbClr r="0" g="313" b="0.314%"/></a:gs>'
  '<a:gs pos="50%"><a:scrgbClr r="18%" g="50000" b="75%"><a:alpha val="25%"/></a:scrgbClr></a:gs>'
  '<a:gs pos="100%"><a:scrgbClr r="100000" g="0" b="100%"/></a:gs>',
  '<a:path path="rect"/>',
 ),
 'bar-gradient-stop-order': (
  '<a:gs pos="100000"><a:srgbClr val="FF0000"/></a:gs>'
  '<a:gs pos="20%"><a:srgbClr val="00CC44"/></a:gs>'
  '<a:gs pos="0"><a:srgbClr val="0033FF"/></a:gs>',
  '<a:lin ang="5400000" scaled="1"/>',
 ),
 'bar-gradient-hard-edge': (
  '<a:gs pos="100%"><a:srgbClr val="FFFF00"><a:alpha val="0"/></a:srgbClr></a:gs>'
  '<a:gs pos="50%"><a:srgbClr val="FF0000"><a:alpha val="25%"/></a:srgbClr></a:gs>'
  '<a:gs pos="0"><a:srgbClr val="000000"/></a:gs>'
  '<a:gs pos="50000"><a:srgbClr val="0000FF"><a:alpha val="75000"/></a:srgbClr></a:gs>',
  '<a:path path="circle"/>',
 ),
 'bar-gradient-single-stop': (
  '<a:gs pos="30%"><a:srgbClr val="2277FF"><a:alpha val="50%"/></a:srgbClr></a:gs>',
  '<a:path path="rect"/>',
 ),
}

linear_gradient_metadata = {
 'bar-gradient-office-metadata': (
  ' rotWithShape="0"', '<a:lin ang="5400000" scaled="true"/>', '<a:tileRect/>',
 ),
 'bar-gradient-default-angle': ('', '<a:lin/>', ''),
 'bar-gradient-default-geometry': (' rotWithShape="true"', '', '<a:tileRect/>'),
}

def bar_with_gradient_metadata(fixture):
 attrs, geometry, tail = linear_gradient_metadata[fixture]
 fill = gradient_paint(geometry, [(0, 'FF0000'), (100000, '0000FF')], attrs, tail)
 style = f'<c:spPr>{fill}</c:spPr>'
 return category_plot('bar').replace(series_start(0), series_start(0) + style, 1)

def bar_with_gradient_stops(fixture):
 stops, geometry = gradient_stop_cases[fixture]
 style = f'<c:spPr><a:gradFill><a:gsLst>{stops}</a:gsLst>{geometry}</a:gradFill></c:spPr>'
 return category_plot('bar').replace(series_start(0), series_start(0) + style, 1)

def plot_area(fixture):
 if fixture in linear_gradient_metadata:
  return bar_with_gradient_metadata(fixture)
 if fixture in gradient_stop_cases:
  return bar_with_gradient_stops(fixture)
 if fixture in radial_paths:
  return gradient_bar(point_override=fixture == 'bar-radial-shape', radial=fixture)
 if fixture == 'title-rotate-quarter':
  layout = ('<c:layout><c:manualLayout><c:x val="0.08"/><c:y val="0.2"/>'
            '<c:w val="0.48"/><c:h val="0.65"/></c:manualLayout></c:layout>')
  return layout + category_plot('bar')
 if fixture in rotated_titles:
  return category_plot('bar')
 if fixture in gradient_angles:
  return gradient_bar(angle=gradient_angles[fixture])
 if fixture in ['bar-gradient', 'bar-gradient-override']:
  return gradient_bar(fixture == 'bar-gradient-override')
 if fixture == 'axis-title':
  return category_plot('bar') + axis_with_title('cat', 'b', 'Fiscal period') + axis_with_title('val', 'l', 'Volume sold')
 if fixture == 'leader-on' or fixture == 'leader-off':
  return pie_with_leader_flag('1' if fixture == 'leader-on' else '0')
 if fixture in title_cases:
  return category_plot('bar')
 if fixture == 'area-doughnut':
  return category_plot('area') + category_plot('doughnut')
 if fixture == 'unsupported':
  return unsupported_plots
 if fixture == 'mixed-unsupported':
  return unsupported_plots + category_plot('bar')
 if fixture == 'bar-line':
  return category_plot('bar') + category_plot('line')
 if fixture == 'scatter-area':
  return scatter_plot('scatter-numeric') + category_plot('area') + scatter_axes
 if fixture.startswith('scatter-'):
  return scatter_plot(fixture) + scatter_axes
 return category_plot(fixture)

cases = json.loads(Path(__file__).with_name('cases.json').read_text())
for case in cases:
 name = case['name']
 stem, ext = name.rsplit('.', 1)
 sheet = stem.endswith('-sheet')
 fixture = stem.removesuffix('-sheet')
 legend = '' if fixture == 'title-rotate-quarter' else '<c:legend><c:legendPos val="r"/></c:legend>'
 chart=(f'<c:chartSpace xmlns:c="{C}" xmlns:a="{A}"><c:chart>{chart_title(fixture)}'
        f'<c:plotArea>{plot_area(fixture)}</c:plotArea>{legend}</c:chart></c:chartSpace>')
 def frame(p):return f'<{p}:graphicFrame><{p}:nvGraphicFramePr><{p}:cNvPr id="2" name="Synthetic"/><{p}:cNvGraphicFramePr/></{p}:nvGraphicFramePr><{p}:xfrm><a:off x="457200" y="457200"/><a:ext cx="5486400" cy="3657600"/></{p}:xfrm><a:graphic><a:graphicData uri="{C}"><c:chart xmlns:c="{C}" r:id="rId1"/></a:graphicData></a:graphic></{p}:graphicFrame>'
 if ext == 'pptx':
  pack(name,{'_rels/.rels':rel('officeDocument','ppt/presentation.xml'),'ppt/presentation.xml':f'<p:presentation xmlns:p="{P}" xmlns:r="{R}"><p:sldIdLst><p:sldId id="256" r:id="rId1"/></p:sldIdLst><p:sldSz cx="6400800" cy="4572000"/></p:presentation>','ppt/_rels/presentation.xml.rels':rel('slide','slides/slide1.xml'),'ppt/slides/slide1.xml':f'<p:sld xmlns:p="{P}" xmlns:a="{A}" xmlns:r="{R}"><p:cSld><p:spTree>{frame("p")}</p:spTree></p:cSld></p:sld>','ppt/slides/_rels/slide1.xml.rels':rel('chart','../charts/chart1.xml'),'ppt/charts/chart1.xml':chart})
  continue
 sheet_dir, sheet_tag = ("chartsheets", "chartsheet") if sheet else ("worksheets", "worksheet")
 offset = 0 if sheet else 457200
 content = "" if sheet else "<sheetData/>"
 if fixture == 'scatter-formula':
  rows = ['<row r="1"><c r="A1"><v>1</v></c><c r="B1"><v>3</v></c></row>',
          '<row r="2"><c r="B2"><v>4</v></c></row>',
          '<row r="3"><c r="A3"><v>8</v></c><c r="B3"><v>6</v></c></row>']
  content = "<sheetData>" + ''.join(rows) + "</sheetData>"
 pack(name,{
  '_rels/.rels':rel('officeDocument','xl/workbook.xml'),
  'xl/workbook.xml':f'<workbook xmlns="{S}" xmlns:r="{R}"><sheets><sheet name="Chart" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':rel(sheet_tag,f'{sheet_dir}/sheet1.xml'),
  f'xl/{sheet_dir}/sheet1.xml':f'<{sheet_tag} xmlns="{S}" xmlns:r="{R}">{content}<drawing r:id="rId1"/></{sheet_tag}>',
  f'xl/{sheet_dir}/_rels/sheet1.xml.rels':rel('drawing','../drawings/drawing1.xml'),
  'xl/drawings/drawing1.xml':f'<xdr:wsDr xmlns:xdr="{X}" xmlns:a="{A}" xmlns:r="{R}"><xdr:absoluteAnchor><xdr:pos x="{offset}" y="{offset}"/><xdr:ext cx="5486400" cy="3657600"/>{frame("xdr")}<xdr:clientData/></xdr:absoluteAnchor></xdr:wsDr>',
  'xl/drawings/_rels/drawing1.xml.rels':rel('chart','../charts/chart1.xml'),
  'xl/charts/chart1.xml':chart,
 })
(out/'sha256.json').write_text(json.dumps({p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in out.iterdir()},indent=2))
