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
  for want in ["How Canvas Documents Load Quickly", "Canvas"] {
    assert_eq(text.contains(want), true)
  }
}

///|
test "article modes preserve short notes and explicit whole-document requests" {
  let data = html_test_fixture(html_article_fixture)
  let source = @utf8.decode_lossy(data[:])
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains("How Canvas Documents Load Quickly"))
  assert_false(selected.contains("Advertisement"))
  assert_false(selected.contains("Privacy"))
  let (whole, extracted) = article_source(source, "none")
  assert_eq(whole, source)
  assert_false(extracted)
  let short = "<html><body><nav>Home</nav><p>Hello.</p></body></html>"
  assert_eq(article_source(short, "auto"), (short, false))
  let forced = convert(@utf8.encode(short), extract="article")
  assert_true(
    forced.warnings.contains(
      "HTML: no article found; the whole document is kept",
    ),
  )
  let rejected = try {
    ignore(convert(b"<p>x", extract="bogus"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
}

///|
test "article selection handles quoted delimiters raw text unicode and noise" {
  let prose = "日本語の長い文章。".repeat(30)
  let source = "<html><head><title>Original</title><script>let x = '<article>fake</article>';</script></head><body class='page'><nav>Menu</nav><article data-x='a > b'><h1>Title</h1><p>" +
    prose +
    "</p><aside>Advertisement</aside><p>End.</p></article><footer>Privacy</footer></body></html>"
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains(prose))
  assert_true(selected.contains("Original"))
  assert_true(selected.contains("class='page'"))
  assert_false(selected.contains("Advertisement"))
  assert_false(selected.contains("Privacy"))
  assert_true(selected.contains("End."))
}

///|
test "article selection rejects navigation pages and excessive nesting" {
  let links = "<a href='/'>navigation link words repeated many times</a>".repeat(
    20,
  )
  let source = "<body><main><p>" + links + "</p></main></body>"
  assert_eq(article_source(source, "auto"), (source, false))
  let deep = "<div>".repeat(520) +
    "<article><p>" +
    "Long text. ".repeat(40) +
    "</p></article>" +
    "</div>".repeat(520)
  assert_eq(article_source(deep, "auto"), (deep, false))
}

///|
test "article subsection score keeps introduction and later sections" {
  let source = "<body><article><h1>Title</h1><p>Introduction</p><section>" +
    ("<p>" + "Long content. ".repeat(30) + "</p>").repeat(12) +
    "</section><p>Conclusion</p></article></body>"
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains("Introduction"))
  assert_true(selected.contains("Conclusion"))
}

///|
test "source spans preserve non-BMP text and omitted paragraph ends" {
  let source = "<body><aside>discard</aside><article><p>" +
    "😀日本語".repeat(50) +
    "<p>Second paragraph</article><footer>discard</footer></body>"
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains("😀日本語".repeat(50)))
  assert_true(selected.contains("Second paragraph"))
  assert_false(selected.contains("discard"))
}

///|
test "raw-text fake article and comment cannot win selection" {
  let source = "<body><script><article><p>" +
    "Fake text. ".repeat(100) +
    "</p></article></script><!-- <article>" +
    "Comment. ".repeat(100) +
    "</article> --><article><p>" +
    "Real text. ".repeat(30) +
    "</p></article></body>"
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_false(selected.contains("Fake text"))
  assert_false(selected.contains("Comment."))
  assert_true(selected.contains("Real text"))
}

///|
test "ambiguous sibling sections keep all substantial prose" {
  let section = "<section><p>" +
    "Substantial section prose. ".repeat(20) +
    "</p></section>"
  let source = "<body><div>" + section.repeat(4) + "</div></body>"
  let (selected, _) = article_source(source, "auto")
  assert_eq(
    selected.split("Substantial section prose.").length(),
    source.split("Substantial section prose.").length(),
  )
}

///|
test "negative hints use words and invisible articles cannot win" {
  let prose = "Important text. ".repeat(30)
  let source = "<body><article style='display: none'><p>" +
    "Hidden text. ".repeat(100) +
    "</p></article><article class='naval-history commentary'><p>" +
    prose +
    "</p></article></body>"
  let (selected, extracted) = article_source(source, "auto")
  assert_true(extracted)
  assert_true(selected.contains(prose))
  assert_false(selected.contains("Hidden text"))
}

