// Build with unchanged upstream value.go, color.go and colornames.go after
// changing only their package lines to main; see compare_upstream.py.
package main

import (
 "encoding/json"
 "fmt"
 "math"
 "unicode"
 "strings"
)

func main() {
 if unicode.Version != "17.0.0" { panic("SVG lowercase oracle requires Unicode 17.0.0; got " + unicode.Version) }
 out := map[string]any{}
 for c:=rune(0);c<=unicode.MaxRune;c++ {
  if (c>=0xD800 && c<=0xDFFF) || c==58 || c==59 { continue }
  key:="x"+string(c)+"x"; lower:=strings.ToLower(key)
  if lower!=key { out[fmt.Sprintf("lower:%d",c)]=lower }
 }
 for _, s := range []string{"12", " ,\t-1.5e2px", "+.5.5", "3e", "1em", "", "abc", ".", "-", ", 😀", "1e999px", "-0", "1e-999tail"} {
  v, rest, ok := ParseNumber(s); var number any = v
  if math.IsInf(v, 0) || math.IsNaN(v) { number = nil }
  out["number:"+s] = []any{number, rest, ok}
 }
 for _, s := range []string{"10px\u00a0", "10", "10İN", "72pt", "1in", "2.54cm", "25.4mm", "6pc", "101.6q", " 3 PX ", "50%", "2em", "2ex", "auto", "10furlongs", "1 2"} {
  v, ok := ParseLength(s, 200, 12); if ok { out["length:"+s] = v } else { out["length:"+s] = nil }
 }
 for _, s := range []string{"translate\u00a0(10)", "", "translate(10)", "scale(2 3)", "rotate(90)", "rotate(90,10,10)", "skewX(45)", "skewY(45)", "matrix(1 2 3 4 5 6)", "translate(10,0) scale(2)", "scale(2),translate(10,0)", "translate(5) bogus(1) scale(9)", "matrix(1 2 3)", "translate() scale()", "scale(2😀)"} { out["transform:"+s] = ParseTransform(s) }
 cur := Color{R:.25,G:.5,B:.75,A:1}
 for _, s := range []string{"\fred", "\u0085red\u3000", "\u1680red\u2007", "\u2028red\u202f", "whİte", "#f00", "#F00a", "#0080ff", "#0080ff80", "rgb(0,128,255)", "rgba(0,0,0,.5)", "rgb(100% 0% 50% / 25%)", "rgb(300,-5,0)", "rgb(1e999,0,0)", "rgb(+nan,0,0)", "rgb(-nan,0,0)", "hsl(1e20,100%,50%)", "hsl(120,100%,50%)", "hsla(240deg 100% 50% / .5)", "hsl(-120,100%,50%)", "hsl(0,0%,40%)", "rebeccapurple", " ReD ", "transparent", "currentColor", "", "none", "url(#g)", "#ff", "#ggg", "#0_0", "#0x0", "#12345", "rgb(1,2)", "rgb(", "notacolour"} {
  c, ok := ParseColor(s,cur); if ok { out["color:"+s] = []float64{c.R,c.G,c.B,c.A} } else { out["color:"+s] = nil }
 }
 for _, s := range []string{"\ffill:red !important\f", " FILL : red !important;stroke:blue;bad; A: b:c", "FİLL:red;ẞ:Σ;𐐀:x", "a:; :x; a:2 !important", "color:red!important ; x:1:2"} { out["css:"+s] = parseDecls(s) }
 data, err := json.Marshal(out); if err != nil { panic(err) }; fmt.Println(string(data))
}
