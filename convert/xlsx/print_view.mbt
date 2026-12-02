///|
priv struct XlsxPrintRequest {
  file_name : String
  paper : String
  names : Map[Int32, XlsxPrintNames]
  views : Array[Map[String, Json]]
  both : Bool
  no_text_index : Bool
}

///|
fn xlsx_print_axis(
  runs : Array[@sheet.Run],
  default_size : Double,
) -> XlsxPrintAxis {
  let positions : Array[Double] = [0]
  for run in runs {
    for _ in 0..<run.count {
      positions.push(positions.last().unwrap() + run.size.to_double())
    }
  }
  { positions, default_size, }
}

///|
fn xlsx_print_store_view(
  writer : @core.DocumentWriter,
  regions : XlsxPrintRegions,
  sink : @sheet.GridRegionSink,
  children : Array[(Int32, Int32, Bytes)],
  chart_objects : Map[Int32, Bytes],
  id : String,
  title : String,
  no_text_index : Bool,
  hf : XlsxPrintHeaderFooter,
  base : XlsxPrintHfStyle,
  sheet_name : String,
  file_name : String,
  face : @sfnt.Font?,
  font_hash : String?,
  events : Array[(String, String)],
) -> Map[String, Json] raise {
  let objects : Map[String, @core.ObjectResources] = Map([])
  for (_, _, bytes) in children {
    let hash = writer.add_part("obj", bytes)
    objects[hash] = @core.decode_object_resources(bytes)
  }
  if !no_text_index {
    // The print children include placement wrappers. Their chart bodies are
    // already registered by drawing, but are not in the print children array.
    for _, bytes in chart_objects {
      let hash = @core.sha256_hex(bytes).unsafe_substring(start=0, end=32)
      if !objects.contains(hash) {
        objects[hash] = @core.decode_object_resources(bytes)
      }
    }
  }
  let layers : Array[XlsxPrintLayer] = []
  for layer in sink.output {
    let hash = writer.add_part("obj", layer.object)
    objects[hash] = @core.decode_object_resources(layer.object)
    layers.push({
      region: layer.region,
      layer: layer.phase,
      object: layer.object,
      drawn: layer.drawn,
      end_language: layer.end_language,
    })
  }
  let pages : Array[Json] = []
  let index : Array[@core.IndexRun] = []
  let p = regions.plan
  for page in 0..<Int32::max(1, p.pages.length()) {
    let (canvas, x, y) = xlsx_print_page_body(writer, regions, layers, page)
    xlsx_print_headings(canvas, p, page, x, y, base, face, font_hash)
    let first = if p.setup.use_first_page { p.setup.first_page } else { 1 }
    let (head, foot) = hf.codes(first + page, first)
    let encoded_layers : Array[(String, Bytes)] = []
    for
      (role, code, is_header) in [
        ("header", head, true),
        ("footer", foot, false),
      ] {
      let (_, picture) = xlsx_print_hf_sections(
        code,
        base,
        1.0,
        first + page,
        first + Int32::max(1, p.pages.length()) - 1,
        sheet_name,
        file_name,
        "",
        "",
      )
      if picture {
        events.push(
          (
            "hfpicture",
            "sheet " +
            xlsx_go_quote(sheet_name, '"') +
            ": the pictures of headers and footers are not drawn",
          ),
        )
      }
      if xlsx_print_hf_layer(
          p,
          hf,
          code,
          is_header,
          first + page,
          first + Int32::max(1, p.pages.length()) - 1,
          base,
          sheet_name,
          file_name,
          face,
          font_hash,
        )
        is Some(bytes) {
        encoded_layers.push((role, bytes))
      }
    }
    let encoded = canvas.object.encode()
    encoded_layers.push(("body", encoded))
    let page_layers : Array[Json] = []
    for layer, (role, bytes) in encoded_layers {
      let hash = writer.add_part("obj", bytes)
      page_layers.push(
        Json::object({ "role": Json::string(role), "obj": Json::string(hash) }),
      )
      if !no_text_index {
        let text = @render.extract_text(@core.decode_object_resources(bytes), key => {
          objects.get(key)
        })
        for run in text.runs {
          index.push({
            a: page,
            b: layer,
            ordinal: run.ordinal,
            separator: run.separator,
            text: run.text,
          })
        }
      }
    }
    pages.push(
      Json::object({
        "w": Json::number(Float::from_double(p.paper_width).to_double()),
        "h": Json::number(Float::from_double(p.paper_height).to_double()),
        "body": Json::object({
          "x": Json::number(Float::from_double(p.margins[0]).to_double()),
          "y": Json::number(Float::from_double(p.margins[2]).to_double()),
          "w": Json::number(
            Float::from_double(p.paper_width - p.margins[0] - p.margins[1]).to_double(),
          ),
          "h": Json::number(
            Float::from_double(p.paper_height - p.margins[2] - p.margins[3]).to_double(),
          ),
        }),
        "layers": Json::array(page_layers),
      }),
    )
  }
  let view : Map[String, Json] = {
    "id": Json::string(id),
    "kind": Json::string("flow"),
    "title": Json::string(title),
    "continuous": Json::object({ "gap": Json::number(24) }),
    "pages": Json::array(pages),
  }
  if !no_text_index {
    view["textIndex"] = Json::string(
      writer.add_part("idx", @core.encode_text_index(index)),
    )
  }
  view
}
