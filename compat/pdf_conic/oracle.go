package main

import (
	"log"
	"os"

	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/vector/pdfbdf"
)

func main() {
	if len(os.Args) != 3 {
		log.Fatal("usage: pdf-conic-oracle synthetic.bdf NEW.pdf")
	}
	src, err := bdf.OpenSingleFile(os.Args[1])
	if err != nil {
		log.Fatal(err)
	}
	defer src.Close()
	doc, err := src.ToDocument()
	if err != nil {
		log.Fatal(err)
	}
	out, err := os.OpenFile(os.Args[2], os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		log.Fatal(err)
	}
	if _, err := pdfbdf.Write(out, doc, &pdfbdf.Options{NoSystemFonts: true}); err != nil {
		log.Fatal(err)
	}
	if err := out.Close(); err != nil {
		log.Fatal(err)
	}
}
