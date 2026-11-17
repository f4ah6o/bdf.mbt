"""Check PDF structure and independently assemble/reference-render with Poppler."""
import json,re,subprocess,sys,hashlib
from pathlib import Path
from PIL import Image,ImageChops
here=Path(__file__).resolve().parent;out=Path(sys.argv[1]);oracle=json.loads((here/'oracle.json').read_text())
def reference(jpeg,gray,kind):
 matrix=oracle['matrices']['full'];clip='';prefix='';suffix=''
 if kind==1:matrix=oracle['matrices']['crop'];clip='20 20 40 40 re W n '
 if kind==2:matrix=[-40,0,0,-40,60,60]
 if kind==3:matrix=oracle['matrices']['negative_source'];clip='20 20 40 40 re W n '
 if kind==4:matrix=oracle['matrices']['outside_source'];clip='20 20 40 40 re W n '
 if kind==5:prefix='0 1 -1 0 80 0 cm '
 if kind==6:prefix='/A gs '
 if kind==8:matrix=[40,0,0,40,20,20]
 draw='' if kind==10 else clip+' '.join(map(str,matrix))+' cm /Im Do '
 content='q 1 0 0 -1 0 100 cm q '+prefix+draw+'Q 0 1 0 rg 0 0 10 10 re f '
 if kind==7:content+='q 20 0 0 -20 70 90 cm /Im Do Q '
 if kind in [21,22,23]:
  prefix='/A gs ' if kind in [22,23] else ''
  content='q 1 0 0 -1 0 100 cm q '+prefix+'40 0 0 -40 20 60 cm /Im Do Q q 20 0 0 -40 70 60 cm /Im2 Do Q 0 1 0 rg 0 0 10 10 re f '
 content+='Q\n'
 objects=[b'<< /Type /Catalog /Pages 2 0 R >>',b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Resources << /XObject << /Im 5 0 R >> /ExtGState << /A 6 0 R >> >> /Contents 4 0 R >>',b'<< /Length '+str(len(content)).encode()+b' >>\nstream\n'+content.encode()+b'endstream',b'<< /Type /XObject /Subtype /Image /Width 16 /Height 16 /BitsPerComponent 8 /ColorSpace '+(b'/DeviceGray' if gray else b'/DeviceRGB')+b' /Filter /DCTDecode /Length '+str(len(jpeg)).encode()+b' >>\nstream\n'+jpeg+b'\nendstream',b'<< /Type /ExtGState /ca 0.5 /CA 0.5 >>']
 if b'Adobe' in jpeg:
  objects[4]=objects[4].replace(b'/DCTDecode',b'/DCTDecode /DecodeParms << /ColorTransform 0 >>')
 if kind==20:
  objects[4]=objects[4].replace(b'/DCTDecode',b'/DCTDecode /Interpolate true')
 if kind in [21,22,23]:
  objects[2]=objects[2].replace(b'/Im 5 0 R',b'/Im 5 0 R /Im2 7 0 R')
  second=(here/'fixtures/gray.jpg').read_bytes()
  objects.append(b'<< /Type /XObject /Subtype /Image /Width 16 /Height 16 /BitsPerComponent 8 /ColorSpace /DeviceGray /Filter /DCTDecode /Interpolate true /Length '+str(len(second)).encode()+b' >>\nstream\n'+second+b'\nendstream')
 pdf=b'%PDF-1.4\n';offsets=[]
 for i,o in enumerate(objects,1):offsets.append(len(pdf));pdf+=f'{i} 0 obj\n'.encode()+o+b'\nendobj\n'
 start=len(pdf);pdf+=f'xref\n0 {len(objects)+1}\n0000000000 65535 f \n'.encode()
 for offset in offsets:pdf+=f'{offset:010d} 00000 n \n'.encode()
 return pdf+f'trailer\n<< /Size {len(objects)+1} /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n'.encode()
def render(path,suffix,page=1):
 dest=path.with_suffix('.'+suffix)
 p=subprocess.run(['pdftoppm','-r','72','-f',str(page),'-l',str(page),'-png','-singlefile',str(path),str(dest)],capture_output=True,text=True)
 assert p.returncode==0,(path,p.stderr)
 return Image.open(str(dest)+'.png').convert('RGB')
reports=[]
for row in json.loads((out/'results.json').read_text()):
 name,kind=row['name'],row['kind'];pdf=(out/(row['id']+'.pdf')).read_bytes();supported=name in ['rgb','gray','progressive','adobe-rgb','gray-adobe']
 images=[]
 for m in re.finditer(rb'\d+ 0 obj\s*(.*?)endobj',pdf,re.S):
  body=m.group(1)
  if re.search(rb'/Subtype\s*/Image\b',body):images.append(body)
 if not supported:
  assert row['warnings'],row
  assert len(row['warnings'].splitlines())==1,(row,'failed image cache must warn once')
  reason={'exif6':'EXIF','cmyk':'RGB or Gray','truncated':'EOI','not-jpeg':'JPEG','missing':'missing'}[name]
  assert reason in row['warnings'],row
  assert len(images)==0,(row['id'],len(images))
  im=render(out/(row['id']+'.pdf'),'actual');assert im.getpixel((30,30))==(255,255,255),row
  assert im.getpixel((5,5))==(0,255,0),row
  reports.append({'id':row['id'],'warnings':row['warnings'],'omitted':True});continue
 assert not row['warnings'],row
 if kind>=20:
  assert not row['warnings'],row
  assert len(images)==(1 if kind==20 else 2),(row['id'],len(images))
  expect_smooth=[True] if kind==20 else [False,True]
  for body,smooth,jname in zip(images,expect_smooth,['rgb','gray']):
   assert bool(re.search(rb'/Interpolate\s+true',body))==smooth,(row['id'],'smooth state')
   start=re.search(rb'stream\r?\n',body).end();length=int(re.search(rb'/Length\s+(\d+)',body).group(1))
   assert body[start:start+length]==(here/'fixtures'/f'{jname}.jpg').read_bytes()
  ref=out/(row['id']+'.reference.pdf');ref.write_bytes(reference((here/'fixtures/rgb.jpg').read_bytes(),False,kind))
  actual=render(out/(row['id']+'.pdf'),'actual');expected=render(ref,'reference')
  maximum=max(v[1] for v in ImageChops.difference(actual,expected).getextrema())
  assert maximum<=2,(row['id'],'pixel mismatch',maximum)
  reports.append({'id':row['id'],'pixel_max_error':maximum,'image_xobjects':len(images),'smooth_state':expect_smooth});continue
 assert len(images)==1,(row['id'],len(images))
 body=images[0];jpeg=(here/'fixtures'/f'{name}.jpg').read_bytes()
 assert not re.search(rb'/Interpolate\s+true',body),'first-use smoothing must win'
 assert b'/DCTDecode' in body and re.search(rb'/BitsPerComponent\s+8\b',body)
 assert re.search(rb'/Width\s+16\b',body) and re.search(rb'/Height\s+16\b',body)
 if name=='adobe-rgb':assert re.search(rb'/ColorTransform\s+0\b',body),(row['id'],'Adobe RGB transform')
 assert (b'/DeviceGray' if name in ['gray','gray-adobe'] else b'/DeviceRGB') in body
 start=re.search(rb'stream\r?\n',body).end();length=int(re.search(rb'/Length\s+(\d+)',body).group(1))
 assert body[start:start+length]==jpeg,(row['id'],'JPEG stream changed')
 ref=out/(row['id']+'.reference.pdf');ref.write_bytes(reference(jpeg,name in ['gray','gray-adobe'],kind))
 actual=render(out/(row['id']+'.pdf'),'actual');expected=render(ref,'reference')
 assert actual.size==(100,100) and expected.size==(100,100)
 diff=ImageChops.difference(actual,expected);maximum=max(v[1] for v in diff.getextrema())
 assert maximum<=2,(row['id'],'pixel mismatch',maximum)
 assert actual.getpixel((5,5))==(0,255,0),(row['id'],'restore sentinel')
 if kind==7:
  info=subprocess.check_output(['pdfinfo',str(out/(row['id']+'.pdf'))],text=True);assert re.search(r'Pages:\s+2\b',info)
  page2=render(out/(row['id']+'.pdf'),'page2',2)
  assert max(v[1] for v in ImageChops.difference(page2,expected).getextrema())<=2,(row['id'],'second-page resource')
 reports.append({'id':row['id'],'pixel_max_error':maximum,'image_xobjects':len(images),'jpeg_sha256':hashlib.sha256(jpeg).hexdigest()})
(out/'verification.json').write_text(json.dumps(reports,indent=2)+'\n');print('PASS',len(reports),'PDF cases')
