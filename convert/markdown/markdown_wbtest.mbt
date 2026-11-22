///|
fn markdown_test_fixture(text : String) -> Bytes {
  @gzip.decompress(@base64.decode(text[:], ignore_whitespace=true)[:]) catch {
    _ => b""
  }
}

///|
fn markdown_text_of_view(doc : @core.Document, view : @core.View) -> String raise {
  let mut text = ""
  for run in @core.decode_text_index(doc.part(view.text_index.unwrap())) {
    text += run.text
  }
  text
}

///|
fn markdown_image_parts(doc : @core.Document) -> Array[@core.Part] {
  let parts : Array[@core.Part] = []
  for part in doc.manifest.parts {
    if part.kind == "img" {
      parts.push(part)
    }
  }
  parts
}

///|
test "Markdown reader pages and metadata" {
  let data = markdown_test_fixture(markdown_basic_fixture)
  let result = convert(data)
  assert_eq(result.pages > 0, true)
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  assert_eq(view.kind, "scroll")
  assert_eq(view.pages.length(), 1)
  assert_eq(result.pages, 1)
  assert_eq(view.text_index.is_empty(), false)
}

///|
test "Markdown headings, code, lists and text" {
  let data = markdown_test_fixture(markdown_basic_fixture)
  let result = convert(data)
  let doc = @core.open_single(result.bdf)
  let index = @core.decode_text_index(doc.part(doc.manifest.views[0].text_index.unwrap()))
  let mut text = ""
  for run in index {
    text += run.text
  }
  for want in ["Markdown のテスト文書", "見出し", "func main()", "完了したタスク", "リンク"] {
    assert_eq(text.contains(want), true)
  }
}

///|
test "Markdown inline SVG blocks, symbols and relative images" {
  let source = "<svg viewBox=\"0 0 400 100\" role=\"img\" aria-label=\"Bars\"><rect width=\"400\" height=\"100\" fill=\"#f6f8fa\"/><rect x=\"30\" y=\"70\" width=\"60\" height=\"30\" fill=\"url(#bar)\"/></svg>\n\n" +
    "![Passing](images/badge.svg) ![Done](images/check.svg) <svg width=\"24\" height=\"24\" viewBox=\"0 0 16 16\" aria-label=\"Dot\"><use href=\"#dot\"/></svg>\n\n" +
    "<svg style=\"display:none\"><symbol id=\"dot\" viewBox=\"0 0 16 16\"><circle cx=\"8\" cy=\"8\" r=\"6\" fill=\"currentColor\"/></symbol><linearGradient id=\"bar\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"1\"><stop offset=\"0\" stop-color=\"#1a7f37\"/><stop offset=\"1\" stop-color=\"#4ac26b\"/></linearGradient></svg>\n\n" +
    "# SVG images\n\nThe chart comes from its markup.\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let images = markdown_image_parts(doc)
  assert_eq(images.length(), 2)
  let view = doc.manifest.views[0]
  assert_eq(view.kind, "scroll")
  let text = markdown_text_of_view(doc, view)
  for want in ["Passing", "Done", "SVG images", "chart comes from its markup"] {
    assert_eq(text.contains(want), true)
  }
  let mut warned_badge = false
  let mut warned_check = false
  for warning in result.warnings {
    if warning.contains("images/badge.svg") {
      warned_badge = true
    }
    if warning.contains("images/check.svg") {
      warned_check = true
    }
  }
  assert_eq(warned_badge, true)
  assert_eq(warned_check, true)
}

///|
test "Markdown borrows definitions from a multi-line sprite sheet" {
  let source = "<svg style=\"display:none\">\n" +
    "<symbol id=\"dot\" viewBox=\"0 0 16 16\"><circle cx=\"8\" cy=\"8\" r=\"6\" fill=\"currentColor\"/></symbol>\n" +
    "</svg>\n\n" +
    "<svg width=\"24\" height=\"24\" viewBox=\"0 0 16 16\" aria-label=\"Dot\"><use href=\"#dot\"/></svg>\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  assert_eq(markdown_image_parts(doc).length(), 1)
  assert_eq(result.warnings.length(), 0)
}

