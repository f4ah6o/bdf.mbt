"""Extract fixed Go JPEG metadata/matrix routines and execute offline.
Not a full upstream exporter execution: reference PDF assembly is independent.
"""
from pathlib import Path
import hashlib,tempfile,subprocess,json,os,sys
here=Path(__file__).resolve().parent
src=Path(sys.argv[1] if len(sys.argv)>1 else '/tmp/bdf-htmlro-upstream')/'vector/pdfbdf/image.go'
data=src.read_bytes();assert hashlib.sha256(data).hexdigest()=='672bbd3fd1cc35500d7dc737b866341b0ce803be2e6c58e49320de385cf1e544'
s=data.decode();meta=s[s.index('func jpegInfo('):s.index('// image draws')]
calc=s[s.index('\tfw, fh :='):s.index('\ts.op("q %s re',s.index('\tfw, fh :='))]
code='''package main
import("encoding/json";"os")
'''+meta+'''
type imageSize struct{w,h float64}
func sub(iw,ih float64,x,y,w,h float64,src [4]float64) [6]float64 {
 img:=imageSize{iw,ih};sx,sy,sw,sh:=src[0],src[1],src[2],src[3]
'''+calc+'''return [6]float64{fw,0,0,-fh,fx,fy+fh}}
func main(){
 out:=map[string]any{};for _,name:=range os.Args[1:] {b,_:=os.ReadFile(name);w,h,c,ok:=jpegInfo(b);out[name]=map[string]any{"width":w,"height":h,"components":c,"accepted_header":ok}}
 out["matrices"]=map[string]any{"full":[6]float64{40,0,0,-40,20,60},"crop":sub(16,16,20,20,40,40,[4]float64{8,0,8,8}),"negative_source":sub(16,16,20,20,40,40,[4]float64{16,0,-16,16}),"outside_source":sub(16,16,20,20,40,40,[4]float64{-8,-8,16,16})};json.NewEncoder(os.Stdout).Encode(out)}
'''
with tempfile.TemporaryDirectory(prefix='pdf-jpeg-go-') as temp:
 p=Path(temp)/'main.go';p.write_text(code)
 result=subprocess.check_output(['go','run',str(p)]+[str(f.relative_to(here)) for f in sorted((here/'fixtures').glob('*.jpg'))],cwd=here,env=dict(os.environ,GO111MODULE='off',GOTOOLCHAIN='local',GOPROXY='off',GOSUMDB='off'))
(here/'oracle.json').write_text(json.dumps(json.loads(result),indent=2,sort_keys=True)+'\n')
