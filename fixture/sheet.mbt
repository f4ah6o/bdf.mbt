///|
fn build_sheet(
  writer : @core.DocumentWriter,
  fonts : Fonts,
  img : String,
) -> Json raise {
  let chart = @core.ObjectBuilder::new()
  let im = chart.add_image(img)
  chart.fill_color(0xffffffff)
  chart.fill_rect(0, 0, 320, 300)
  chart.stroke_color(0x888888ff)
  chart.line(1, 0, 0, 10)
  chart.stroke_rect(0.5, 0.5, 319, 299)
  chart.image(im, 10, 10, 300, 280)
  let ch = add(writer, chart)
  let cb = chart.bbox()
  let tiles : Map[String, Json] = {}
  for ty in 0..<2 {
    let t = @core.ObjectBuilder::new()
    let fr = t.add_font(fonts.regular)
    let fb = t.add_font(fonts.bold)
    let oy = f(ty * 2048)
    for r in (ty * 2048 / 20)..<Int32::min(200, (ty + 1) * 2048 / 20 + 1) {
      let y = f(r * 20) - oy
      for c in 0..<26 {
        let x = f(c * 64)
        let bold = r == 0 || c == 0
        let text = if r == 0 {
          "Col " + String::from_array([('A'.to_int() + c).unsafe_to_char()])
        } else if c == 0 {
          "Row " + (r + 1).to_string()
        } else {
          ((r + 1) * (c + 1)).to_string()
        }
        if r == 0 {
          t.fill_color(0xe8eef6ff)
          t.fill_rect(x, y, 64, 20)
        }
        let advance = (if bold { fonts.bold_m } else { fonts.regular_m }).advance(
          text, 10,
        )
        t.mark(
          2,
          String::from_array([('A'.to_int() + c).unsafe_to_char()]) +
          (r + 1).to_string(),
        )
        t.font(if bold { fb } else { fr }, 10)
        t.fill_color(0x222222ff)
        if bold {
          t.fill_text(text, x + 4, y + 14, advance)
        } else {
          t.text_style(1, 0, 0, 0)
          t.fill_text(text, x + 60, y + 14, advance)
          t.text_style(0, 0, 0, 0)
        }
      }
    }
    let cr = t.add_object(ch, cb)
    t.use_object_at(cr, 136, 1900 - oy)
    tiles["0," + ty.to_string()] = s(add(writer, t))
  }
  Json::object({
    "id": s("sheet1"),
    "kind": s("sheet"),
    "title": s("Sheet1"),
    "tile": n(2048),
    "cols": Json::array([Json::array([n(26), n(64)])]),
    "rows": Json::array([Json::array([n(200), n(20)])]),
    "freeze": Json::object({ "cols": n(1), "rows": n(1) }),
    "gridlines": Json::boolean(true),
    "tiles": Json::object(tiles),
  })
}