test "Markdown data URI SVG image is drawn without its alternative text" {
  let source = "before ![a drawn mark](data:image/svg+xml,%3Csvg%20xmlns='http://www.w3.org/2000/svg'%20width='40'%20height='20'%3E%3Crect%20width='40'%20height='20'%20fill='%230969da'/%3E%3C/svg%3E) after"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  assert_eq(markdown_image_parts(doc).length(), 1)
  let text = markdown_text_of_view(doc, doc.manifest.views[0])
  assert_eq(text.contains("before"), true)
  assert_eq(text.contains("after"), true)
  assert_eq(text.contains("a drawn mark"), false)
  assert_eq(result.warnings.length(), 0)
}

///|
test "Markdown pages view paginates with page text indexes" {
  let source = StringBuilder::new()
  for i in 0..<8 {
    source.write_string("# Heading \{i}\n\n")
    source.write_string("word ".repeat(120))
    source.write_string("\n\n")
  }
  let data = @utf8.encode(source.to_string())
  let result = convert(data, views="pages")
  let doc = @core.open_single(result.bdf)
  assert_eq(doc.manifest.views.length(), 1)
  let view = doc.manifest.views[0]
  assert_eq(view.id, "pages")
  assert_eq(view.kind, "flow")
  assert_eq(view.pages.length() > 1, true)
  assert_eq(result.pages, view.pages.length())
  for page in view.pages {
    assert_eq(page.width, 595.3)
    assert_eq(page.height, 841.9)
  }
  let runs = @core.decode_text_index(doc.part(view.text_index.unwrap()))
  let pages_seen : Map[Int32, Bool] = Map([])
  for run in runs {
    assert_eq(run.a >= 0 && run.a < view.pages.length(), true)
    pages_seen[run.a] = true
  }
  for i in 0..<view.pages.length() {
    assert_eq(pages_seen.contains(i), true)
  }
}

///|
test "Markdown both view keeps the scroll view and adds pages" {
  let source = "# A heading\n\n" + "long text ".repeat(200)
  let data = @utf8.encode(source)
  let result = convert(data, views="both")
  let doc = @core.open_single(result.bdf)
  assert_eq(doc.manifest.views.length(), 2)
  assert_eq(doc.manifest.views[0].id, "pages")
  assert_eq(doc.manifest.views[0].kind, "flow")
  assert_eq(doc.manifest.views[1].id, "scroll")
  assert_eq(doc.manifest.views[1].kind, "scroll")
  assert_eq(doc.manifest.views[1].pages.length(), 1)
  assert_eq(doc.manifest.views[1].pages[0].width, 504.0)
  assert_eq(result.pages, doc.manifest.views[0].pages.length())
  let scroll_only = convert(data)
  assert_eq(result.warnings, scroll_only.warnings)
}

///|
test "Markdown footnote references are numbered by first use and skip code" {
  let source = "First [^b], then [^a], and `[^a]` is code.\n\n" +
    "[^a]: A note\n[^b]: B note\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let text = markdown_text_of_view(doc, doc.manifest.views[0])
  assert_eq(text.contains("[^a]"), true)
  assert_eq(text.contains("1. B note"), true)
  assert_eq(text.contains("2. A note"), true)
}

///|
test "Markdown fenced code keeps footnote definitions as code" {
  let source = "```\n[^1]: not a definition\n```\n\nText [^1].\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let text = markdown_text_of_view(doc, doc.manifest.views[0])
  assert_eq(text.contains("[^1]: not a definition"), true)
  assert_eq(text.contains("Text [^1]."), true)
}

///|
test "Markdown definition lists keep every definition" {
  let source = "Term\n: first definition\n: second definition\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let text = markdown_text_of_view(doc, doc.manifest.views[0])
  assert_eq(text.contains("Term"), true)
  assert_eq(text.contains("first definition"), true)
  assert_eq(text.contains("second definition"), true)
  assert_eq(text.contains(": second definition"), false)
}

///|
test "Markdown raw HTML skips script and style contents and warns about img" {
  let source = "<div>visible<script>hidden()</script><style>p{color:red}</style></div>\n\n" +
    "<p><img src='images/picture.png' alt='single quoted'></p>\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let text = markdown_text_of_view(doc, doc.manifest.views[0])
  assert_eq(text.contains("visible"), true)
  assert_eq(text.contains("hidden()"), false)
  assert_eq(text.contains("color:red"), false)
  assert_eq(text.contains("single quoted"), true)
  let mut warned = false
  for warning in result.warnings {
    if warning.contains("images/picture.png") {
      warned = true
    }
  }
  assert_eq(warned, true)
}

