#!/usr/bin/env python3
"""Trusted local PS -> bounded Ghostscript PNG evidence. No printing/network."""
import sys,subprocess,resource,json,hashlib
from pathlib import Path
from PIL import Image
src=Path(sys.argv[1]).resolve();out=Path(sys.argv[2]).resolve();out.mkdir(exist_ok=False)
assert src.stat().st_size<=32*1024*1024
def limits():
 resource.setrlimit(resource.RLIMIT_AS,(2*1024**3,2*1024**3))
 resource.setrlimit(resource.RLIMIT_CPU,(30,30))
 resource.setrlimit(resource.RLIMIT_FSIZE,(64*1024**2,64*1024**2))
args=['/usr/bin/gs','-q','-dSAFER','-dBATCH','-dNOPAUSE','-sDEVICE=png16m','-r72','-dTextAlphaBits=4','-dGraphicsAlphaBits=4','-dMaxBitmap=64000000','-dLastPage=20','-sOutputFile='+str(out/'page-%03d.png'),str(src)]
r=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=40,preexec_fn=limits);(out/'gs.log').write_bytes(r.stdout)
rows=[]
for p in sorted(out.glob('page-*.png')):
 im=Image.open(p).convert('RGB');rows.append({'file':p.name,'size':im.size,'rgb_sha256':hashlib.sha256(im.tobytes()).hexdigest()})
(out/'report.json').write_text(json.dumps({'command':args,'returncode':r.returncode,'input_sha256':hashlib.sha256(src.read_bytes()).hexdigest(),'pages':rows,'page_cap':20,'truncation_not_success':True},indent=2)+'\n')
if r.returncode or not rows:raise SystemExit('render failed')
print(json.dumps({'pages':len(rows),'returncode':r.returncode}))
