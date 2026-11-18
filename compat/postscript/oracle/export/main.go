package main

import (
	"encoding/json"
	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/vector/psbdf"
	"os"
)

func main() {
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
	res, e := psbdf.Write(f, d, &psbdf.Options{NoSystemFonts: true, RasterDPI: 72})
	if e != nil {
		panic(e)
	}
	json.NewEncoder(os.Stdout).Encode(res)
}
