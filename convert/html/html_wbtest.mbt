///|
fn html_test_fixture(text : String) -> Bytes {
  @gzip.decompress(@base64.decode(text[:], ignore_whitespace=true)[:]) catch {
    _ => b""
  }
}

///|
test "HTML article becomes reader pages" {
  let data = html_test_fixture(html_article_fixture)
  assert_eq(detect(data), true)
  let result = convert(data)
  assert_eq(result.pages > 0, true)
  let doc = @core.open_single(result.bdf)
  let index = @core.decode_text_index(
    doc.part(doc.manifest.views[0].text_index.unwrap()),
  )
  let mut text = ""
  for run in index {
    text += run.text
  }
  for want in ["How Canvas Documents Load Quickly", "Canvas", "Subscribe"] {
    assert_eq(text.contains(want), true)
  }
}

///|
test "HTML references decode only once" {
  assert_eq(html_entity("&amp;&lt;&gt;&quot;&#39;&apos;&nbsp;"), "&<>\"'' ")
  assert_eq(
    html_entity("&amp;lt; &amp;amp; &amp;#39; &unknown; &#65;"),
    "&lt; &amp; &#39; &unknown; &#65;",
  )
  assert_eq(html_entity("日本語😀&amp;lt;&&lt;"), "日本語😀&lt;&<")
  assert_eq(html_entity("&amp;&amp; &lt;&lt; &amp"), "&& << &amp")
  assert_eq(html_clean("&amp;lt;", false), "&lt;")
  assert_eq(html_run_clean("&amp;lt;", false), "&lt;")
  assert_eq(html_run_clean("&amp;lt;", true), "&lt;")
  assert_eq(html_attr("img alt=\"&amp;lt;\"", "alt"), "&lt;")
  let (title, blocks, _) = html_blocks(
    "<title>&amp;lt;</title><p>&amp;lt;</p><img alt=\"&amp;lt;\">",
    "",
    [],
  )
  assert_eq(title, "&lt;")
  let texts = blocks.map(fn(block) {
    match block {
      @reader.Paragraph(runs, _) => @reader.runs_text(runs)
      _ => "unexpected"
    }
  })
  assert_eq(texts, ["&lt;", "&lt;"])
}

///|
test "HTML escaped references survive conversion text index" {
  let result = convert(
    b"<html><body><p>&amp;lt; &amp;#39; &unknown;</p><img alt='&amp;gt;'></body></html>",
  )
  let document = @core.open_single(result.bdf)
  let index = @core.decode_text_index(
    document.part(document.manifest.views[0].text_index.unwrap()),
  )
  let text = index.map(fn(run) { run.text }).join("")
  assert_eq(text.contains("&lt; &#39; &unknown;"), true)
  assert_eq(text.contains("&gt;"), true)
}