///|
test "review div article retains introduction and conclusion" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  let source = "<html><body><nav>Menu</nav><div class='content'><h1>Heading</h1><p>Introduction</p><div>" +
    ("<p>" + prose + "</p>").repeat(12) +
    "</div><p>Conclusion</p></div></body></html>"
  let (selected, _) = article_source(source, "auto")
  assert_true(selected.contains("Introduction"))
  assert_true(selected.contains("Conclusion"))
}

///|
test "review hidden candidate cannot discard visible article" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  let source = "<html><body><article hidden><p>HIDDEN" +
    prose +
    "</p></article><main><h1>VisibleHeading</h1><p>" +
    prose +
    "</p></main></body></html>"
  let (selected, _) = article_source(source, "auto")
  assert_true(selected.contains("VisibleHeading"))
}

///|
test "review stylesheet string fake article cannot win" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  let source = "<html><head><style>.x {content:'<article><p>" +
    prose +
    "</p></article>';}</style></head><body><article><p>VISIBLE" +
    prose +
    "</p></article></body></html>"
  let (selected, _) = article_source(source, "auto")
  assert_true(selected.contains("VISIBLE"))
}

///|
test "boolean hidden detection ignores quoted values" {
  assert_false(article_has_attribute("article title='hidden'", "hidden"))
  assert_true(article_has_attribute("article hidden", "hidden"))
  assert_true(
    article_has_attribute("article hidden=until-found class='x'", "hidden"),
  )
  assert_false(article_has_attribute("article data-hidden=true", "hidden"))
}

///|
test "review unquoted content boundary retains whole article" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  let source = "<html><body><nav>Menu</nav><div class=content><h1>Heading</h1><p>Introduction</p><div>" +
    ("<p>" + prose + "</p>").repeat(12) +
    "</div><p>Conclusion</p></div></body></html>"
  let (selected, _) = article_source(source, "auto")
  assert_true(selected.contains("Introduction"))
  assert_true(selected.contains("Conclusion"))
}

///|
test "review unquoted hidden cannot discard visible article" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  let source = "<html><body><article aria-hidden=true><p>HIDDEN" +
    prose +
    "</p></article><main><h1>VisibleHeading</h1><p>" +
    prose +
    "</p></main></body></html>"
  let (selected, _) = article_source(source, "auto")
  assert_true(selected.contains("VisibleHeading"))
}

///|
test "article attributes parse quoted unquoted boolean and first duplicates" {
  for
    attrs in [
      "article class=content", "article CLASS='content'", "article class=\"content\"",
      "article\nclass\n=\ncontent",
    ] {
    assert_eq(article_attr(attrs, "class"), "content")
  }
  assert_eq(
    article_attr("article title=\"example class='content'\"", "class"),
    "",
  )
  assert_false(article_has_attribute("article title='hidden'", "hidden"))
  assert_eq(article_attr("article class=real class='fake'", "class"), "real")
  assert_eq(article_attr("article aria-hidden=true", "aria-hidden"), "true")
  assert_eq(article_attr("article data-url=/abc/", "data-url"), "/abc/")
  assert_eq(article_attribute("article hidden", "hidden"), Some(""))
}

///|
test "review whitespace separated class boundary retains prose" {
  let prose = "This is important article text with enough letters. ".repeat(10)
  for gap in ["\t", "\n", "\r", "\u{000C}"] {
    let source = "<html><body><nav>Menu</nav><div class='layout" +
      gap +
      "content'><h1>Heading</h1><p>Introduction</p><div>" +
      ("<p>" + prose + "</p>").repeat(12) +
      "</div><p>Conclusion</p></div></body></html>"
    let (selected, _) = article_source(source, "auto")
    assert_true(selected.contains("Introduction"))
    assert_true(selected.contains("Conclusion"))
  }
}

///|
test "review scanner false attribute and empty duplicate" {
  assert_eq(
    article_attr(
      "div title=\"aria-hidden='true' class='ads' style='display:none'\"", "aria-hidden",
    ),
    "",
  )
  assert_eq(
    article_attr(
      "div title=\"aria-hidden='true' class='ads' style='display:none'\"", "class",
    ),
    "",
  )
  assert_eq(article_attr("div class='' class=content", "class"), "")
  assert_eq(article_attr("div\r\nclass\t=\u{000C}content", "class"), "content")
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