///|
test "Markdown SVG sizing follows attributes and view box" {
  let (width, height, fill) = md_svg_size("<svg viewBox=\"0 0 400 100\">")
  assert_eq(width, 225.0)
  assert_eq(height, 56.25)
  assert_eq(fill, true)
  let (width, height, fill) = md_svg_size(
    "<svg width=\"24\" height=\"24\" viewBox=\"0 0 16 16\">",
  )
  assert_eq(width, 18.0)
  assert_eq(height, 18.0)
  assert_eq(fill, false)
  let (width, height, _) = md_svg_size("<svg style=\"width: 20pt; height: 10pt\">")
  assert_eq(width, 20.0)
  assert_eq(height, 10.0)
}

///|
test "Markdown default view is the scroll view" {
  let source = "# Heading\n\nA paragraph with **bold** text.\n"
  let data = @utf8.encode(source)
  assert_eq(convert(data).bdf, convert(data, views="scroll").bdf)
}

///|
test "Markdown unknown views are rejected" {
  let failed = try {
    ignore(convert(b"# x", views="tiles"))
    false
  } catch {
    MarkdownInvalid(_) => true
    _ => false
  }
  assert_eq(failed, true)
}

///|
test "Markdown definition lists indent their definitions" {
  let source = "Term\n: Definition one\n: Definition two\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut term_x = -1.0
  let mut definition_x = -1.0
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          @render.FillText("Term", x, _, _) => term_x = x
          @render.FillText("Definition one", x, _, _) =>
            definition_x = x
          _ => ()
        }
      }
    }
  }
  assert_true(term_x >= 0.0 && definition_x > term_x)
}

///|
test "Markdown raw HTML data images are embedded" {
  let source = "<img src=\"data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lv0nWQAAAABJRU5ErkJggg==\" width=\"20\" height=\"10\" alt=\"dot\">\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  assert_true(markdown_image_parts(doc).length() >= 1)
  let view = doc.manifest.views[0]
  let mut width = -1.0
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          @render.Image(_, _, _, w, _) => width = w
          _ => ()
        }
      }
    }
  }
  assert_true(width > 0.0 && (width - 20.0).abs() < 1.0)
}

///|
test "Markdown raw HTML anchors become link commands" {
  let source = "<p><a href=\"https://example.com\">LINK</a></p>\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut linked = false
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          @render.Link(_, _, _, _, url) =>
            if url == "https://example.com" {
              linked = true
            }
          _ => ()
        }
      }
    }
  }
  assert_true(linked)
}

///|
test "Markdown heading links target the page" {
  let source = "# Heading\n\n[go](#heading)\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut target = ""
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          @render.Link(_, _, _, _, url) => target = url
          _ => ()
        }
      }
    }
  }
  assert_eq(target, "#page=1")
}

///|
test "Markdown drops relative links without a base URL" {
  let source = "[abs](https://example.com) [rel](page.md) [root](/root) [frag](#x)\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let links : Array[String] = []
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          @render.Link(_, _, _, _, url) => links.push(url)
          _ => ()
        }
      }
    }
  }
  assert_true(links.contains("https://example.com"))
  assert_true(links.contains("/root"))
  assert_true(links.contains("#page=1"))
  assert_true(!links.contains("page.md"))
}

///|
test "Markdown emits heading, paragraph and figure marks" {
  let source = "# Heading\n\nParagraph\n\n![Alt](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lv0nWQAAAABJRU5ErkJggg==)\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut headings = 0
  let mut paragraphs = 0
  let mut figures = 0
  let mut ends = 0
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          Mark(6, _) => headings += 1
          Mark(0, _) => paragraphs += 1
          Mark(10, _) => figures += 1
          Mark(11, _) => ends += 1
          _ => ()
        }
      }
    }
  }
  assert_eq(headings, 1)
  assert_eq(paragraphs >= 1, true)
  assert_eq(figures, 1)
  assert_eq(ends, 1)
}

