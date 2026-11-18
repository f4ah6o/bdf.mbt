#!/usr/bin/env python3
"""Original synthetic polyface/control fixtures; no external sample coordinates."""
from pathlib import Path
import json, hashlib, sys
p = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("_scratch/dxf-polyface-probe/inputs")
p.mkdir(parents=True, exist_ok=True)
vertices=[(100,200),(140,200),(140,230),(100,230)]
def pair(k,v):return f'{k}\n{v}\n'
def make(faces, points=vertices, flags=64,bulge=False):
 s='0\nSECTION\n2\nENTITIES\n0\nPOLYLINE\n66\n1\n'+pair(70,flags)+pair(8,'AUDIT')+pair(62,1)
 for i,(x,y) in enumerate(points):
  s+='0\nVERTEX\n'+pair(70,192 if flags&64 else 0)+pair(10,x)+pair(20,y)+pair(30,0)
  if bulge and i==0:s+=pair(42,0.5)
 for face in faces:
  s+='0\nVERTEX\n70\n128\n10\n0\n20\n0\n30\n0\n'
  s+=''.join(pair(71+i,v) for i,v in enumerate(face))
 return (s+'0\nSEQEND\n0\nENDSEC\n0\nEOF\n').encode()
cases={'quad':make([[1,2,3,4]]),'triangle':make([[1,2,3,0]]),'multi':make([[1,2,3,0],[1,3,4,0]]),'hidden-first':make([[-1,2,3,4]]),'hidden-last':make([[1,2,3,-4]]),'hidden-all':make([[-1,-2,-3,-4]]),'zero-first':make([[0,2,3,4]]),'zero-middle':make([[1,0,3,4]]),'outofrange':make([[1,2,99,4]]),'negative-outofrange':make([[1,2,-99,4]]),'signed-min':make([[-2147483648,2,3,4]]),'duplicate':make([[1,2,2,4]]),'ordinary-open':make([],flags=0),'ordinary-closed':make([],flags=1),'ordinary-bulge':make([],flags=1,bulge=True),'negative-bounds':make([[1,2,3,4]],points=[(-140,-230),(-100,-230),(-100,-200),(-140,-200)])}
inputs=[]
for n,b in cases.items():
 f=p/(n+'.dxf');f.write_bytes(b);inputs.append([n,str(f)])
(p/'inputs.json').write_text(json.dumps(inputs));(p/'manifest.json').write_text(json.dumps({n:hashlib.sha256(b).hexdigest() for n,b in cases.items()},indent=2)+'\n');print(len(cases))
