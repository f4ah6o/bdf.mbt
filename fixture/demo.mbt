///|
/// Build the public synthetic three-view demo; no filesystem or network I/O.
pub fn demo_bytes() -> Bytes raise {
  let meta : Json = {
    "dc": {
      "title": "BDF fixture",
      "creator": ["bdf-go", "BDF fixture generator"],
      "subject": ["slides", "flow", "sheet"],
      "language": ["en", "ja"],
      "date": "2026-09-26",
    },
    "source": "fixture",
    "generator": "bdf-go/0.1",
  }
  let writer = @core.DocumentWriter::new(meta~)
  let fonts = load_fonts(writer)
  let img = writer.add_part("img", checker_png())
  let (ih, ib) = icon(writer)
  let views = [
    build_slides(writer, fonts, img, ih, ib),
    build_flow(writer, fonts, ih, ib),
    build_sheet(writer, fonts, img),
  ]
  for view in views {
    writer.add_view(view)
  }
  let doc = @core.open_single(writer.write_single())
  for i, view in doc.manifest.views {
    let resolve = (hash : String) => {
      Some(@core.decode_object_resources(doc.part(hash)))
    }
    let runs = if view.kind == "sheet" {
      @render.build_sheet_text_index(view.tiles, view.tile_size, resolve)
    } else {
      @render.build_page_text_index(view, resolve)
    }
    let h = writer.add_part("idx", @core.encode_text_index(runs))
    if views[i] is Json::Object(fields) {
      fields["textIndex"] = s(h)
    }
  }
  writer.write_single()
}

///|
pub fn demo() -> @core.Document raise {
  @core.open_single(demo_bytes())
}
