//go:build ignore

// Run this file from the pinned shibukawa/bdf source tree.
package main

import (
	"fmt"
	"image"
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

type ruleRect struct {
	x, y, w, h float32
}

func inspectObject(part *bdf.ObjectPart) ([]bdf.Glyph, []ruleRect) {
	var out []bdf.Glyph
	var rules []ruleRect
	must(struct{}{}, part.Walk(func(in bdf.Instr) {
		switch in.Op {
		case bdf.OpFillColor:
		case bdf.OpFillRect:
			rules = append(rules, ruleRect{
				x: in.Args[0].(float32),
				y: in.Args[1].(float32),
				w: in.Args[2].(float32),
				h: in.Args[3].(float32),
			})
		case bdf.OpFillPathRun:
			out = append(out, in.Args[1].([]bdf.Glyph)...)
		default:
			panic(fmt.Sprintf("unexpected extended formula opcode 0x%x", in.Op))
		}
	}))
	return out, rules
}

func pathYSpan(p *bdf.Path) (minY, maxY float32) {
	require(p != nil && len(p.Verbs) > 0, "expected inline path")
	minY, maxY = float32(math.MaxFloat32), float32(-math.MaxFloat32)
	idx := 0
	for _, v := range p.Verbs {
		var pts int
		switch v {
		case bdf.VerbMove, bdf.VerbLine:
			pts = 1
		case bdf.VerbQuad:
			pts = 2
		case bdf.VerbCubic:
			pts = 3
		case bdf.VerbClose:
			continue
		default:
			panic(fmt.Sprintf("unexpected path verb 0x%x", v))
		}
		for range pts {
			y := p.Args[idx+1]
			if y < minY {
				minY = y
			}
			if y > maxY {
				maxY = y
			}
			idx += 2
		}
	}
	return minY, maxY
}

func inkedCount(img *image.RGBA) int {
	n := 0
	for i := 3; i < len(img.Pix); i += 4 {
		if img.Pix[i] > 127 {
			n++
		}
	}
	return n
}

func verifyExtended(path string, ts *formula.Typesetter) {
	doc := must(bdf.OpenSingleFile(path))
	defer doc.Close()
	m, _ := doc.StoredManifest()
	require(len(m.Views) == 2 && len(m.Views[0].Pages) == 6 && len(m.Views[1].Pages) == 8, "wrong extended fixture views")

	r := imagebdf.New(must(doc.ToDocument()), nil)
	rawObjs := make([]*bdf.ObjectPart, 8)
	rawGlyphs := make([][]bdf.Glyph, 8)
	for i, page := range m.Views[1].Pages {
		h := page.Layers[0].Obj
		o := must(doc.Object(h))
		require(len(o.Deps()) == 0 && len(o.Fonts) == 0 && len(o.Images) == 0, "extended formula must have independent inline paths")
		require(len(o.Paths) > 0, "extended formula must have inline paths")
		g := glyphs(o)
		require(len(g) > 0, "extended formula must have glyphs")
		rawObjs[i] = o
		rawGlyphs[i] = g
		img := must(r.Object(h, 1))
		require(inkedCount(img) > 0, fmt.Sprintf("extended raw page %d rendered zero ink", i))
	}
	for i, layer := range m.Views[0].Pages {
		h := m.Views[1].Pages[i].Layers[0].Obj
		p := must(doc.Object(layer.Layers[0].Obj))
		require(len(p.Objects) == 1 && p.Objects[0] == h, "extended placed page hash mismatch")
		in := must(p.Instructions())
		require(len(in) == 1 && in[0].Op == bdf.OpUseAt && in[0].Args[0] == uint64(0), "expected USE_AT in extended page")
		require(in[0].Args[1] == float32(20) && in[0].Args[2] == float32(76), "unexpected extended USE_AT placement")
	}

	// Candidate structural/coordinate invariants:
	// 0: \frac{a+b}{c-d} @ 32, 6: same @ 64
	gFrac := rawGlyphs[0]
	require(len(gFrac) == 7, "candidate \\frac{a+b}{c-d} must have 7 glyphs")
	barY := gFrac[6].Y
	for k := 0; k < 3; k++ {
		require(gFrac[k].Y < barY, "candidate numerator must lie above fraction bar")
	}
	for k := 3; k < 6; k++ {
		require(gFrac[k].Y > barY, "candidate denominator must lie below fraction bar")
	}
	wRatio := rawObjs[6].BBox.W / rawObjs[0].BBox.W
	hRatio := rawObjs[6].BBox.H / rawObjs[0].BBox.H
	require(wRatio > 1.98 && wRatio < 2.02 && hRatio > 1.98 && hRatio < 2.02, "candidate \\frac 2x size scaling mismatch")

	// 1: \sqrt[3]{x+1} -> [x, +, 1, 3, surd]
	gSqrt := rawGlyphs[1]
	require(len(gSqrt) == 5, "candidate \\sqrt[3]{x+1} must have 5 entries")
	require(gSqrt[3].X < gSqrt[0].X && gSqrt[3].Y < 0, "candidate radical index must sit left and above baseline")
	require(gSqrt[0].Y == 0 && len(rawObjs[1].Paths[gSqrt[4].Path].Inline.Verbs) == 10, "candidate radical polygon/baseline mismatch")

	// 2: \sum_{i=1}^{n} i -> [sum, n, i, =, 1, i]
	gSum := rawGlyphs[2]
	require(len(gSum) == 6, "candidate \\sum_{i=1}^{n} i must have 6 glyphs")
	require(gSum[1].Y < gSum[0].Y && gSum[2].Y > gSum[0].Y, "candidate sum limits must sit above and below operator")
	require(gSum[5].X > gSum[1].X && gSum[5].X > gSum[4].X && gSum[5].Y == 0, "candidate sum integrand placement mismatch")

	// 3: \int_0^1 x -> [int, 1, 0, x]
	gInt := rawGlyphs[3]
	require(len(gInt) == 4, "candidate \\int_0^1 x must have 4 glyphs")
	require(gInt[1].X > gInt[0].X && gInt[1].Y < 0 && gInt[2].X > gInt[0].X && gInt[2].Y > 0, "candidate integral scripts mismatch")
	require(gInt[3].X > gInt[1].X && gInt[3].Y == 0, "candidate integral integrand mismatch")

	// 4: \left(\frac{x}{y}\right) vs 7: (x)
	require(rawObjs[4].BBox.H > rawObjs[7].BBox.H*1.3, "candidate \\left(\\frac{x}{y}\\right) must be taller than (x)")
	_, tallMax := pathYSpan(rawObjs[4].Paths[rawGlyphs[4][0].Path].Inline)
	tallMin, _ := pathYSpan(rawObjs[4].Paths[rawGlyphs[4][0].Path].Inline)
	plainMin, plainMax := pathYSpan(rawObjs[7].Paths[rawGlyphs[7][0].Path].Inline)
	require((tallMax-tallMin) > (plainMax-plainMin)*1.3, "candidate delimiter did not stretch")

	// 5: -\alpha \le \beta
	gRel := rawGlyphs[5]
	require(len(gRel) == 4, "candidate -\\alpha \\le \\beta must have 4 glyphs")
	for i := 1; i < len(gRel); i++ {
		require(gRel[i-1].X < gRel[i].X, "candidate unary/Greek/relational ordering mismatch")
	}

	// Upstream Go parity reference across all 6 constructs:
	goFrac32 := ts.Layout(formula.ParseTeX(`\frac{a+b}{c-d}`), formula.Style{Size: 32, Display: true})
	goFrac64 := ts.Layout(formula.ParseTeX(`\frac{a+b}{c-d}`), formula.Style{Size: 64, Display: true})
	require(math.Abs(goFrac64.Width()/goFrac32.Width()-2.0) < 1e-4, "upstream \\frac 2x scaling mismatch")
	goFracPart := must(bdf.DecodeObject(goFrac32.Object().Encode()))
	goFracG, goFracR := inspectObject(goFracPart)
	require(len(goFracR) == 1 && len(goFracG) == 6, "upstream \\frac expected 1 rule and 6 glyphs")
	goBarY := goFracR[0].y
	var above, below int
	for _, g := range goFracG {
		if g.Y < goBarY {
			above++
		} else if g.Y > goBarY {
			below++
		}
	}
	require(above == 3 && below == 3, "upstream \\frac numerator/denominator must bracket bar")

	goSqrtPart := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`\sqrt[3]{x+1}`), formula.Style{Size: 32, Display: true}).Object().Encode()))
	goSqrtG, goSqrtR := inspectObject(goSqrtPart)
	require(len(goSqrtR) == 1 && len(goSqrtG) >= 4, "upstream \\sqrt[3]{x+1} missing bar or glyphs")
	require(goSqrtG[0].Y < 0, "upstream \\sqrt[3] degree must sit above baseline")

	goSum := ts.Layout(formula.ParseTeX(`\sum_{i=1}^{n} i`), formula.Style{Size: 32, Display: true})
	goSumPart := must(bdf.DecodeObject(goSum.Object().Encode()))
	goSumG, _ := inspectObject(goSumPart)
	require(len(goSumG) >= 5, "upstream \\sum_{i=1}^{n} i glyph count too small")
	var goMinY, goMaxY float32 = goSumG[0].Y, goSumG[0].Y
	for _, g := range goSumG[1:] {
		if g.Y < goMinY {
			goMinY = g.Y
		}
		if g.Y > goMaxY {
			goMaxY = g.Y
		}
	}
	require(goMinY < 0 && goMaxY > 0, "upstream \\sum limits must span above and below baseline")

	goIntPart := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`\int_0^1 x`), formula.Style{Size: 32, Display: true}).Object().Encode()))
	goIntG, _ := inspectObject(goIntPart)
	require(len(goIntG) == 4 && goIntG[3].X > goIntG[0].X && goIntG[3].Y == 0, "upstream \\int_0^1 x integrand placement mismatch")

	goTall := ts.Layout(formula.ParseTeX(`\left(\frac{x}{y}\right)`), formula.Style{Size: 32, Display: true}).Object()
	goPlain := ts.Layout(formula.ParseTeX(`(x)`), formula.Style{Size: 32, Display: true}).Object()
	require(goTall.BBox.H > goPlain.BBox.H*1.3, "upstream \\left(\\frac{x}{y}\\right) must exceed (x) height")

	goRelPart := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`-\alpha \le \beta`), formula.Style{Size: 32, Display: true}).Object().Encode()))
	goRelG, _ := inspectObject(goRelPart)
	require(len(goRelG) == 4, "upstream -\\alpha \\le \\beta expected 4 glyphs")
	for i := 1; i < len(goRelG); i++ {
		require(goRelG[i-1].X < goRelG[i].X, "upstream -\\alpha \\le \\beta left-to-right ordering mismatch")
	}

	fmt.Printf("extended candidate BDF OK (6 pages / 8 raw objs); upstream Go verified all 6 extended constructs\n")
}

func main() {
	require(len(os.Args) == 2 || len(os.Args) == 3, "usage: readback FORMULA.bdf [EXTENDED.bdf]")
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
	if len(os.Args) == 3 {
		verifyExtended(os.Args[2], ts)
	}
}
