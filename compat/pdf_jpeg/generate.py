"""Self-authored synthetic JPEGs; no external image assets."""
from PIL import Image
from pathlib import Path
import hashlib,json
p=Path(__file__).resolve().parent/'fixtures'
for mode in ['RGB','L']:
 im=Image.new(mode,(16,16)); colors=[(240,20,20),(20,220,20),(20,20,240),(230,220,20)] if mode=='RGB' else [32,96,160,224]
 for y in range(16):
  for x in range(16):im.putpixel((x,y),colors[(y//8)*2+x//8])
 name='rgb' if mode=='RGB' else 'gray'
 im.save(p/f'{name}.jpg',quality=95,subsampling=0,optimize=False)
 if mode=='RGB':
  im.save(p/'adobe-rgb.jpg',quality=95,subsampling=0,keep_rgb=True)
  im.save(p/'progressive.jpg',quality=95,subsampling=0,progressive=True)
  exif=Image.Exif();exif[274]=6;im.save(p/'exif6.jpg',quality=95,subsampling=0,exif=exif)
  im.convert('CMYK').save(p/'cmyk.jpg',quality=95)
adobe=(p/'adobe-rgb.jpg').read_bytes();pos=adobe.index(b'\xff\xee');size=int.from_bytes(adobe[pos+2:pos+4],'big');gray=(p/'gray.jpg').read_bytes();(p/'gray-adobe.jpg').write_bytes(gray[:2]+adobe[pos:pos+2+size]+gray[2:])
rgb=(p/'rgb.jpg').read_bytes();(p/'truncated.jpg').write_bytes(rgb[:-20]);(p/'not-jpeg.jpg').write_bytes(b'not a JPEG')
(p/'manifest.json').write_text(json.dumps({f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(p.glob('*.jpg'))},indent=2)+'\n')
