#!/usr/bin/env python3
"""Generate original minimal DXF examples; no external sample content."""
from pathlib import Path
root = Path(__file__).parent

def doc(entity, header=''):
    return '0\nSECTION\n2\nHEADER\n'+header+'0\nENDSEC\n0\nSECTION\n2\nENTITIES\n'+entity+'0\nENDSEC\n0\nEOF\n'
text='0\nTEXT\n8\n0\n10\n10\n20\n20\n40\n5\n1\n日本語テスト\n'
for name,encoding,header,newline in [
    ('text-cp932-lf','cp932','','\n'),
    ('text-cp932-crlf','cp932','','\r\n'),
    ('text-utf8-lf','utf8','','\n'),
    ('text-explicit-cp932','cp932','9\n$DWGCODEPAGE\n3\nANSI_932\n','\n'),
]:
    (root/(name+'.dxf')).write_bytes(doc(text,header).replace('\n',newline).encode(encoding))
(root/'text-unicode-escape.dxf').write_text(doc(text.replace('日本語テスト',r'\U+65E5\U+672C\U+8A9E')),encoding='ascii')
poly='0\nPOLYLINE\n66\n1\n70\n64\n71\n4\n72\n1\n'
for x,y in [(10,10),(30,10),(30,30),(10,30)]:
    poly+='0\nVERTEX\n70\n192\n10\n'+str(x)+'\n20\n'+str(y)+'\n30\n0\n'
poly+='0\nVERTEX\n70\n128\n10\n0\n20\n0\n30\n0\n71\n1\n72\n2\n73\n3\n74\n4\n0\nSEQEND\n'
(root/'polyface-square.dxf').write_text(doc(poly),encoding='ascii')
(root/'point.dxf').write_text(doc('0\nPOINT\n10\n10\n20\n20\n'),encoding='ascii')
