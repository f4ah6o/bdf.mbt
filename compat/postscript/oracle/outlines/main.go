package main

import (
	"bytes"
	"github.com/shibukawa/bdf"
	"image"
	"image/color"
	"image/png"
	"os"
	"path/filepath"
)

func must(e error) {
	if e != nil {
		panic(e)
	}
}
func main() {
	out := os.Args[1]
	must(os.Mkdir(out, 0755))
	save := func(name string, draw func(*bdf.Document, *bdf.Object)) {
		d := bdf.NewDocument()
		o := bdf.NewObject()
		draw(d, o)
		o.SetBBox(0, 0, 300, 200)
		h, _ := d.AddObject(o)
		d.NewView("pages", bdf.ViewFixed, "").AddPage(300, 200, bdf.Layer{Role: bdf.RoleBody, Obj: h})
		f, e := os.OpenFile(filepath.Join(out, name+".bdf"), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
		must(e)
		must(d.WriteSingle(f))
		must(f.Close())
	}
	save("opaque-path", func(d *bdf.Document, o *bdf.Object) {
		o.FillColor(bdf.RGB(220, 20, 50)).FillRect(10, 10, 70, 50)
		o.Save().Transform(1, 0.2, -0.1, 1, 90, 20).ClipRect(0, 0, 100, 100).FillColor(bdf.RGB(20, 90, 210)).FillPath(o.AddPath((&bdf.Path{}).Circle(50, 50, 40)), bdf.NonZero).Restore()
		o.StrokeColor(bdf.RGB(0, 120, 40)).Line(3, bdf.CapRound, bdf.JoinRound, 10).Dash([]float32{6, 3}, 2).StrokeRect(20, 130, 240, 40)
	})
	save("opaque-gradient", func(d *bdf.Document, o *bdf.Object) {
		p := o.AddPaint(bdf.LinearGradient(10, 0, 140, 0, bdf.Stop{Offset: 0, Color: bdf.RGB(255, 0, 0)}, bdf.Stop{Offset: .4, Color: bdf.RGB(0, 255, 0)}, bdf.Stop{Offset: 1, Color: bdf.RGB(0, 0, 255)}))
		o.FillPaint(p).FillRect(10, 10, 130, 100)
		q := o.AddPaint(bdf.RadialGradient(220, 70, 0, 220, 70, 55, bdf.Stop{Offset: 0, Color: bdf.RGB(255, 255, 255)}, bdf.Stop{Offset: 1, Color: bdf.RGB(0, 0, 0)}))
		o.FillPaint(q).FillPath(o.AddPath((&bdf.Path{}).Circle(220, 70, 55)), bdf.NonZero)
	})
	save("opaque-image", func(d *bdf.Document, o *bdf.Object) {
		im := image.NewRGBA(image.Rect(0, 0, 16, 16))
		for y := 0; y < 16; y++ {
			for x := 0; x < 16; x++ {
				im.SetRGBA(x, y, color.RGBA{uint8(x * 16), uint8(y * 16), 80, 255})
			}
		}
		var b bytes.Buffer
		must(png.Encode(&b, im))
		r := o.AddImage(d.AddImage(b.Bytes()))
		o.Image(r, 10, 10, 100, 100).ImageSub(r, 4, 2, 8, 10, 150, 20, 100, 120)
	})
	for _, f := range []struct{ name, path, text string }{{"ttf", "converter/pptx/testdata/fonts/MPLUS1p-Regular-subset.ttf", "Hello 日本"}, {"cff", "internal/sfnt/testdata/STIXTwoMath-cff-subset.otf", "ABC xyz 123"}, {"woff2", "converter/font/testdata/stix.woff2", "ABC xyz 123"}} {
		f := f
		save("text-"+f.name, func(d *bdf.Document, o *bdf.Object) {
			p, e := os.ReadFile(f.path)
			must(e)
			r := o.AddFont(bdf.EmbeddedFont(d.AddFont(p), 400, bdf.StyleNormal))
			o.Font(r, 18).FillColor(bdf.RGB(0, 0, 0)).StrokeText(f.text, 20, 40, 0)
			o.TextStyle(bdf.AlignCenter, bdf.BaselineTop, bdf.DirLTR, 1).StrokeText("ABC", 150, 70, 90)
			o.TextStyle(bdf.AlignLeft, bdf.BaselineAlphabetic, bdf.DirLTR, 0).StrokeColor(bdf.RGB(200, 20, 20)).Line(1, bdf.CapButt, bdf.JoinMiter, 10).StrokeText("ABC", 20, 150, 0)
		})
	}
	save("text-cff-present", func(d *bdf.Document, o *bdf.Object) {
		p, e := os.ReadFile("internal/sfnt/testdata/STIXTwoMath-cff-subset.otf")
		must(e)
		r := o.AddFont(bdf.EmbeddedFont(d.AddFont(p), 400, bdf.StyleNormal))
		o.Font(r, 28).FillColor(bdf.RGB(0, 0, 0)).StrokeText("xxx", 20, 40, 0)
		o.TextStyle(bdf.AlignCenter, bdf.BaselineTop, bdf.DirLTR, 1).StrokeText("xxx", 150, 70, 90)
		o.TextStyle(bdf.AlignLeft, bdf.BaselineAlphabetic, bdf.DirLTR, 0).StrokeColor(bdf.RGB(200, 20, 20)).Line(1, bdf.CapButt, bdf.JoinMiter, 10).StrokeText("xxx", 20, 150, 0)
	})

}
