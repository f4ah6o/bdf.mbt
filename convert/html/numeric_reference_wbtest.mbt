///|
test "numeric references decimal hex optional terminator and single pass" {
  assert_eq(html_entity("&#65;&#x42;&#X43;"), "ABC")
  assert_eq(html_entity("&#65 &#x42Z &#67=1 &#68"), "A BZ C=1 D")
  assert_eq(html_entity("&#38;#65; &amp;#65; &#x26;lt;"), "&#65; &#65; &lt;")
  assert_eq(
    html_entity("&#;&#x;&#X;&#xg; &#-1; &#+65; &# 65;"),
    "&#;&#x;&#X;&#xg; &#-1; &#+65; &# 65;",
  )
  assert_eq(html_entity("&# &#x &"), "&# &#x &")
  assert_eq(html_entity("&#00065;"), "A")
  assert_eq(html_entity("&#x1f600;日本語&#128512;"), "😀日本語😀")
}

///|
test "numeric references Unicode boundaries and huge values" {
  assert_eq(html_entity("&#0;&#xD800;&#xDFFF;&#x110000;"), "����")
  assert_eq(html_entity("&#0 &#xD800 &#x110000"), "� � �")
  assert_eq(
    html_entity("&#xD7FF;&#xE000;&#x10FFFF;"),
    "\u{D7FF}\u{E000}\u{10FFFF}",
  )
  assert_eq(html_entity("&#13;&#10;&#9;"), "\r\n\t")
  assert_eq(html_entity("&#xFFFF;&#xFDD0;"), "\u{FFFF}\u{FDD0}")
  assert_eq(html_entity("&#" + "9".repeat(10000) + ";tail"), "�tail")
  assert_eq(html_entity("&#x" + "F".repeat(10000) + "Z"), "�Z")
  assert_eq(html_entity("&#" + "0".repeat(10000) + "65;"), "A")
}

///|
test "numeric references Windows 1252 remapping" {
  let expected = "€\u{81}‚ƒ„…†‡ˆ‰Š‹Œ\u{8D}Ž\u{8F}\u{90}‘’“”•–—˜™š›œ\u{9D}žŸ"
  let input = StringBuilder()
  for value in 128..<160 {
    input.write_string("&#\{value};")
  }
  assert_eq(html_entity(input.to_string()), expected)
  assert_eq(html_entity("&#127;&#160;"), "\u{7F}\u{A0}")
}

///|
test "numeric references reach title body pre and image alt once" {
  let (title, blocks, _) = html_blocks(
    "<title>&#65;&#x42;</title><p>&#67; &#38;#68;</p><img alt='&#69; &#38;#70;'>",
    "",
    [],
  )
  assert_eq(title, "AB")
  let texts = blocks.map(fn(block) {
    match block {
      @reader.Paragraph(runs, _) => @reader.runs_text(runs)
      _ => "unexpected"
    }
  })
  assert_eq(texts, ["C &#68;", "E &#70;"])
  assert_eq(html_run_clean("&#x1F600; &#38;#65;", true), "😀 &#65;")
  let result = convert(
    b"<p>&#65; &#x42; &#38;#67;</p><img alt='&#68;'>",
    extract="none",
  )
  let document = @core.open_single(result.bdf)
  let index = @core.decode_text_index(
    document.part(document.manifest.views[0].text_index.unwrap()),
  )
  let text = index.map(fn(run) { run.text }).join("")
  assert_true(text.contains("A B &#67;"))
  assert_true(text.contains("D"))
}
