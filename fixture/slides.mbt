///|
fn build_slides(
  writer : @core.DocumentWriter,
  fonts : Fonts,
  img : String,
  icon_h : String,
  icon_bb : (Float, Float, Float, Float),
) -> Json raise {
  let master = @core.ObjectBuilder::new()
  let bg = master.add_paint(
    @core.Gradient(0, [0, 0, 0, 540], [
      { offset: 0, color: 0xf7f9fcff, },
      { offset: 1, color: 0xdce6f2ff, },
    ]),
  )
  master.fill_paint(bg)
  master.fill_rect(0, 0, 960, 540)
  master.fill_color(0x1f3a5fff)
  master.fill_rect(0, 504, 960, 36)
  let ic = master.add_object(icon_h, icon_bb)
  for i in 0..<3 {
    master.use_object_at(ic, 840 + f(i) * 32, 510)
  }
  let fr = master.add_font(fonts.regular)
  master.font(fr, 12)
  master.fill_color(0xffffffff)
  master.fill_text(
    "BDF fixture deck",
    24,
    526,
    fonts.regular_m.advance("BDF fixture deck", 12),
  )
  let mh = add(writer, master)
  let pages : Array[Json] = []
  for
    i, title in [
      "Shapes and paths", "Images, clips and blending", "Text styles",
    ] {
    let body = @core.ObjectBuilder::new()
    let fb = body.add_font(fonts.bold)
    let fr = body.add_font(fonts.regular)
    body.mark(3, "title")
    body.mark(6, "1")
    body.font(fb, 36)
    body.fill_color(0x1f3a5fff)
    body.fill_text(title, 48, 80, fonts.bold_m.advance(title, 36))
    let num = (i + 1).to_string() + " / 3"
    body.mark(3, "page-number")
    body.font(fr, 12)
    body.fill_color(0xffffffff)
    body.text_style(1, 0, 0, 0)
    body.fill_text(num, 820, 526, fonts.regular_m.advance(num, 12))
    body.text_style(0, 0, 0, 0)
    if i == 0 {
      let rr = path(body, b"\x08", [60, 130, 260, 160, 18])
      body.fill_color(0x4c9be8ff)
      body.fill_path(rr, 0)
      body.stroke_color(0x1f3a5fff)
      body.line(4, 1, 1, 10)
      body.dash([12, 8], 0)
      body.stroke_path(rr)
      body.dash([], 0)
      let rg = body.add_paint(
        @core.Gradient(1, [470, 200, 10, 470, 210, 90], [
          { offset: 0, color: 0xfff2b0ff, },
          { offset: 1, color: 0xe07a1fff, },
        ]),
      )
      let c = circle(body, 470, 210, 80)
      body.fill_paint(rg)
      body.fill_path(c, 0)
      let wp = path(body, b"\x00\x03\x01\x04", [
        600, 280, 680, 120, 760, 360, 880, 160, 880, 300,
      ])
      body.fill_color(0x2ea06ca0)
      body.fill_path(wp, 0)
      body.stroke_color(0x1c6040ff)
      body.line(3, 0, 0, 10)
      body.stroke_path(wp)
      let rp = path(body, b"\x06\x06", [
        200, 400, 70, 70, 0, 0, 6.2831855, 0, 200, 400, 40, 40, 0, 0, 6.2831855,
        0,
      ])
      body.fill_color(0x9b59b6ff)
      body.fill_path(rp, 1)
      body.save()
      body.translate(500, 400)
      body.transform(1, 0, 0.5, 1, 0, 0)
      body.fill_color(0xe74c3cff)
      body.fill_rect(-60, -40, 120, 80)
      body.stroke_color(0x401010ff)
      body.line(2, 0, 2, 10)
      body.stroke_rect(-60, -40, 120, 80)
      body.restore()
      let text = "dashed round rect, radial circle, bezier, even-odd ring, skewed rect"
      body.font(fr, 16)
      body.fill_color(0x333333ff)
      body.fill_text(text, 48, 500, fonts.regular_m.advance(text, 16))
    } else if i == 1 {
      let im = body.add_image(img)
      body.mark(10, "Checkerboard")
      body.image(im, 60, 130, 200, 200)
      body.mark(11, "")
      body.smoothing(false, 0)
      body.image(im, 290, 130, 200, 200)
      body.smoothing(true, 2)
      let clip = circle(body, 640, 230, 100)
      body.save()
      body.clip_path(clip, 0)
      body.image(im, 540, 130, 200, 200)
      body.restore()
      body.mark(10, "Enlarged corner of the checkerboard")
      body.save()
      body.clip_rect(780, 130, 120, 200)
      body.image_sub(im, 16, 16, 32, 32, 760, 130, 200, 200)
      body.restore()
      body.mark(11, "")
      body.save()
      body.alpha(0.5)
      body.fill_color(0xff0000ff)
      body.fill_rect(60, 360, 160, 120)
      body.blend(1)
      body.fill_color(0x0080ffff)
      body.fill_rect(140, 400, 160, 120)
      body.restore()
      body.save()
      body.shadow(0x00000080, 12, 6, 6)
      body.fill_color(0xffffffff)
      body.fill_rect(400, 370, 200, 120)
      body.restore()
      body.group_begin(0.6, 0, 640, 360, 260, 150)
      body.fill_color(0x2ea06cff)
      body.fill_rect(660, 380, 140, 100)
      body.fill_color(0xe74c3cff)
      body.fill_rect(740, 410, 140, 90)
      body.group_end()
      let pat = body.add_paint(@core.Pattern(im, 0, [1, 0, 0, 1, 0, 0]))
      body.fill_paint(pat)
      body.fill_rect(60, 500, 840, 20)
    } else {
      let mut y = 140.0F
      body.mark(7, "")
      for sz in [12, 18, 24, 36] {
        let text = "Regular " + sz.to_string() + "pt — The quick brown fox"
        body.mark(8, "")
        body.font(fr, f(sz))
        body.fill_color(0x222222ff)
        body.fill_text(text, 60, y, fonts.regular_m.advance(text, f(sz)))
        y += f(sz) * 1.4
      }
      body.mark(11, "")
      let text = "Bold 28pt with stroke"
      body.font(fb, 28)
      body.fill_color(0x4c9be8ff)
      body.fill_text(text, 60, y + 20, fonts.bold_m.advance(text, 28))
      body.stroke_color(0x1f3a5fff)
      body.line(1, 0, 0, 10)
      body.stroke_text(text, 60, y + 20, fonts.bold_m.advance(text, 28))
      let text = "advance correction: squeezed to 60%"
      body.font(fr, 18)
      body.fill_color(0xc0392bff)
      body.fill_text(text, 60, y + 70, fonts.regular_m.advance(text, 18) * 0.6)
      body.text_style(0, 0, 0, 4)
      body.fill_text("letterSpacing 4pt", 60, y + 110, 0)
      body.text_style(0, 0, 0, 0)
      let sysf = body.add_font({
        hash: None,
        family: "serif",
        weight: 400,
        style: 1,
      })
      body.font(sysf, 18)
      body.fill_color(0x222222ff)
      body.fill_text("system serif italic (no correction)", 60, y + 150, 0)
      body.link(60, y + 130, 300, 24, "https://example.com/")
      body.link(48, 50, 300, 40, "#page=1")
    }
    pages.push(
      page(960, 540, [layer("master", mh), layer("body", add(writer, body))]),
    )
  }
  Json::object({
    "id": s("slides"),
    "kind": s("fixed"),
    "title": s("Slides"),
    "pages": Json::array(pages),
  })
}