test "Markdown emits list and table marks" {
  let source = "- one\n- two\n\n| A | B |\n| - | - |\n| 1 | 2 |\n"
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut lists = 0
  let mut items = 0
  let mut tables = 0
  let mut cells = 0
  let mut ends = 0
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          Mark(7, _) => lists += 1
          Mark(8, _) => items += 1
          Mark(9, _) => tables += 1
          Mark(2, _) => cells += 1
          Mark(11, _) => ends += 1
          _ => ()
        }
      }
    }
  }
  assert_eq(lists, 1)
  assert_eq(items, 2)
  assert_eq(tables, 1)
  assert_eq(cells, 4)
  assert_eq(ends >= 2, true)
}

test "Markdown emits line and wrap marks" {
  let mut source = ""
  for _ in 0..<20 {
    source += "word word word word word word word word "
  }
  let result = convert(@utf8.encode(source))
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  let mut lines = 0
  let mut wraps = 0
  for page in view.pages {
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          Mark(1, _) => lines += 1
          Mark(5, _) => wraps += 1
          _ => ()
        }
      }
    }
  }
  assert_eq(lines >= 2, true)
  assert_eq(wraps >= 1, true)
}

test "Markdown pages split long tables and repeat headers" {
  let mut source = "# Table\n\n| H1 | H2 |\n| --- | --- |\n"
  for i in 0..<80 {
    source += "| row" + i.to_string() + " | value" + i.to_string() + " |\n"
  }
  let result = convert(@utf8.encode(source), views="pages")
  assert_eq(result.pages >= 2, true)
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  assert_eq(view.kind, "flow")
  assert_eq(view.pages.length() >= 2, true)
  let page_text = fn(page : @core.Page) -> String raise {
    let mut text = ""
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          FillText(value, _, _, _) => {
            text += value
            text += " "
          }
          _ => ()
        }
      }
    }
    text
  }
  let first = page_text(view.pages[0])
  let second = page_text(view.pages[1])
  assert_eq(first.contains("H1"), true)
  assert_eq(first.contains("row0"), true)
  assert_eq(second.contains("H1"), true)
  assert_eq(second.contains("row"), true)
}

test "Markdown repeats quote bars on every page" {
  let mut source = ""
  for i in 0..<30 {
    let mut line = "> "
    for _ in 0..<80 {
      line += "word "
    }
    line += i.to_string()
    line += "\n"
    source += line
  }
  let result = convert(@utf8.encode(source), views="pages")
  assert_eq(result.pages >= 2, true)
  let doc = @core.open_single(result.bdf)
  let view = doc.manifest.views[0]
  for page in view.pages {
    let mut bars = 0
    for layer in page.layers {
      for command in @render.decode_commands(doc.part(layer.object)) {
        match command {
          FillRect(_, _, 2.0, _) => bars += 1
          _ => ()
        }
      }
    }
    assert_eq(bars >= 1, true)
  }
}

test "Markdown front matter maps Dublin Core terms" {
  let (body, meta) = md_front_matter(
    "---\nauthor:\n  - Alice\n  - name: Bob\ndate: 2026-09-26\ntags: [bdf, markdown]\n---\nbody",
  )
  assert_eq(body, "body")
  let creators = meta.get("creator").unwrap()
  assert_eq(creators.length(), 2)
  assert_eq(creators[0], "Alice")
  assert_eq(creators[1], "Bob")
  assert_eq(meta.get("created").unwrap()[0], "2026-09-26")
  let subjects = meta.get("subject").unwrap()
  assert_eq(subjects.length(), 2)
  assert_eq(subjects[0], "bdf")
  assert_eq(subjects[1], "markdown")
}

///|
fn md_test_glyph(ch : Char) -> @formula.Glyph? {
  if (ch >= 'a' && ch <= 'z') ||
    (ch >= 'A' && ch <= 'Z') ||
    (ch >= '0' && ch <= '9') ||
    ch == '+' ||
    ch == '-' ||
    ch == '=' ||
    ch == '(' ||
    ch == ')' ||
    ch == '[' ||
    ch == ']' ||
    ch == '|' {
    Some({
      advance: 0.625,
      outline: {
        verbs: b"\x00\x01\x01\x01\x04",
        coordinates: [0.0, -0.5, 0.5, -0.5, 0.5, 0.0, 0.0, 0.0],
      },
    })
  } else {
    None
  }
}

