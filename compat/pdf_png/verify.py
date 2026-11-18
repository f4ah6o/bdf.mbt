"""Independent Go plane structure and Poppler whole-page comparison."""
import json,re,subprocess,sys,zlib
from pathlib import Path
from PIL import Image,ImageChops
H=Path(__file__).resolve().parent;O=Path(sys.argv[1]);OR=json.loads((H/'oracle.json').read_text())
def make_pdf(oracle,kind):
 matrix=[40,0,0,-40,20,60];clip='';prefix=''
 if kind==1:matrix=[80,0,0,-80,-20,100];clip='20 20 40 40 re W n '
 if kind==2:matrix=[-40,0,0,-40,60,60]
 if kind==3:matrix=[-40,0,0,-40,60,60];clip='20 20 40 40 re W n '
 if kind==4:matrix=[40,0,0,-40,40,80];clip='20 20 40 40 re W n '
 if kind==5:prefix='0 1 -1 0 80 0 cm '
 if kind==6:prefix='/A gs '
 if kind==8:matrix=[40,0,0,40,20,20]
 draw='' if kind==10 else clip+' '.join(map(str,matrix))+' cm /Im Do '
 content='q 1 0 0 -1 0 100 cm '+('1 1 0 rg 20 20 40 40 re f ' if kind==6 else '')+'q '+prefix+draw+'Q 0 1 0 rg 0 0 10 10 re f '
 if kind==7:content+='q 20 0 0 -20 70 90 cm /Im Do Q '
 content+='Q\n';image_ref=5+oracle['image_ref'];objects=[b'<< /Type /Catalog /Pages 2 0 R >>',b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',f'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Resources << /XObject << /Im {image_ref} 0 R >> /ExtGState << /A 5 0 R >> >> /Contents 4 0 R >>'.encode(),b'<< /Length '+str(len(content)).encode()+b' >>\nstream\n'+content.encode()+b'endstream',b'<< /Type /ExtGState /ca 0.5 /CA 0.5 >>']
 for entry in oracle['streams']:
  d=re.sub(r'/SMask (\d+) 0 R',lambda m:'/SMask '+str(5+int(m[1]))+' 0 R',entry['dict']);b=bytes.fromhex(entry['data']);objects.append(('<<'+d+' /Length '+str(len(b))+' >>\nstream\n').encode()+b+b'\nendstream')
 pdf=b'%PDF-1.4\n';offsets=[]
 for i,v in enumerate(objects,1):offsets.append(len(pdf));pdf+=f'{i} 0 obj\n'.encode()+v+b'\nendobj\n'
 xref=len(pdf);pdf+=f'xref\n0 {len(objects)+1}\n0000000000 65535 f \n'.encode()
 for offset in offsets:pdf+=f'{offset:010d} 00000 n \n'.encode()
 return pdf+f'trailer\n<< /Size {len(objects)+1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n'.encode()
def render(path,suffix,page=1):
 dest=path.with_suffix('.'+suffix);r=subprocess.run(['pdftoppm','-r','72','-f',str(page),'-l',str(page),'-png','-singlefile',str(path),str(dest)],capture_output=True,text=True);assert r.returncode==0,(path,r.stderr);return Image.open(str(dest)+'.png').convert('RGB')
def streams(pdf):
 out={}
 for m in re.finditer(rb'(\d+) 0 obj\s*(.*?)endobj',pdf,re.S):
  body=m[2]
  if re.search(rb'/Subtype\s*/Image\b',body):
   mark=re.search(rb'stream\r?\n',body);d=body[:mark.start()];n=int(re.search(rb'/Length\s+(\d+)',d)[1]);data=body[mark.end():mark.end()+n]
   if b'/FlateDecode' in d:data=zlib.decompress(data)
   out[int(m[1])]=(d,data)
 return out
reports=[]
for row in json.loads((O/'results.json').read_text()):
 path=O/(row['id']+'.pdf');actual_streams=streams(path.read_bytes());oracle=OR[row['name']+'.png'];kind=row['kind']
 if not row['accepted']:
  assert row['warnings'],row
  assert not actual_streams,(row['id'],'unsupported image emitted')
  im=render(path,'actual');assert im.getpixel((30,30))==(255,255,255) and im.getpixel((5,5))==(0,255,0),row
  reports.append({'id':row['id'],'omitted':True,'warning':row['warnings'],'go_error':oracle.get('error'),'go_decoded': 'streams' in oracle});continue
 assert not row['warnings'],row
 assert 'streams' in oracle,(row['id'],oracle)
 expected=oracle['straight_streams'];assert len(actual_streams)==len(expected),(row['id'],'dedup/SMask count')
 masks=[];main=[]
 for ref,(d,b) in actual_streams.items():
  if b'/SMask' in d:main.append((ref,d,b))
  if any(re.search(rb'/SMask\s+'+str(ref).encode()+rb'\s+0\s+R',v[0]) for v in actual_streams.values()):masks.append((ref,d,b))
 if len(expected)==2:
  assert len(main)==1 and len(masks)==1,(row['id'],'SMask reference')
  entries=[masks[0],main[0]]
 else:entries=[(ref,d,b) for ref,(d,b) in actual_streams.items()]
 for (_,d,b),want in zip(entries,expected):
  cs=b'/DeviceGray' if '/DeviceGray' in want['dict'] else b'/DeviceRGB'
  assert cs in d and re.search(rb'/BitsPerComponent\s+8\b',d),(row['id'],'colorspace')
  assert re.search(rb'/Width\s+8\b',d) and re.search(rb'/Height\s+8\b',d)
  assert not re.search(rb'/Interpolate\s+true',d),'first-use interpolation'
  assert b==bytes.fromhex(want['data']),(row['id'],'unpremultiplied plane differs from Go direct color oracle')
 ref=O/(row['id']+'.reference.pdf');ref.write_bytes(make_pdf({**oracle,'streams':oracle['straight_streams'],'image_ref':oracle['straight_image_ref']},kind));im=render(path,'actual');want=render(ref,'reference');assert im.size==want.size==(100,100)
 upstream_ref=O/(row['id']+'.upstream.pdf');upstream_ref.write_bytes(make_pdf(oracle,kind));upstream_image=render(upstream_ref,'upstream');upstream_delta=max(v[1] for v in ImageChops.difference(im,upstream_image).getextrema())
 maximum=max(v[1] for v in ImageChops.difference(im,want).getextrema());assert maximum<=2,(row['id'],'pixel delta',maximum)
 assert im.getpixel((5,5))==(0,255,0)
 if kind==7:
  info=subprocess.check_output(['pdfinfo',str(path)],text=True);assert re.search(r'Pages:\s+2\b',info)
  second=render(path,'page2',2);assert max(v[1] for v in ImageChops.difference(second,want).getextrema())<=2
 reports.append({'id':row['id'],'image_xobjects':len(entries),'pixel_max_error':maximum,'go_conversion_difference':oracle['straight_streams']!=oracle['streams'],'upstream_pixel_max_error':upstream_delta})
(O/'verification.json').write_text(json.dumps(reports,indent=2)+'\n');print('PASS',len(reports),'PNG PDF cases')
