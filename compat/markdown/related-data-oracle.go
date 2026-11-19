//go:build ignore

// Build with the pinned upstream Go module, as for export-audit-oracle.go.
package main

import (
	"bytes"
	"encoding/csv"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strings"

	"github.com/shibukawa/bdf"
	fullparquet "github.com/shibukawa/bdf/converter/parquet"
	"github.com/shibukawa/bdf/encoding/parquet"
	"github.com/yuin/goldmark"
	"github.com/yuin/goldmark/extension"
	gfm "github.com/yuin/goldmark/extension/ast"
	"github.com/yuin/goldmark/text"
)

type sourceTable struct {
	Columns []bdf.TableColumn `json:"columns"`
	Rows    int64             `json:"rows"`
	CSV     string            `json:"csv"`
}

func check(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

func fullCSV(data []byte) string {
	table, err := fullparquet.ReadTable(bytes.NewReader(data), int64(len(data)), -1)
	check(err)
	var out bytes.Buffer
	writer := csv.NewWriter(&out)
	headers := make([]string, len(table.Columns))
	for index, column := range table.Columns {
		headers[index] = column.Name
	}
	check(writer.Write(headers))
	for _, values := range table.Rows {
		row := make([]string, len(values))
		for index, value := range values {
			row[index] = parquet.Text(table.Columns[index], value)
		}
		check(writer.Write(row))
	}
	writer.Flush()
	check(writer.Error())
	return out.String()
}

func writeRelated(path string, table bdf.Table, data []byte) {
	doc := bdf.NewDocument()
	view := doc.NewView("main", bdf.ViewFixed, "")
	table.View, table.Page, table.Title = "main", 1, "Data"
	check(doc.AddTable(&table, data))
	object := bdf.NewObject()
	font := object.AddFont(bdf.SystemFont("sans-serif", 400, bdf.StyleNormal))
	object.Font(font, 10)
	object.Mark(bdf.MarkFigure, "Data").Mark(bdf.MarkData, table.ID).Mark(bdf.MarkEnd, "")
	object.Mark(bdf.MarkParagraph, "").FillText("After", 10, 50, 100)
	part, _ := doc.AddObject(object)
	view.AddPage(200, 100, bdf.Layer{Role: bdf.RoleBody, Obj: part})
	out, err := os.Create(path)
	check(err)
	check(doc.WriteSingle(out))
	check(out.Close())
}

type tableShape struct {
	RowLines []int `json:"row_lines"`
	Columns  []int `json:"columns"`
}

func writeTableShapes() {
	var previews map[string]string
	check(json.NewDecoder(os.Stdin).Decode(&previews))
	parser := goldmark.New(goldmark.WithExtensions(extension.Table)).Parser()
	shapes := make(map[string][]tableShape, len(previews))
	for name, markdown := range previews {
		document := parser.Parse(text.NewReader([]byte(markdown)))
		tables := []tableShape{}
		for block := document.FirstChild(); block != nil; block = block.NextSibling() {
			if _, ok := block.(*gfm.Table); !ok {
				continue
			}
			var shape tableShape
			line, offset := 0, 0
			for row := block.FirstChild(); row != nil; row = row.NextSibling() {
				line += strings.Count(markdown[offset:row.Pos()], "\n")
				offset = row.Pos()
				shape.RowLines = append(shape.RowLines, line)
				shape.Columns = append(shape.Columns, row.ChildCount())
			}
			tables = append(tables, shape)
		}
		shapes[name] = tables
	}
	check(json.NewEncoder(os.Stdout).Encode(shapes))
}

func main() {
	if len(os.Args) == 2 && os.Args[1] == "table-shapes" {
		writeTableShapes()
		return
	}
	if len(os.Args) < 4 {
		log.Fatal("usage: related-data-oracle UPSTREAM OUTPUT NAME [NAME...]")
	}
	upstream, output := os.Args[1], os.Args[2]
	sources := make(map[string]sourceTable)
	for _, name := range os.Args[3:] {
		doc, err := bdf.OpenSingleFile(filepath.Join(upstream, "testdata", "parquet", name+".bdf"))
		check(err)
		table, data, err := doc.Table("data")
		check(err)
		check(doc.Close())
		standalone, err := os.ReadFile(filepath.Join(upstream, "converter", "parquet", "testdata", name+".parquet"))
		check(err)
		if !bytes.Equal(data, standalone) {
			log.Fatalf("%s: embedded Parquet differs from the standalone input", name)
		}
		sources[name] = sourceTable{Columns: table.Columns, Rows: table.Rows, CSV: fullCSV(data)}
		writeRelated(filepath.Join(output, "associated", name+".bdf"), *table, data)
	}

	columns := []parquet.Column{{Name: "Header", Type: parquet.String}, {Name: "Right", Type: parquet.String}}
	for _, size := range []int{99, 100, 101} {
		rows := make([][]any, size)
		for index := range rows {
			rows[index] = []any{fmt.Sprintf("row-%d\rnext", index+1), fmt.Sprintf("right-%d", index+1)}
		}
		data, err := parquet.Encode(&parquet.Table{Columns: columns, Rows: rows})
		check(err)
		table := bdf.Table{ID: "data", Rows: int64(size), Columns: []bdf.TableColumn{
			{Name: "Header", Type: "string"}, {Name: "Right", Type: "string"},
		}}
		writeRelated(filepath.Join(output, "boundary", fmt.Sprintf("rows%d.bdf", size)), table, data)
	}
	check(json.NewEncoder(os.Stdout).Encode(sources))
}
