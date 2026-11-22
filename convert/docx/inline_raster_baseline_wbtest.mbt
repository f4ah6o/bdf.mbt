///|
fn docx_test_inline_raster_markup(height : Int, effect~ : Bool = false, decoration~ : String = "") -> String {
  "<w:r><w:drawing><wp:inline>" +
  "<wp:extent cx=\"457200\" cy=\"" + (height * 12700).to_string() + "\"/>" +
  (if effect { "<wp:effectExtent l=\"0\" t=\"12700\" r=\"0\" b=\"0\"/>" } else { "" }) +
  "<a:graphic><a:graphicData><pic:pic><pic:blipFill><a:blip r:embed=\"rIdImg\"/>" +
  "</pic:blipFill>" + decoration + "</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>"
}

///|
fn docx_test_inline_raster_fixture(
  rule : String,
  spacing : Int,
  h : Int,
  only_image~ : Bool = false,
  effect~ : Bool = false,
  multiple~ : Bool = false,
  valid_image~ : Bool = true,
  section~ : String = DOCX_TEST_SECTION,
  prefix~ : String = "",
  justified~ : Bool = false,
  decoration~ : String = "",
  raster~ : Bytes? = None,
  extension~ : String = "png",
) -> Bytes raise {
  let picture = docx_test_inline_raster_markup(h, effect~, decoration~)
  let before = if only_image { "" } else { "<w:r><w:t xml:space=\"preserve\">Before </w:t></w:r>" }
  let after = if only_image { "" } else { "<w:r><w:t xml:space=\"preserve\"> after</w:t></w:r>" }
  let blocks = prefix + "<w:p><w:pPr><w:spacing w:lineRule=\"" + rule +
    "\" w:line=\"" + spacing.to_string() + "\"/>" +
    (if justified { "<w:jc w:val=\"both\"/>" } else { "" }) +
    "</w:pPr>" + before + picture +
    (if multiple { picture } else { "" }) + after + "</w:p><w:p><w:r><w:t>Following</w:t></w:r></w:p>"
  let image = if raster is Some(bytes) {
    bytes
  } else if valid_image {
    @base64.decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4ryAAAANRATBQ0IpfAAAAAElFTkSuQmCC"[:])
  } else {
    b"not-a-real-png"
  }
  docx_test_docx(blocks, section, [
    ("word/_rels/document.xml.rels", @utf8.encode(docx_test_float_rels().replace(old="float.png", new="float." + extension))),
    ("word/media/float." + extension, image),
  ])
}

///|
fn docx_test_inline_raster_geometry(
  commands : Array[@render.Command],
) -> (Double, Double, Double, Double, Double, Double, Int) {
  let mut before = -1.0
  let mut after = -1.0
  let mut following = -1.0
  let mut ix = -1.0
  let mut iy = -1.0
  let mut ih = 0.0
  let mut count = 0
  for command in commands {
    match command {
      @render.FillText("Before ", _, y, _) => before = y
      @render.FillText(" after", _, y, _) => after = y
      @render.FillText("Following", _, y, _) => following = y
      @render.Image(_, x, y, _, h) => {
        if count == 0 {
          ix = x
          iy = y
          ih = h
        }
        count += 1
      }
      _ => ()
    }
  }
  (before, after, following, ix, iy, ih, count)
}

///|
test "physical DOCX aligns mixed inline raster under auto, exact and atLeast" {
  for (rule, spacing, h, expected_top) in [
    ("auto", 240, 36, 72.0),
    ("exact", 960, 36, 81.5),
    ("atLeast", 960, 36, 81.5),
    ("atLeast", 960, 45, 72.5),
  ] {
    let data = docx_test_inline_raster_fixture(rule, spacing, h)
    let both = convert(data)
    let pages = convert(data, views="pages")
    let scroll = convert(data, views="scroll")
    let page_commands = docx_test_page_commands(both, "pages", 0, "body")
    let result = docx_test_inline_raster_geometry(page_commands)
    let (before, after, following, ix, iy, ih, count) = result
    assert_eq(
      docx_test_inline_raster_geometry(docx_test_page_commands(pages, "pages", 0, "body")),
      result,
    )
    assert_eq(
      docx_test_inline_raster_geometry(docx_test_page_commands(both, "scroll", 0, "body")),
      docx_test_inline_raster_geometry(docx_test_page_commands(scroll, "scroll", 0, "body")),
    )
    assert_eq(both.warnings, pages.warnings)
    assert_eq(both.warnings, scroll.warnings)
    assert_eq(count, 1)
    assert_eq(before, after)
    assert_eq(before, iy + ih)
    assert_eq(ix, 107.5)
    assert_eq(iy, expected_top)
    assert_eq(ih, h.to_double())
    assert_true(following > before + 2.5)
    assert_true(docx_test_commands_text(page_commands).contains("Before  afterFollowing"))
  }
}

