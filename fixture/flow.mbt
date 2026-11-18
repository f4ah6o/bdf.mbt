///|
fn build_flow(
  writer : @core.DocumentWriter,
  fonts : Fonts,
  icon_h : String,
  icon_bb : (Float, Float, Float, Float),
) -> Json raise {
  let header = @core.ObjectBuilder::new()
  let hf = header.add_font(fonts.bold)
  header.font(hf, 10)
  header.fill_color(0x666666ff)
  header.fill_text(
    "BDF fixture — flow view",
    72,
    48,
    fonts.bold_m.advance("BDF fixture — flow view", 10),
  )
  header.stroke_color(0xccccccff)
  header.line(0.5, 0, 0, 10)
  let rule = path(header, b"\x00\x01", [72, 56, 523.3, 56])
  header.stroke_path(rule)
  let hh = add(writer, header)
  let footer = @core.ObjectBuilder::new()
  let ic = footer.add_object(icon_h, icon_bb)
  footer.mark(10, "BDF logo")
  footer.use_object_at(ic, 285.65, 789.9)
  footer.mark(11, "")
  let fh = add(writer, footer)
  let lorem = [
    "BDF is a display-list format for browsers. Each page is a list of", "objects, and each object is a stream of instructions that map directly",
    "onto the Canvas 2D API. Fonts and images are stored as the browser", "already understands them, so the decoder stays small.",
    "", "Repeated content such as this header and footer is stored once and", "referenced by hash from every page. The body of each page is its own",
    "object, laid out inside the body rectangle so that a viewer can stack", "bodies vertically for a continuous reading mode.",
  ]
  let pages : Array[Json] = []
  for pn in 0..<2 {
    let b = @core.ObjectBuilder::new()
    let fb = b.add_font(fonts.bold)
    let fr = b.add_font(fonts.regular)
    let mut y = 92.0F
    let title = "Section " + (pn + 1).to_string()
    b.mark(6, "1")
    b.font(fb, 20)
    b.fill_color(0x1f3a5fff)
    b.fill_text(title, 72, y, fonts.bold_m.advance(title, 20))
    y += 32
    b.font(fr, 11)
    b.fill_color(0x222222ff)
    for _ in 0..<3 {
      b.mark(0, "")
      for line in lorem {
        if line == "" {
          b.mark(0, "")
        } else {
          b.mark(1, "")
          b.fill_text(line, 72, y, fonts.regular_m.advance(line, 11))
        }
        y += 15
      }
      y += 8
    }
    b.stroke_color(0x999999ff)
    b.line(0.75, 0, 0, 10)
    b.mark(9, "")
    for r in 0..<4 {
      for c in 0..<3 {
        let x = 72.0F + f(c) * 120
        let yy = y + f(r) * 18
        if r == 0 {
          b.fill_color(0xe8eef6ff)
          b.fill_rect(x, yy, 120, 18)
        }
        b.stroke_rect(x, yy, 120, 18)
        let cell = "R" + (r + 1).to_string() + "C" + (c + 1).to_string()
        let cell_ref = String::from_array([('A'.to_int() + c).unsafe_to_char()]) +
          (r + 1).to_string() +
          (if r == 0 { " col" } else { "" })
        b.mark(2, cell_ref)
        b.fill_color(0x222222ff)
        b.fill_text(cell, x + 6, yy + 13, fonts.regular_m.advance(cell, 11))
      }
    }
    b.mark(11, "")
    let p = page(595.3, 841.9, [
      layer("header", hh),
      layer("body", add(writer, b)),
      layer("footer", fh),
    ])
    if p is Json::Object(fields) {
      fields["body"] = Json::object({
        "x": n(72),
        "y": n(72),
        "w": n(451.3),
        "h": n(697.9),
      })
    }
    pages.push(p)
  }
  let table : @parquet.Table = {
    columns: [
      { name: "R1C1", kind: @parquet.StringColumn, },
      { name: "R1C2", kind: @parquet.IntegerColumn, },
      { name: "R1C3", kind: @parquet.NumberColumn, },
    ],
    rows: Array::makei(3, i => {
      [
        @parquet.StringValue("R" + (i + 2).to_string() + "C1"),
        @parquet.IntegerValue((i + 2).to_int64()),
        @parquet.NumberValue((i + 2).to_double() / 2),
      ]
    }),
  }
  let th = writer.add_part("table", @parquet.encode(table))
  writer.add_table(
    Json::object({
      "id": s("table-1"),
      "title": s("Section 1"),
      "part": s(th),
      "rows": n(3),
      "columns": Json::array([
        Json::object({ "name": s("R1C1"), "type": s("string") }),
        Json::object({ "name": s("R1C2"), "type": s("integer") }),
        Json::object({ "name": s("R1C3"), "type": s("number") }),
      ]),
      "view": s("doc"),
      "page": n(1),
    }),
  )
  Json::object({
    "id": s("doc"),
    "kind": s("flow"),
    "title": s("Document"),
    "continuous": Json::object({ "gap": n(24) }),
    "pages": Json::array(pages),
  })
}
