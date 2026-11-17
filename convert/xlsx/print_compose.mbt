///|
struct XlsxPrintLayer {
  region : Int32
  layer : Int32
  object : Bytes
  drawn : Bool
}

///|
fn xlsx_print_place(
  writer : @core.DocumentWriter,
  object : @core.ObjectBuilder,
  regions : XlsxPrintRegions,
  layers : Array[XlsxPrintLayer],
  key : String,
  x : Double,
  y : Double,
) -> Unit raise {
  let id = match regions.keys.get(key) {
    Some(id) => id
    None => return
  }
  let region = regions.regions[id]
  for phase in 0..<3 {
    for layer in layers {
      if layer.region != id || layer.layer != phase || !layer.drawn {
        continue
      }
      let hash = writer.add_part("obj", layer.object)
      object.save()
      if phase != 1 {
        object.clip_rect(
          Float::from_double(x),
          Float::from_double(y),
          Float::from_double(region.width * regions.plan.scale),
          Float::from_double(region.height * regions.plan.scale),
        )
      }
      let scale = Float::from_double(regions.plan.scale)
      object.transform(
        scale,
        0.0F,
        0.0F,
        scale,
        Float::from_double(x),
        Float::from_double(y),
      )
      let ref = object.add_object(
        hash,
        (
          0.0F,
          0.0F,
          Float::from_double(region.width),
          Float::from_double(region.height),
        ),
      )
      object.use_object(ref)
      object.restore()
    }
  }
}

///|
// Return body canvas and heading origin. Headers/footers remain separate page
// layers. The border region is not rectangular-clipped (its segments are cut).
fn xlsx_print_page_body(
  writer : @core.DocumentWriter,
  regions : XlsxPrintRegions,
  layers : Array[XlsxPrintLayer],
  page : Int32,
) -> (@core.ObjectBuilder, Double, Double) raise {
  let p = regions.plan
  let object = @core.ObjectBuilder::new()
  if p.pages.is_empty() {
    return (object, p.margins[0], p.margins[2])
  }
  let (a, i, j) = p.pages[page]
  let area = p.areas[a]
  let row_titles = p.row_titles(area.rows[i].0)
  let col_titles = match p.names.title_columns {
    Some((_, last)) => area.columns[j].0 > last
    None => false
  }
  let w = p.columns.pos(area.columns[j].1) -
    p.columns.pos(area.columns[j].0) +
    p.header_width +
    (if col_titles { p.title_width } else { 0.0 })
  let h = p.rows.pos(area.rows[i].1) -
    p.rows.pos(area.rows[i].0) +
    p.header_height +
    (if row_titles { p.title_height } else { 0.0 })
  let avail_w = p.paper_width - p.margins[0] - p.margins[1]
  let avail_h = p.paper_height - p.margins[2] - p.margins[3]
  let x = p.margins[0] +
    (if p.setup.horizontal_center {
      Double::max(avail_w - w * p.scale, 0.0) / 2.0
    } else {
      0.0
    })
  let y = p.margins[2] +
    (if p.setup.vertical_center {
      Double::max(avail_h - h * p.scale, 0.0) / 2.0
    } else {
      0.0
    })
  let hx = x + p.header_width * p.scale
  let hy = y + p.header_height * p.scale
  let bx = hx + (if col_titles { p.title_width * p.scale } else { 0.0 })
  let by = hy + (if row_titles { p.title_height * p.scale } else { 0.0 })
  if row_titles && col_titles {
    xlsx_print_place(writer, object, regions, layers, "corner", hx, hy)
  }
  if row_titles {
    xlsx_print_place(writer, object, regions, layers, "a\{a}:t:\{j}", bx, hy)
  }
  if col_titles {
    xlsx_print_place(writer, object, regions, layers, "a\{a}:l:\{i}", hx, by)
  }
  xlsx_print_place(writer, object, regions, layers, "a\{a}:b:\{i}:\{j}", bx, by)
  (object, x, y)
}