///|
test "physical DOCX keeps legacy layout for overflow, effect, multiple and mislabeled image" {
  let negatives : Array[(Bytes, Double, Double, Int)] = [
    (docx_test_inline_raster_fixture("exact", 500, 36), 82.0, 72.0, 1),
    (docx_test_inline_raster_fixture("auto", 240, 36, effect=true), 82.0, 73.0, 1),
    (docx_test_inline_raster_fixture("auto", 240, 36, multiple=true), 82.0, 72.0, 2),
    (docx_test_inline_raster_fixture("auto", 240, 36, valid_image=false), 82.0, 72.0, 1),
    (docx_test_inline_raster_fixture("exact", 720, 36, only_image=true), -1.0, 72.0, 1),
  ]
  for (data, text_y, image_y, count) in negatives {
    let result = convert(data, views="pages")
    let (before, _, _, _, iy, _, actual_count) = docx_test_inline_raster_geometry(
      docx_test_page_commands(result, "pages", 0, "body"),
    )
    assert_eq(before, text_y)
    assert_eq(iy, image_y)
    assert_eq(actual_count, count)
  }
}

///|
test "physical DOCX keeps a mixed image line together when its descent reaches the page edge" {
  let section = "<w:sectPr><w:pgSz w:w=\"7000\" w:h=\"3000\"/>" +
    "<w:pgMar w:top=\"240\" w:bottom=\"240\" w:left=\"240\" w:right=\"240\"/>" +
    "</w:sectPr>"
  let prefix = "<w:p><w:pPr><w:spacing w:line=\"1800\" w:lineRule=\"exact\"/></w:pPr>" +
    "<w:r><w:t>Lead</w:t></w:r></w:p>"
  let data = docx_test_inline_raster_fixture("auto", 240, 36, section~, prefix~)
  for views in ["pages", "both"] {
    let result = convert(data, views~)
    let first = docx_test_page_commands(result, "pages", 0, "body")
    let second = docx_test_page_commands(result, "pages", 1, "body")
    let (first_before, _, _, _, _, _, first_images) = docx_test_inline_raster_geometry(first)
    assert_eq(first_before, -1.0)
    assert_eq(first_images, 0)
    assert_eq(docx_test_commands_text(first), "Lead")
    let (before, after, following, _, iy, ih, count) = docx_test_inline_raster_geometry(second)
    assert_eq(count, 1)
    assert_eq(iy, 12.0)
    assert_eq(before, iy + ih)
    assert_eq(after, before)
    assert_true(following > before + 2.5)
    let picked = convert(data, views~, pages="2")
    assert_eq(
      docx_test_inline_raster_geometry(docx_test_page_commands(picked, "pages", 0, "body")),
      docx_test_inline_raster_geometry(second),
    )
    assert_eq(picked.warnings, result.warnings)
  }
}

///|
test "physical DOCX supports the unexpanded last line of a justified paragraph" {
  let data = docx_test_inline_raster_fixture("auto", 259, 48, justified=true)
  let (before, after, following, x, y, h, count) = docx_test_inline_raster_geometry(
    docx_test_page_commands(convert(data, views="pages"), "pages", 0, "body"),
  )
  assert_eq(count, 1)
  assert_eq(before, after)
  assert_eq(before, y + h)
  assert_eq(x, 107.5)
  assert_true(following > before + 2.5)
}

