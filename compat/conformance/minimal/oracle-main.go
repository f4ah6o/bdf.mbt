// Run only inside a verified a5e4d7a6 upstream checkout, not this module.
package main
import (
 "crypto/sha256"
 "encoding/json"
 "fmt"
 "os"
 "path/filepath"
 "regexp"
 "github.com/shibukawa/bdf/conformance"
)
type entry struct { ID string `json:"id"`; Kind string `json:"kind"`; Input string `json:"input"`; SHA256 string `json:"sha256"`; Size int `json:"size"` }
func must(err error) { if err != nil { panic(err) } }
func main() {
 if len(os.Args)!=3 { panic("INPUT_DIR NEW_OUTPUT_JSON") }
 raw,err:=os.ReadFile(filepath.Join(os.Args[1],"manifest.json"));must(err)
 var entries []entry;must(json.Unmarshal(raw,&entries));if len(entries)>64 {panic("case limit")}
 rows:=[]any{}
 for _,e:=range entries {
  if !regexp.MustCompile(`^[a-z0-9-]+\.bin$`).MatchString(e.Input)||e.Size<0||e.Size>4096 {panic("invalid synthetic input")}
  path:=filepath.Join(os.Args[1],e.Input);stat,err:=os.Stat(path);must(err);if !stat.Mode().IsRegular()||stat.Size()!=int64(e.Size){panic("size drift")}
  data,err:=os.ReadFile(path);must(err);if fmt.Sprintf("%x",sha256.Sum256(data))!=e.SHA256 {panic("hash drift")}
  expected,err:=conformance.Observe(e.Kind,data);must(err)
  rows=append(rows,map[string]any{"id":e.ID,"kind":e.Kind,"input":e.Input,"sha256":e.SHA256,"size":e.Size,"expected":expected})
 }
 data,err:=json.MarshalIndent(rows,"","  ");must(err)
 file,err:=os.OpenFile(os.Args[2],os.O_WRONLY|os.O_CREATE|os.O_EXCL,0600);must(err);defer file.Close()
 _,err=file.Write(append(data,'\n'));must(err)
}