///|
fn md_test_ttf(fs_type~ : Int = 0) -> @sfnt.Font raise {
  // Minimal SFNT TTF carrying quadratic glyph 'x' with configurable OS/2.fsType.
  let push_u16 = (buf : Array[Byte], v : Int) => {
    buf.push(((v >> 8) & 0xff).to_byte())
    buf.push((v & 0xff).to_byte())
  }
  let push_u32 = (buf : Array[Byte], v : UInt) => {
    buf.push(((v >> 24) & 0xffU).to_byte())
    buf.push(((v >> 16) & 0xffU).to_byte())
    buf.push(((v >> 8) & 0xffU).to_byte())
    buf.push((v & 0xffU).to_byte())
  }
  let put_u16 = (buf : Array[Byte], off : Int, v : Int) => {
    buf[off] = ((v >> 8) & 0xff).to_byte()
    buf[off + 1] = (v & 0xff).to_byte()
  }
  let put_u32 = (buf : Array[Byte], off : Int, v : UInt) => {
    buf[off] = ((v >> 24) & 0xffU).to_byte()
    buf[off + 1] = ((v >> 16) & 0xffU).to_byte()
    buf[off + 2] = ((v >> 8) & 0xffU).to_byte()
    buf[off + 3] = (v & 0xffU).to_byte()
  }
  let head = Array::make(54, b'\x00')
  put_u16(head, 18, 1000)
  put_u16(head, 50, 1)
  let maxp = Array::make(6, b'\x00')
  put_u32(maxp, 0, 0x00010000U)
  put_u16(maxp, 4, 2)
  let hhea = Array::make(36, b'\x00')
  put_u16(hhea, 4, 800)
  put_u16(hhea, 6, 65536 - 200)
  put_u16(hhea, 34, 2)
  let hmtx : Array[Byte] = []
  push_u16(hmtx, 500)
  push_u16(hmtx, 0)
  push_u16(hmtx, 600)
  push_u16(hmtx, 0)
  let os2 = Array::make(78, b'\x00')
  put_u16(os2, 8, fs_type)
  put_u16(os2, 74, 800)
  put_u16(os2, 76, 200)
  let cmap : Array[Byte] = []
  push_u16(cmap, 0)
  push_u16(cmap, 1)
  push_u16(cmap, 3)
  push_u16(cmap, 10)
  push_u32(cmap, 12U)
  push_u16(cmap, 12)
  push_u16(cmap, 0)
  push_u32(cmap, 28U)
  push_u32(cmap, 0U)
  push_u32(cmap, 1U)
  push_u32(cmap, 'x'.to_int().reinterpret_as_uint())
  push_u32(cmap, 'x'.to_int().reinterpret_as_uint())
  push_u32(cmap, 1U)
  let glyf : Array[Byte] = [
    0, 1, 0, 0, 0, 0, 1, 144, 1, 244, 0, 2, 0, 0, 1, 1, 0, 0, 0, 1, 144, 255, 56,
    0, 0, 0, 0, 1, 244,
  ]
  let loca : Array[Byte] = []
  push_u32(loca, 0U)
  push_u32(loca, 0U)
  push_u32(loca, glyf.length().reinterpret_as_uint())
  let tables : Array[(String, Array[Byte])] = [
    ("OS/2", os2),
    ("cmap", cmap),
    ("glyf", glyf),
    ("head", head),
    ("hhea", hhea),
    ("hmtx", hmtx),
    ("loca", loca),
    ("maxp", maxp),
  ]
  let out : Array[Byte] = [0, 1, 0, 0]
  push_u16(out, tables.length())
  push_u16(out, 0)
  push_u16(out, 0)
  push_u16(out, 0)
  let mut cursor = 12 + tables.length() * 16
  let offsets : Array[Int] = []
  for entry in tables {
    offsets.push(cursor)
    cursor += (entry.1.length() + 3) / 4 * 4
  }
  for i, entry in tables {
    for ch in entry.0 {
      out.push(ch.to_int().to_byte())
    }
    push_u32(out, 0U)
    push_u32(out, offsets[i].reinterpret_as_uint())
    push_u32(out, entry.1.length().reinterpret_as_uint())
  }
  for entry in tables {
    for b in entry.1 {
      out.push(b)
    }
    while out.length() % 4 != 0 {
      out.push(0)
    }
  }
  @sfnt.parse(Bytes::from_array(out))
}

