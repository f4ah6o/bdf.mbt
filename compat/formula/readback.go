//go:build ignore

// Run this file from the pinned shibukawa/bdf source tree.
package main

import (
	"fmt"
	"math"
	"os"

	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/image/formula"
	"github.com/shibukawa/bdf/raster/imagebdf"
)

func require(ok bool, what string) {
	if !ok {
		panic(what)
	}
}

func must[T any](x T, err error) T {
	if err != nil {
		panic(err)
	}
	return x
}

func glyphs(o *bdf.ObjectPart) []bdf.Glyph {
	var out []bdf.Glyph
	for _, op := range must(o.Instructions()) {
		switch op.Op {
		case bdf.OpFillColor:
		case bdf.OpFillPathRun:
			out = append(out, op.Args[1].([]bdf.Glyph)...)
		default:
			panic(fmt.Sprintf("unexpected formula opcode 0x%x", op.Op))
		}
	}
	return out
}

func directions(g []bdf.Glyph) {
	require(len(g) == 5, "want five drawing glyphs")
	require(g[0].X == 0 && g[0].Y == 0 && g[2].Y == 0 && g[3].Y == 0 &&
		g[1].Y < 0 && g[4].Y > 0, "unexpected baseline or script directions")
	for i := 1; i < len(g); i++ {
		require(g[i-1].X < g[i].X, "unexpected glyph drawing order")
	}
}

func main() {
	require(len(os.Args) == 2, "usage: readback FORMULA.bdf")
	doc := must(bdf.OpenSingleFile(os.Args[1]))
	defer doc.Close()
	m, _ := doc.StoredManifest()
	require(len(m.Views) == 2 && len(m.Views[0].Pages) == 2 && len(m.Views[1].Pages) == 1, "wrong fixture views")
	h := m.Views[1].Pages[0].Layers[0].Obj
	o := must(doc.Object(h))
	require(len(o.Deps()) == 0 && len(o.Fonts) == 0 && len(o.Images) == 0, "formula must have independent inline paths")
	g := glyphs(o)
	require(len(o.Paths) == 5, "five distinct paths expected in candidate")
	directions(g)
	for i, layer := range m.Views[0].Pages {
		p := must(doc.Object(layer.Layers[0].Obj))
		require(len(p.Objects) == 1 && p.Objects[0] == h, "translated page must use same formula hash")
		in := must(p.Instructions())
		require(len(in) == 1 && in[0].Op == bdf.OpUseAt && in[0].Args[0] == uint64(0), "expected USE_AT")
		require(in[0].Args[1] == []float32{20, 50}[i] && in[0].Args[2] == []float32{44, 100}[i], "unexpected placement")
	}
	r := imagebdf.New(must(doc.ToDocument()), nil)
	standalone := must(r.Object(h, 1))
	at := func(x, y int) uint8 { return standalone.RGBAAt(x, y).A }
	require(at(8, -8) == 255 && at(25, -24) == 255 && at(84, 6) == 255, "clipped or missing standalone ink")
	require(at(8, -24) == 0 && at(25, -8) == 0 && at(84, 18) == 0, "stray or misplaced standalone ink")

	ts := must(formula.New(nil))
	f := formula.ParseTeX("x^2+y_1")
	lo := ts.Layout(f, formula.Style{Size: 32})
	hi := ts.Layout(f, formula.Style{Size: 64})
	for _, x := range [][2]float64{{lo.Width(), hi.Width()}, {lo.Height(), hi.Height()}, {lo.Depth(), hi.Depth()}} {
		require(x[0] > 0 && math.Abs(x[1]-2*x[0]) < 1e-5, "upstream geometry must scale by two")
	}
	encoded := lo.Object().Encode()
	goGlyphs := glyphs(must(bdf.DecodeObject(encoded)))
	directions(goGlyphs)
	fmt.Printf("candidate BDF obj %s bbox %+v standalone %v glyphs %v\n", h, o.BBox, standalone.Bounds(), g)
	fmt.Printf("pinned Go width/height/depth %.6f/%.6f/%.6f glyphs %v\n", lo.Width(), lo.Height(), lo.Depth(), goGlyphs)
}
