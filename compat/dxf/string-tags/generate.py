#!/usr/bin/env python3
"""Original synthetic DXF tag cases; no third-party document content."""
from pathlib import Path
import json, hashlib, sys
p = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("_scratch/dxf-string-probe/inputs")
p.mkdir(parents=True, exist_ok=True)
cases=[('space-lf','  日本語  ','utf8','\n',''),('space-crlf','  日本語  ','utf8','\r\n',''),('tab-crlf','\t日本語\t','utf8','\r\n',''),('cp932-space','  日本語テスト  ','cp932','\r\n','ANSI_932'),('mixed',r'A\U+65E5B日本\U+8A9EZ','utf8','\n',''),('lower-prefix',r'\u+65E5','ascii','\n',''),('lower-hex',r'\U+65e5','ascii','\n',''),('bad-hex',r'x\U+65G5y','ascii','\n',''),('short',r'x\U+65E','ascii','\n',''),('extra-digit',r'\U+65E50','ascii','\n',''),('pair',r'\U+D840\U+DC00','ascii','\n',''),('isolated-high',r'x\U+D840y','ascii','\n',''),('isolated-low',r'x\U+DC00y','ascii','\n',''),('nonbmp','A𠀀B','utf8','\n',''),('double-slash',r'\\U+65E5','ascii','\n',''),('unknown',r'A\X+1234B','ascii','\n',''),('nul',r'A\U+0000B','ascii','\n',''),('escape-space',r'A\U+0020B','ascii','\n',''),('escape-cr',r'A\U+000DB','ascii','\n',''),('interior-cr','A\rB','ascii','\n','')]
out=[]
for name,text,enc,nl,cp in cases:
 header='9\n$DWGCODEPAGE\n3\n'+cp+'\n' if cp else ''
 s='0\nSECTION\n2\nHEADER\n'+header+'0\nENDSEC\n0\nSECTION\n2\nENTITIES\n0\nTEXT\n8\n0\n10\n10\n20\n20\n40\n5\n1\n'+text+'\n0\nENDSEC\n0\nEOF\n';b=s.replace('\n',nl).encode(enc);f=p/(name+'.dxf');f.write_bytes(b);out.append([name,str(f)])
(p/'inputs.json').write_text(json.dumps(out));(p/'manifest.json').write_text(json.dumps({n:hashlib.sha256(Path(f).read_bytes()).hexdigest() for n,f in out},indent=2)+'\n');print(len(out))
