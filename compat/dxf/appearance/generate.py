from pathlib import Path
import json,hashlib,sys
p=Path(sys.argv[1]).resolve();p.mkdir(parents=True,exist_ok=True)
def tags(a):return ''.join(f'{k}\n{v}\n' for k,v in a)
def doc(ent,style=None,header=[]):
 s=tags([(0,'SECTION'),(2,'HEADER')]+header+[(0,'ENDSEC')])
 if style is not None:s+=tags([(0,'SECTION'),(2,'TABLES'),(0,'TABLE'),(2,'STYLE'),(70,1),(0,'STYLE'),(2,'AUDIT'),(70,0),(40,style[0]),(41,style[1]),(50,0),(71,style[2]),(3,style[3]),(4,''),(0,'ENDTAB'),(0,'ENDSEC')])
 return (s+tags([(0,'SECTION'),(2,'ENTITIES')]+ent+[(0,'ENDSEC'),(0,'EOF')])).encode()
def text(extra=[],style=None,baseheight=5):
 return doc([(0,'TEXT'),(8,'0'),(10,20),(20,30),(40,baseheight),(1,'AB日本'),*extra],style)
cases={'default':text(),'unknown-style':text([(7,'Missing')]),'style-family':text([(7,'AUDIT')],(0,1,0,'Arial.ttf')),'style-height':text([(7,'AUDIT')],(8,1,0,'Arial.ttf'),0),'height-override':text([(7,'AUDIT')],(8,1,0,'Arial.ttf'),4),'style-width':text([(7,'AUDIT')],(0,1.5,0,'Arial.ttf')),'entity-width':text([(41,1.5)]),'rotation':text([(50,30)]),'mirror-x':text([(71,2)]),'mirror-y':text([(71,4)])}
for h in [1,2,3,4,5]:cases['halign-'+str(h)]=text([(72,h),(11,80),(21,70)])
for v in [1,2,3]:cases['valign-'+str(v)]=text([(73,v),(11,80),(21,70)])
for color in [0,1,7,8,9,10,11,42,100,249,250,255]:cases['aci-'+str(color)]=doc([(0,'LINE'),(8,'0'),(62,color),(10,10),(20,20),(11,30),(21,40)])
for mode in [0,1,2,3,4,32,33,34,64,96]:
 cases['point-'+str(mode)]=doc([(0,'POINT'),(8,'0'),(10,10),(20,20)],header=[(9,'$PDMODE'),(70,mode),(9,'$PDSIZE'),(40,2)])
for size in [0,-5,5]:cases['point-size-'+str(size).replace('-','neg')]=doc([(0,'POINT'),(8,'0'),(10,10),(20,20)],header=[(9,'$PDMODE'),(70,34),(9,'$PDSIZE'),(40,size)])
for font in ["Customi.ttf","Custombd.ttf","Ariali.ttf","Arialbd.ttf"]:
 cases[font[:-4]]=cases["style-family"].replace(b"Arial.ttf",font.encode())
inputs=[]
for n,b in cases.items():
 f=p/(n+'.dxf');f.write_bytes(b);inputs.append([n,str(f)])
(p/'inputs.json').write_text(json.dumps(inputs));(p/'manifest.json').write_text(json.dumps({n:hashlib.sha256(b).hexdigest() for n,b in cases.items()},indent=2)+'\n');print(len(cases))
