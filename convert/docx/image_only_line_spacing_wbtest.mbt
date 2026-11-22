///|
test "physical DOCX places image-only exact and minimum lines at the slot bottom" {
  for (rule, spacing, height, expected_y, following_y) in [
    ("exact", 640, 12, 92.0, 114.0),
    ("exact", 620, 25, 78.0, 113.0),
    ("atLeast", 660, 15, 90.0, 115.0),
    ("atLeast", 200, 15, 72.0, 97.0),
    ("auto", 240, 20, 72.0, 102.0),
    ("exact", 600, 30, 72.0, 112.0),
    ("exact", 400, 30, 72.0, 102.0),
  ] {
    let data = docx_test_inline_raster_fixture(rule, spacing, height, only_image=true)
    let pages = convert(data, views="pages")
    let both = convert(data)
    let scroll = convert(data, views="scroll")
    let body = docx_test_page_commands(pages, "pages", 0, "body")
    let p = docx_test_inline_raster_geometry(body)
    assert_eq(p, (-1.0, -1.0, following_y, 72.0, expected_y, height.to_double(), 1))
    assert_eq(docx_test_commands_text(body), "Following")
    assert_eq(docx_test_image_only_body(both, "pages"), docx_test_image_only_body(pages, "pages"))
    assert_eq(docx_test_image_only_body(both, "scroll"), docx_test_image_only_body(scroll, "scroll"))
    assert_eq(pages.warnings, both.warnings)
    assert_eq(pages.warnings, scroll.warnings)
  }
}

///|
fn docx_test_image_only_body(result : DocxResult, view_id : String) -> Bytes raise {
  let split = @core.single_to_split(result.bdf)
  let manifest = @core.parse_manifest(@utf8.decode(split.manifest))
  for view in manifest.views {
    if view.id == view_id {
      for layer in view.pages[0].layers {
        if layer.role == "body" {
          return @core.open_single(result.bdf).part(layer.object)
        }
      }
    }
  }
  fail("expected body in " + view_id)
}

///|
test "image-only line leaves grid, decoration, anchor, fit and unsafe PNG on the legacy placement" {
  let gridded = DOCX_TEST_SECTION.replace(
    old="</w:sectPr>",
    new="<w:docGrid w:type=\"lines\" w:linePitch=\"400\"/></w:sectPr>",
  )
  let p = docx_test_inline_raster_markup(36)
  let fitted = p.replace(old="457200", new="8000000")
  let anchor = docx_test_float("simplePos=\"0\"", docx_test_float_in_column(), "<wp:wrapNone/>",
    "cx=\"457200\" cy=\"457200\"")
  let cases = [
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true, section=gridded),
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true,
      decoration="<pic:spPr><a:ln w=\"127000\"/></pic:spPr>"),
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true, valid_image=false),
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true,
      raster=Some(@base64.decode(
        "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAAC0lEQVRhYmNkZWZnaGlqa8n5gDEAAAAASUVORK5CYII="[:],
      ))),
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true, multiple=true),
    docx_test_inline_raster_fixture("exact", 960, 36, only_image=true,
      raster=Some(docx_test_image_only_png(512, 257))),
    docx_test_docx(
      "<w:p><w:pPr><w:spacing w:line=\"960\" w:lineRule=\"exact\"/></w:pPr>" +
      anchor + "</w:p>", DOCX_TEST_SECTION, [
        ("word/_rels/document.xml.rels", @utf8.encode(docx_test_float_rels())),
        ("word/media/float.png", docx_test_image_only_png(1, 1)),
      ],
    ),
    docx_test_docx(
      "<w:p><w:pPr><w:spacing w:line=\"960\" w:lineRule=\"exact\"/></w:pPr>" +
      fitted + "</w:p>", DOCX_TEST_SECTION, [
        ("word/_rels/document.xml.rels", @utf8.encode(docx_test_float_rels())),
        ("word/media/float.png", docx_test_image_only_png(1, 1)),
      ],
    ),
  ]
  for input in cases {
    let (_, _, _, _, iy, _, count) = docx_test_inline_raster_geometry(
      docx_test_page_commands(convert(input, views="pages"), "pages", 0, "body"),
    )
    assert_true(count >= 1)
    assert_eq(iy, 72.0)
  }
}

