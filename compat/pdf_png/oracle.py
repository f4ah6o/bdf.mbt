"""Execute Go standard PNG decoder plus exact fixed upstream pixel-plane code."""
from pathlib import Path
import hashlib,json,subprocess,tempfile,os,sys
H=Path(__file__).resolve().parent;U=Path(sys.argv[1] if len(sys.argv)>1 else '/tmp/bdf-htmlro-upstream');src=U/'vector/pdfbdf/image.go'

# Refuse silently changing the decoder/toolchain that defines these expectations.
if (H/'sources.json').exists():
 pinned=json.loads((H/'sources.json').read_text())
 root=Path(subprocess.check_output(['go','env','GOROOT'],text=True).strip())
 assert subprocess.check_output(['go','version'],text=True).strip()==pinned['go_version']
 for name,sha in pinned['go_png_sources'].items():assert hashlib.sha256((root/name).read_bytes()).hexdigest()==sha,name

s=src.read_text();assert hashlib.sha256(src.read_bytes()).hexdigest()=='672bbd3fd1cc35500d7dc737b866341b0ce803be2e6c58e49320de385cf1e544'
pixels=s[s.index('func (ex *exporter) pixels'):s.index('// jpegInfo')]
code='''package main
import("bytes";"encoding/hex";"encoding/json";"fmt";"image";"image/draw";"image/color";"image/png";"os";"path/filepath")
type ref int
func(r ref) String()string{return fmt.Sprintf("%d 0 R",r)}
type stream struct{Dict string `json:"dict"`;Data string `json:"data"`}
type writer struct{compress bool;streams []stream}
func(w *writer)addStream(d string,b []byte,c bool)ref{w.streams=append(w.streams,stream{d,hex.EncodeToString(b)});return ref(len(w.streams))}
type exporter struct{pw *writer}
'''+pixels+'''
func main(){out:=map[string]any{};for _,name:=range os.Args[1:] {
 b,e:=os.ReadFile(name);if e!=nil{panic(e)};im,e:=png.Decode(bytes.NewReader(b));if e!=nil{out[filepath.Base(name)]=map[string]any{"error":e.Error()};continue}
 pix,ok:=im.(*image.NRGBA);if !ok||im.Bounds().Min!=(image.Point{}){r:=im.Bounds();pix=image.NewNRGBA(image.Rect(0,0,r.Dx(),r.Dy()));draw.Draw(pix,pix.Bounds(),im,r.Min,draw.Src)}
 straight:=image.NewNRGBA(image.Rect(0,0,im.Bounds().Dx(),im.Bounds().Dy()));for y:=0;y<straight.Rect.Dy();y++{for x:=0;x<straight.Rect.Dx();x++{straight.SetNRGBA(x,y,color.NRGBAModel.Convert(im.At(x,y)).(color.NRGBA))}};sx:=exporter{&writer{}};sr:=sx.pixels(straight,"");ex:=exporter{&writer{}};r:=ex.pixels(pix,"");out[filepath.Base(name)]=map[string]any{"straight_streams":sx.pw.streams,"straight_image_ref":int(sr),"streams":ex.pw.streams,"image_ref":int(r),"width":pix.Bounds().Dx(),"height":pix.Bounds().Dy()}
 };json.NewEncoder(os.Stdout).Encode(out)}
'''
with tempfile.TemporaryDirectory(prefix='pdf-png-oracle-') as tmp:
 p=Path(tmp)/'main.go';p.write_text(code)
 files=[str(p.relative_to(H)) for p in sorted((H/'fixtures').glob('*.png')) if p.stem!='oversize']
 result=subprocess.check_output(['go','run',str(p),*files],cwd=H,env=dict(os.environ,GO111MODULE='off',GOTOOLCHAIN='local',GOPROXY='off',GOSUMDB='off'))
r=json.loads(result);r['oversize.png']={'not_decoded':'deliberately exceeds candidate pixel bound; avoid huge Go allocation'}
(H/'oracle.json').write_text(json.dumps(r,indent=2,sort_keys=True)+'\n')
root=Path(subprocess.check_output(['go','env','GOROOT'],text=True).strip())
hashes={str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((root/'src/image/png').glob('*.go')) if not p.name.endswith('_test.go')}
(H/'sources.json').write_text(json.dumps({'upstream_commit':'a5e4d7a6b202cfe73de44b0be51f6fb86cd8ee22','image.go':hashlib.sha256(src.read_bytes()).hexdigest(),'go_version':subprocess.check_output(['go','version'],text=True).strip(),'go_png_sources':hashes},indent=2)+'\n')
