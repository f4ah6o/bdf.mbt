"""Author deterministic PNG chunks/filters without a candidate encoder."""
from pathlib import Path
import struct,zlib,json,hashlib
P=Path(__file__).resolve().parent/'fixtures';P.mkdir(exist_ok=True)
SIG=b'\x89PNG\r\n\x1a\n';cases=[]
def chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
def ihdr(w=8,h=8,depth=8,color=2,interlace=0):return struct.pack('>IIBBBBB',w,h,depth,color,0,0,interlace)
def png(chunks):return SIG+b''.join(chunk(t,d) for t,d in chunks)
def emit(name,data,accepted=True,why=''):
 (P/(name+'.png')).write_bytes(data);cases.append({'name':name,'accepted':accepted,'reason':why,'sha256':hashlib.sha256(data).hexdigest()})
def paeth(a,b,c):
 p=a+b-c;v=[abs(p-a),abs(p-b),abs(p-c)];return [a,b,c][v.index(min(v))]
def filtered(rows,bpp,f):
 out=b'';prev=bytes(len(rows[0]))
 for row in rows:
  out+=bytes([f])+bytes((v-([0,row[x-bpp] if x>=bpp else 0,prev[x],((row[x-bpp] if x>=bpp else 0)+prev[x])//2,paeth(row[x-bpp] if x>=bpp else 0,prev[x],prev[x-bpp] if x>=bpp else 0)][f]))%256 for x,v in enumerate(row));prev=row
 return out
colors=[(240,20,20),(20,220,20),(20,20,240),(230,220,20)];grays=[32,96,160,224];alphas=[0,64,128,255]
def make(color,f=0,alpha_mode='mixed',trns=False):
 rows=[];bpp={0:1,2:3,3:1,4:2,6:4}[color]
 for y in range(8):
  row=[]
  for x in range(8):
   i=(y//4)*2+x//4;a=alphas[i] if alpha_mode=='mixed' else (0 if alpha_mode=='zero' else 255)
   row.extend({0:[grays[i]],2:list(colors[i]),3:[i],4:[grays[i],a],6:[*colors[i],a]}[color])
  rows.append(bytes(row))
 chunks=[(b'IHDR',ihdr(color=color))]
 if color==3:chunks.extend([(b'PLTE',bytes(v for rgb in colors for v in rgb)),(b'tRNS',bytes(alphas if alpha_mode=='mixed' else [0 if alpha_mode=='zero' else 255]*4))])
 if trns:chunks.append((b'tRNS',struct.pack('>H',grays[0]) if color==0 else struct.pack('>HHH',*colors[0])))
 chunks.extend([(b'IDAT',zlib.compress(filtered(rows,bpp,f))),(b'IEND',b'')]);return chunks
for color,label in [(0,'gray'),(2,'rgb'),(3,'indexed'),(4,'grayalpha'),(6,'rgba')]:
 for f in range(5):emit(f'{label}-filter{f}',png(make(color,f)))
 for mode in (['zero','opaque'] if color in [3,4,6] else []):emit(f'{label}-{mode}',png(make(color,alpha_mode=mode)))
for color,label in [(0,'gray'),(2,'rgb')]:emit(label+'-trns',png(make(color,trns=True)))
base=make(2);raw=png(base)
# Valid optional metadata and multiple adjacent IDAT chunks.
for typ,data in [(b'sRGB',b'\x00'),(b'gAMA',struct.pack('>I',45455)),(b'tEXt',b'Note\0synthetic')]:emit(typ.decode()+'-allowed',png([base[0],(typ,data),*base[1:]]))
z=base[1][1];emit('split-idat',png([base[0],(b'IDAT',z[:len(z)//2]),(b'IDAT',z[len(z)//2:]),base[2]]))
emit('crc',raw[:-1]+bytes([raw[-1]^1]),False,'CRC mismatch')
emit('truncated',raw[:-8],False,'missing IEND')
emit('duplicate-ihdr',png([base[0],*base]),False,'duplicate IHDR')
emit('unknown-critical',png([base[0],(b'ABCD',b'x'),*base[1:]]),False,'unknown critical chunk')
emit('apng',png([base[0],(b'acTL',struct.pack('>II',1,0)),*base[1:]]),False,'APNG unsupported')
emit('nonstandard-gamma',png([base[0],(b'gAMA',struct.pack('>I',100000)),*base[1:]]),False,'nonstandard gamma unsupported')
emit('chromaticity',png([base[0],(b'cHRM',bytes(32)),*base[1:]]),False,'chromaticity unsupported')
emit('icc-profile',png([base[0],(b'iCCP',b'profile\0\0'+zlib.compress(b'synthetic')),*base[1:]]),False,'ICC unsupported')
adam=b''
for x0,y0,dx,dy in [(0,0,8,8),(4,0,8,8),(0,4,4,8),(2,0,4,4),(0,2,2,4),(1,0,2,2),(0,1,1,2)]:
 for y in range(y0,8,dy):adam+=b'\0'+bytes(v for x in range(x0,8,dx) for v in colors[(y//4)*2+x//4])
emit('interlace',png([(b'IHDR',ihdr(interlace=1)),(b'IDAT',zlib.compress(adam)),base[2]]),False,'Adam7 unsupported')
emit('depth16',png([(b'IHDR',ihdr(depth=16)),(b'IDAT',zlib.compress(b''.join(b'\0'+b''.join(struct.pack('>H',v*257) for x in range(8) for v in colors[(y//4)*2+x//4]) for y in range(8)))),base[2]]),False,'16-bit unsupported')
emit('depth1',png([(b'IHDR',ihdr(depth=1,color=0)),(b'IDAT',zlib.compress(b'\0\xaa'*8)),base[2]]),False,'sub-byte unsupported')
emit('oversize',png([(b'IHDR',ihdr(w=65535,h=65535)),*base[1:]]),False,'pixel bound')
emit('zero-width',png([(b'IHDR',ihdr(w=0)),*base[1:]]),False,'invalid dimensions')
emit('inflate-overrun',png([base[0],(b'IDAT',zlib.compress(bytes(1024*1024))),base[2]]),False,'inflated scanline size bound')
emit('inflate-short',png([base[0],(b'IDAT',zlib.compress(b'\0')),base[2]]),False,'short scanline')
emit('filter5',png([base[0],(b'IDAT',zlib.compress(b'\x05'+bytes(24)+bytes(7*25))),base[2]]),False,'invalid filter')
emit('noncontiguous-idat',png([base[0],(b'IDAT',z[:5]),(b'tEXt',b'x\0y'),(b'IDAT',z[5:]),base[2]]),False,'IDAT order')
emit('late-trns',png([base[0],base[1],(b'tRNS',bytes(6)),base[2]]),False,'tRNS order')
idx=make(3)
emit('palette-index-outside',png([idx[0],idx[1],idx[2],(b'IDAT',zlib.compress(b''.join(b'\0'+bytes([4]*8) for _ in range(8)))),idx[-1]]),False,'index beyond palette')
emit('palette-length',png([idx[0],(b'PLTE',b'abcd'),*idx[2:]]),False,'PLTE invalid length')
emit('palette-trns-overflow',png([idx[0],idx[1],(b'tRNS',bytes(5)),*idx[3:]]),False,'tRNS beyond palette')
emit('palette-missing',png([idx[0],*idx[3:]]),False,'missing palette')

# Additional independent container and metadata boundaries.
emit('split-idat-bytewise',png([base[0],(b'IDAT',b''),*[(b'IDAT',bytes([v])) for v in z],base[2]]))
emit('concat-zlib',png([base[0],(b'IDAT',z+zlib.compress(b'x')),base[2]]),False,'concatenated zlib stream')
emit('inflate-extra-row',png([base[0],(b'IDAT',zlib.compress(zlib.decompress(z)+bytes(25))),base[2]]),False,'extra inflated row')
emit('after-iend',raw+b'trailing',False,'bytes after IEND')
anc=chunk(b'tEXt',b'x\0y');anc=anc[:-1]+bytes([anc[-1]^1]);emit('ancillary-crc',SIG+chunk(*base[0])+anc+b''.join(chunk(*c) for c in base[1:]),False,'unknown ancillary CRC')
for orient in [1,6]:
 tiff=b'II'+struct.pack('<HIH',42,8,1)+struct.pack('<HHI',274,3,1)+struct.pack('<H',orient)+b'\0\0'+struct.pack('<I',0)
 emit(f'exif{orient}',png([base[0],(b'eXIf',tiff),*base[1:]]),orient==1,'EXIF orientation unsupported' if orient!=1 else '')
emit('indexed-short-trns',png([idx[0],idx[1],(b'tRNS',b'\0'),*idx[3:]]))
for color,label,key in [(0,'gray',struct.pack('>H',288)),(2,'rgb',struct.pack('>HHH',496,20,20))]:
 c=make(color);emit(label+'-trns-high-byte',png([c[0],(b'tRNS',key),*c[1:]]),False,'out-of-range 8-bit tRNS key')
# Pixel patterns force wraparound, row boundaries, and nonconstant Paeth choices.
for color,label,bpp in [(0,'gray',1),(2,'rgb',3),(4,'grayalpha',2),(6,'rgba',4)]:
 for f in range(5):
  rows=[bytes((x*73+y*41+(x*y*19))%256 for x in range(8*bpp)) for y in range(8)]
  emit(f'{label}-varied{f}',png([(b'IHDR',ihdr(color=color)),(b'IDAT',zlib.compress(filtered(rows,bpp,f))),(b'IEND',b'')]))

(P/'manifest.json').write_text(json.dumps(cases,indent=2)+'\n')
print(len(cases),'PNGs',sum(c['accepted'] for c in cases),'supported')