///|
fn docx_test_image_only_png(width : Int, height : Int) -> Bytes {
  let h = @buffer.Buffer()
  h.write_uint_be(width.to_uint())
  h.write_uint_be(height.to_uint())
  h.write_bytes(b"\x08\x02\x00\x00\x00")
  let payload = @zlib.compress(Bytes::make((width * 3 + 1) * height, b'\x00'), level=6)
  let b = @buffer.Buffer()
  b.write_bytes(b"\x89PNG\r\n\x1a\n")
  for (kind, data) in [(b"IHDR", h.to_bytes()), (b"IDAT", payload), (b"IEND", b"")] {
    b.write_uint_be(data.length().to_uint())
    b.write_bytes(kind)
    b.write_bytes(data)
    b.write_uint_be(docx_png_crc((kind + data)[:]))
  }
  b.to_bytes()
}

///|
fn docx_test_image_only_profile_paragraph(id : String, mixed : Bool) -> String {
  let img = docx_test_inline_raster_markup(36).replace(old="rIdImg", new=id)
  "<w:p><w:pPr><w:spacing w:line=\"960\" w:lineRule=\"exact\" w:before=\"0\" w:after=\"0\"/>" +
  "</w:pPr>" +
  (if mixed { "<w:r><w:t xml:space=\"preserve\">Before </w:t></w:r>" } else { "" }) +
  img +
  (if mixed { "<w:r><w:t xml:space=\"preserve\"> after</w:t></w:r>" } else { "" }) +
  "</w:p>"
}

///|
fn docx_test_profile_image_y(data : Bytes) -> Array[Double] raise {
  let ys = []
  for command in docx_test_page_commands(convert(data, views="pages"), "pages", 0, "body") {
    if command is @render.Image(_, _, y, _, _) { ys.push(y) }
  }
  ys
}

///|
test "mixed and image-only resolve the same PNG independently in both orders" {
  let png = docx_test_image_only_png(384, 256)
  assert_false(docx_inline_png_eligible(png))
  assert_true(docx_inline_png_eligible(png,
    max_encoded=DOCX_IMAGE_ONLY_PNG_MAX_ENCODED,
    max_decoded=DOCX_IMAGE_ONLY_PNG_MAX_DECODED,
  ))
  let only = docx_test_image_only_profile_paragraph("rIdImg", false)
  let mixed = docx_test_image_only_profile_paragraph("rIdImg", true)
  for (text, ys) in [(only + mixed, [84.0, 120.0]), (mixed + only, [72.0, 132.0])] {
    let input = docx_test_docx(text, DOCX_TEST_SECTION, [
      ("word/_rels/document.xml.rels", @utf8.encode(docx_test_float_rels())),
      ("word/media/float.png", png),
    ])
    assert_eq(docx_test_profile_image_y(input), ys)
  }
}

///|
test "distinct image-only admission is capped without starving mixed or cached images" {
  let section = DOCX_TEST_SECTION.replace(old="15840", new="31680")
  let rels = StringBuilder()
  rels.write_string("<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">")
  let body = StringBuilder()
  let parts = []
  let png = docx_test_image_only_png(1, 1)
  let ys = []
  for i in 0..<17 {
    let id = "rIdPic" + i.to_string()
    let filename = id + ".png"
    rels.write_string("<Relationship Id=\"" + id +
      "\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/image\" Target=\"media/" + filename + "\"/>")
    parts.push(("word/media/" + filename, png))
    body.write_string(docx_test_image_only_profile_paragraph(id, false))
    ys.push(72.0 + i.to_double() * 48.0 + (if i < 16 { 12.0 } else { 0.0 }))
  }
  rels.write_string("</Relationships>")
  parts.push(("word/_rels/document.xml.rels", @utf8.encode(rels.to_string())))
  body.write_string(docx_test_image_only_profile_paragraph("rIdPic0", false))
  ys.push(72.0 + 17.0 * 48.0 + 12.0)
  body.write_string(docx_test_image_only_profile_paragraph("rIdPic16", true))
  ys.push(72.0 + 18.0 * 48.0 + 9.5)
  assert_eq(docx_test_profile_image_y(docx_test_docx(body.to_string(), section, parts)), ys)
}
