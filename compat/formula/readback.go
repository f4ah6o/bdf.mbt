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

func glyphYSpan(obj *bdf.ObjectPart, glyph bdf.Glyph) (float32, float32) {
	minY, maxY := pathYSpan(obj.Paths[glyph.Path].Inline)
	return minY + glyph.Y, maxY + glyph.Y
}

// Return the vertical interval covered by both stretched delimiters.
func verifyDelimiterGrowth(label string, tall, plain *bdf.ObjectPart, tallGlyphs, plainGlyphs []bdf.Glyph) (sharedMin, sharedMax float32) {
	require(len(tallGlyphs) >= 4 && len(plainGlyphs) == 3, label+" unexpected delimiter glyph count")
	sharedMin, sharedMax = -math.MaxFloat32, math.MaxFloat32
	for _, side := range []struct {
		name        string
		tall, plain bdf.Glyph
	}{
		{"left", tallGlyphs[0], plainGlyphs[0]},
		{"right", tallGlyphs[len(tallGlyphs)-1], plainGlyphs[len(plainGlyphs)-1]},
	} {
		tallMin, tallMax := glyphYSpan(tall, side.tall)
		plainMin, plainMax := glyphYSpan(plain, side.plain)
		require(tallMax-tallMin > (plainMax-plainMin)*1.3, label+" "+side.name+" delimiter did not stretch")
		sharedMin = max(sharedMin, tallMin)
		sharedMax = min(sharedMax, tallMax)
	}
	return sharedMin, sharedMax
}

func operatorGaps(label string, glyphs []bdf.Glyph, advances [3]float64) (afterMinus, beforeRelation, afterRelation float64) {
	require(len(glyphs) == 4, label+" expected four glyphs for unary/Greek/relational expression")
	require(glyphs[0].X == 0, label+" unexpected leading space before unary minus")
	return float64(glyphs[1].X-glyphs[0].X) - advances[0],
		float64(glyphs[2].X-glyphs[1].X) - advances[1],
		float64(glyphs[3].X-glyphs[2].X) - advances[2]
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
	require(len(rawGlyphs[4]) == 5, "candidate delimited fraction must have 5 glyphs")
	sharedMin, sharedMax := verifyDelimiterGrowth("candidate", rawObjs[4], rawObjs[7], rawGlyphs[4], rawGlyphs[7])
	for _, glyph := range rawGlyphs[4][1:4] {
		minY, maxY := glyphYSpan(rawObjs[4], glyph)
		require(sharedMin <= minY && sharedMax >= maxY, "candidate delimiters do not cover the fraction")
	}

	// 5: -\alpha \le \beta
	const size = 32.0
	const tolerance = 0.001
	// The synthetic fixture supplies advances in em for minus, alpha and le.
	afterMinus, beforeRelation, afterRelation := operatorGaps("candidate", rawGlyphs[5],
		[3]float64{0.65 * size, 0.625 * size, 0.65 * size})
	require(math.Abs(afterMinus) < tolerance, "candidate unary minus has trailing operator space")
	require(math.Abs(beforeRelation-size/8) < tolerance, "candidate missing or incorrect space before relation")
	require(math.Abs(afterRelation-size/8) < tolerance, "candidate missing or incorrect space after relation")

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

	style := formula.Style{Size: size, Display: true}
	goTall := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`\left(\frac{x}{y}\right)`), style).Object().Encode()))
	goPlain := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`(x)`), style).Object().Encode()))
	goTallGlyphs, _ := inspectObject(goTall)
	goPlainGlyphs, _ := inspectObject(goPlain)
	verifyDelimiterGrowth("upstream", goTall, goPlain, goTallGlyphs, goPlainGlyphs)

	goRelPart := must(bdf.DecodeObject(ts.Layout(formula.ParseTeX(`-\alpha \le \beta`), style).Object().Encode()))
	goRelG, _ := inspectObject(goRelPart)
	var goAdvances [3]float64
	for i, tex := range [3]string{`-`, `\alpha`, `\le`} {
		goAdvances[i] = ts.Layout(formula.ParseTeX(tex), style).Width()
	}
	goAfterMinus, goBeforeRelation, goAfterRelation := operatorGaps("upstream", goRelG, goAdvances)
	require(math.Abs(goAfterMinus) < tolerance, "upstream unary minus has trailing operator space")
	require(goBeforeRelation > tolerance && goAfterRelation > tolerance, "upstream relation must have space on both sides")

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