///|
test "Markdown embeds supported math blocks as path-only obj parts when provider given and preserves fallback" {
  let source = "Before\n\n```math\nx^2 + \\frac{1}{2}\n```\n\n```math\n\\unknowncmd{x}\n```\n\nAfter\n"
  let bytes = @utf8.encode(source)

  // Default convert (no formula provider): linear text only, no child UseAt/Use formula objects.
  let plain = convert(bytes, views="both")
  let plain_doc = @core.open_single(plain.bdf)
  for view in plain_doc.manifest.views {
    for page in view.pages {
      for layer in page.layers {
        let res = @core.decode_object_resources(plain_doc.part(layer.object))
        assert_true(res.object.objects.is_empty())
      }
    }
  }
  let plain_text = markdown_text_of_view(plain_doc, plain_doc.manifest.views[0])
  assert_true(plain_text.contains(md_latex_linear("x^2 + \\frac{1}{2}")))
  assert_true(plain_text.contains("x^2+1/2"))

  // With formula_glyph: first block embeds one deduplicated path-only BOBJ across both views;
  // unsupported second block falls back cleanly to linear text.
  let embedded = convert(bytes, views="both", formula_glyph=Some(md_test_glyph))
  let emb_doc = @core.open_single(embedded.bdf)
  let seen_hashes : Map[String, Bool] = Map([])
  for view in emb_doc.manifest.views {
    let mut use_at_count = 0
    for page in view.pages {
      for layer in page.layers {
        let res = @core.decode_object_resources(emb_doc.part(layer.object))
        assert_eq(res.object.objects.length(), 1)
        let child_hash = res.object.objects[0]
        seen_hashes[child_hash] = true
        let child_res = @core.decode_object_resources(emb_doc.part(child_hash))
        assert_true(child_res.fonts.is_empty())
        assert_true(child_res.object.images.is_empty())
        assert_true(child_res.paths.length() >= 3)
        let cmds = @render.decode_commands(emb_doc.part(layer.object))
        for cmd in cmds {
          if cmd is @render.UseAt(used_hash, _, _) && used_hash == child_hash {
            use_at_count += 1
          }
        }
        assert_true(
          cmds.any(c => c is @render.Mark(10, "x^2+1/2")),
          msg="expected searchable alt text Mark(10, ...) around formula object",
        )
        let extracted = @render.extract_text_with_budget(
          res,
          fn(_) { None },
          @render.TextExtractionBudget::new(),
        )
        assert_true(
          extracted.nodes.any(n => n.kind == "figure" && n.alt == Some("x^2+1/2")),
        )
      }
    }
    assert_eq(use_at_count, 1)
  }
  assert_eq(seen_hashes.length(), 1)
  let emb_text = markdown_text_of_view(emb_doc, emb_doc.manifest.views[0])
  assert_true(emb_text.contains("Before"))
  assert_true(emb_text.contains("unknowncmd"))
  assert_true(emb_text.contains("After"))

  // Embeddable TrueType @sfnt.Font embeds path-only quadratic BOBJ via UseAt.
  let font_math = convert(
    @utf8.encode("```math\nx\n```\n"),
    views="scroll",
    formula_font=Some(md_test_ttf()),
  )
  let font_doc = @core.open_single(font_math.bdf)
  let font_layer = font_doc.manifest.views[0].pages[0].layers[0].object
  let font_res = @core.decode_object_resources(font_doc.part(font_layer))
  assert_eq(font_res.object.objects.length(), 1)
  let child_hash = font_res.object.objects[0]
  let child_res = @core.decode_object_resources(font_doc.part(child_hash))
  assert_true(
    child_res.paths.any(entry => {
      entry is @core.Inline(p) && p.verbs.to_array().contains(b'\x02')
    }),
    msg="expected quadratic Bezier outline inside Markdown formula object",
  )
  assert_true(
    @render.decode_commands(font_doc.part(font_layer)).any(cmd => {
      cmd is @render.UseAt(used_hash, _, _) && used_hash == child_hash
    }),
  )

  // Restricted OS/2 font falls back cleanly without embedding restricted outlines.
  let restricted = convert(
    bytes,
    views="scroll",
    formula_font=Some(md_test_ttf(fs_type=0x0002)),
  )
  let rest_doc = @core.open_single(restricted.bdf)
  let layer_hash = rest_doc.manifest.views[0].pages[0].layers[0].object
  assert_true(
    @core.decode_object_resources(rest_doc.part(layer_hash)).object.objects.is_empty(),
  )
}
