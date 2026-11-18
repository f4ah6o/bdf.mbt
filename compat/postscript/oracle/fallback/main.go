package main

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/vector/psbdf"
	"os"
	"path/filepath"
)

func main() {
	if len(os.Args) != 4 {
		panic("usage: fallback INPUT.bdf NEW_OUTPUT.ps PINNED_FONT_DIR")
	}
	expected := map[string]string{
		"MPLUS1p-Regular-subset.ttf": "bc7bca835d915e0a670ff00866010ac7acf7af42ba14f7bee0764650dfb3b8cf",
		"OFL.txt":                    "da15da6b1496d4de18f97e2ad1b722ef8a1c121149c2c93b2cf7eac6ac27b35c",
	}
	entries, err := os.ReadDir(os.Args[3])
	if err != nil {
		panic(err)
	}
	if len(entries) != len(expected) {
		panic("fallback directory must contain only pinned MPLUS and OFL")
	}
	for _, entry := range entries {
		want, ok := expected[entry.Name()]
		if !ok {
			panic("unexpected fallback file")
		}
		path := filepath.Join(os.Args[3], entry.Name())
		info, err := os.Lstat(path)
		if err != nil || !info.Mode().IsRegular() {
			panic("fallback file must be regular")
		}
		data, err := os.ReadFile(path)
		if err != nil {
			panic(err)
		}
		if fmt.Sprintf("%x", sha256.Sum256(data)) != want {
			panic("fallback file hash mismatch")
		}
	}

	r, e := bdf.OpenSingleFile(os.Args[1])
	if e != nil {
		panic(e)
	}
	defer r.Close()
	d, e := r.ToDocument()
	if e != nil {
		panic(e)
	}
	f, e := os.OpenFile(os.Args[2], os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if e != nil {
		panic(e)
	}
	defer f.Close()
	res, e := psbdf.Write(f, d, &psbdf.Options{NoSystemFonts: true, RasterDPI: 72, FontDirs: []string{os.Args[3]}})
	if e != nil {
		panic(e)
	}
	json.NewEncoder(os.Stdout).Encode(res)
}