///|
test "physical DOCX keeps incomplete PNG and all JPEG on the legacy path" {
  let truncated = b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01"
  let fake_jpeg = b"\xff\xd8\xff" + Bytes::make(40, b'\x00')
  // Small baseline sequential JPEG from the independent regression fixture.
  let jpeg64 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIs" +
    "IxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIy" +
    "MjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAADAAQDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAA" +
    "AAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAk" +
    "M2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKT" +
    "lJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QA" +
    "HwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdh" +
    "cRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hp" +
    "anN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk" +
    "5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDz6iiivKPsT//Z"
  let jpeg = @base64.decode(jpeg64[:])
  for (raster, extension, expected) in [
    (truncated, "png", 82.0),
    (fake_jpeg, "jpeg", 82.0),
    (jpeg[:jpeg.length() - 2].to_owned(), "jpeg", 82.0),
    (jpeg, "jpeg", 82.0),
  ] {
    let data = docx_test_inline_raster_fixture("auto", 240, 36, raster=Some(raster), extension~)
    let (before, after, _, _, iy, h, count) = docx_test_inline_raster_geometry(
      docx_test_page_commands(convert(data, views="pages"), "pages", 0, "body"),
    )
    assert_eq(before, expected)
    assert_eq(after, expected)
    assert_eq(iy, 72.0)
    assert_eq(h, 36.0)
    assert_eq(count, 1)
  }
}

///|
test "physical DOCX aligns an explicit no-op noFill but keeps picture outlines and effects on legacy path" {
  for (properties, expected) in [
    ("<a:ln><a:noFill/></a:ln>", 108.0),
    ("<a:ln w=\"127000\"><a:noFill/></a:ln>", 82.0),
    ("<a:ln w=\"127000\"><a:solidFill><a:srgbClr val=\"FF0000\"/></a:solidFill></a:ln>", 82.0),
    ("<a:ln><a:solidFill><a:srgbClr val=\"FF0000\"/></a:solidFill></a:ln>", 82.0),
    ("<a:effectLst><a:glow rad=\"127000\"/></a:effectLst>", 82.0),
  ] {
    let data = docx_test_inline_raster_fixture("auto", 240, 36,
      decoration="<pic:spPr>" + properties + "</pic:spPr>",
    )
    let (before, after, _, _, iy, h, count) = docx_test_inline_raster_geometry(
      docx_test_page_commands(convert(data, views="pages"), "pages", 0, "body"),
    )
    assert_eq(before, expected)
    assert_eq(after, expected)
    assert_eq(iy, 72.0)
    assert_eq(h, 36.0)
    assert_eq(count, 1)
  }
}

///|
test "physical DOCX corrupt PNG payload and checksums must not move the mixed line to the next page" {
  let section = "<w:sectPr><w:pgSz w:w=\"7000\" w:h=\"3000\"/>" +
    "<w:pgMar w:top=\"240\" w:bottom=\"240\" w:left=\"240\" w:right=\"240\"/>" +
    "</w:sectPr>"
  let prefix = "<w:p><w:pPr><w:spacing w:line=\"1800\" w:lineRule=\"exact\"/></w:pPr>" +
    "<w:r><w:t>Lead</w:t></w:r></w:p>"
  let unsupported = [
    // Exact independent R2 HOLD image (gray+alpha). The next entry is its
    // valid-CRC variant in the admitted RGB class, so the zlib path must reject.
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVRhYmNkZWZnaGlqa8n5gDEAAAAASUVORK5CYII=",
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAAC0lEQVRhYmNkZWZnaGlqa8n5gDEAAAAASUVORK5CYII=",
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAAC0lEQVR4nGNgwA8AACAAATRbo2EAAAAASUVORK5CYII=",
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP9ryAAAANlATVJT3bTAAAAAElFTkSuQmCC",
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4ryAAAANRATEn17rJAAAAAElFTkSuQmCC",
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4ryAAAANRATBQ0IpfAAAAAElFTkSuQmCD",
    "iVBORw0KGgoAAAANSUhEUgAABAEAAAABCAIAAAAgriBcAAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC",
    "iVBORw0KGgoAAAANSUhEUgAABAAAAAQACAIAAADwf7zUAAAADElEQVR4nGNgYGAAAAAEAAH2FzhVAAAAAElFTkSuQmCC",
  ]
  for image in unsupported {
    let raster = @base64.decode(image[:])
    let data = docx_test_inline_raster_fixture("auto", 240, 36, raster=Some(raster), section~, prefix~)
    let result = convert(data, views="pages")
    let first = docx_test_page_commands(result, "pages", 0, "body")
    let second = docx_test_page_commands(result, "pages", 1, "body")
    assert_eq(docx_test_inline_raster_geometry(first), (112.0, 112.0, -1.0, 47.5, 102.0, 36.0, 1))
    assert_eq(docx_test_commands_text(first), "LeadBefore  after")
    assert_eq(docx_test_commands_text(second), "Following")
  }
}
