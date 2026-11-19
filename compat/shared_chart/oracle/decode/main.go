package main

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/converter/pptx"
	"github.com/shibukawa/bdf/converter/xlsx"
	"os"
	"path/filepath"
	"strings"
)

func must(e error) {
	if e != nil {
		panic(e)
	}
}
func exclusive(path string, data []byte) error {
	f, e := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0644)
	if e != nil {
		return e
	}
	_, e = f.Write(data)
	ce := f.Close()
	if e != nil {
		return e
	}
	return ce
}
func main() {
	if len(os.Args) != 3 {
		panic("usage: INPUT NEW_OUTPUT_DIRECTORY")
	}
	in, out := os.Args[1], os.Args[2]
	info, e := os.Lstat(in)
	must(e)
	if !info.Mode().IsRegular() || info.Size() > 33554432 {
		panic("regular input at most 32 MiB required")
	}
	must(os.Mkdir(out, 0755))
	var d *bdf.Document
	var warns []string
	if strings.HasSuffix(in, ".bdf") {
		r, e := bdf.OpenSingleFile(in)
		must(e)
		defer r.Close()
		d, e = r.ToDocument()
		must(e)
	} else if strings.HasSuffix(in, ".pptx") {
		r, e := pptx.ConvertFile(in, &pptx.Options{NoSystemFonts: true, SystemFonts: true})
		must(e)
		d = r.Doc
		warns = r.Warnings
	} else {
		r, e := xlsx.ConvertFile(in, &xlsx.Options{NoSystemFonts: true, SystemFonts: true})
		must(e)
		d = r.Doc
		warns = r.Warnings
	}
	f, e := os.OpenFile(filepath.Join(out, "document.bdf"), os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	must(e)
	must(d.WriteSingle(f))
	must(f.Close())
	r, e := bdf.OpenSingleFile(filepath.Join(out, "document.bdf"))
	must(e)
	defer r.Close()
	dump := map[string]any{"manifest": r.Manifest, "warnings": warns}
	parts := []any{}
	for _, p := range r.Manifest.Parts {
		data, e := r.Part(p.H)
		must(e)
		row := map[string]any{"entry": p, "sha256": fmt.Sprintf("%x", sha256.Sum256(data))}
		must(exclusive(filepath.Join(out, p.H.String()+".bin"), data))
		if p.T == bdf.PartObject {
			o, e := r.Object(p.H)
			must(e)
			ins, e := o.Instructions()
			must(e)
			row["object"] = o
			row["instructions"] = ins
		}
		parts = append(parts, row)
	}
	dump["parts"] = parts
	b, e := json.MarshalIndent(dump, "", "  ")
	must(e)
	must(exclusive(filepath.Join(out, "dump.json"), b))
}
