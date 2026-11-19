package main

import (
	"encoding/json"
	"fmt"
	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/internal/sfnt"
	"os"
	"path/filepath"
	"sort"
)

func must(e error) {
	if e != nil {
		panic(e)
	}
}
func main() {
	out := os.Args[1]
	must(os.Mkdir(out, 0755))
	font, e := os.ReadFile("converter/pptx/testdata/fonts/MPLUS1p-Regular-subset.ttf")
	must(e)
	f, e := sfnt.Parse(font)
	must(e)
	codes := []int{}
	for c, g := range f.Cmap {
		if c >= 33 && g != 0 {
			codes = append(codes, int(c))
		}
	}
	sort.Ints(codes)
	seen := map[uint16]bool{}
	chars := []rune{}
	for _, c := range codes {
		g := f.Cmap[uint32(c)]
		if !seen[g] {
			seen[g] = true
			chars = append(chars, rune(c))
		}
		if len(chars) == 300 {
			break
		}
	}
	fmt.Println("unique", len(chars))
	if len(chars) < 300 {
		panic("need300")
	}
	b, _ := json.Marshal(chars)
	jf, e := os.OpenFile(filepath.Join(out, "bank-codepoints.json"), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	must(e)
	_, e = jf.Write(b)
	must(e)
	must(jf.Close())
	d := bdf.NewDocument()
	hfont := d.AddFont(font)
	v := d.NewView("pages", bdf.ViewFixed, "")
	for page := 0; page < 2; page++ {
		o := bdf.NewObject()
		ref := o.AddFont(bdf.EmbeddedFont(hfont, 400, bdf.StyleNormal))
		o.Font(ref, 12).FillColor(bdf.RGB(0, 0, 0))
		for row := 0; row < 15; row++ {
			for col := 0; col < 20; col++ {
				i := row*20 + col
				if page == 1 {
					i = 299 - i
				}
				o.FillText(string(chars[i]), float32(10+col*18), float32(20+row*18), 0)
			}
		}
		o.SetBBox(0, 0, 380, 300)
		h, _ := d.AddObject(o)
		v.AddPage(380, 300, bdf.Layer{Role: bdf.RoleBody, Obj: h})
	}
	fp, e := os.OpenFile(filepath.Join(out, "bank-300-two-pages.bdf"), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	must(e)
	must(d.WriteSingle(fp))
	must(fp.Close())
}
