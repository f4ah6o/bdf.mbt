///|
test "SVG stylesheet selector cascade and declared precedence" {
  let src =
    #|<svg><style>rect{fill:blue}.a{fill:green}#x{fill:yellow}g .b{stroke:red} rect[width]{fill:pink} rect:hover{fill:pink}@media print{rect{fill:none}} circle{FILL:Red !important;stroke:url(#g)}</style><g><rect id="x" class="a b" fill="black"/><rect id="y" class="a" style="fill:#fff; fill:black; stroke-width:2 !important" stroke-width=" 9 "/></g><circle id="c" fill="blue"/><rect id="plain" stroke=" navy "/></svg>
  let styled = parse_styled_tree(@utf8.encode(src))
  let x = styled.tree.ids["x"]
  let y = styled.tree.ids["y"]
  let circle = styled.tree.ids["c"]
  let plain = styled.tree.ids["plain"]
  assert_eq(styled.declared(x, "fill"), Some("yellow"))
  assert_eq(styled.declared(x, "stroke"), Some("red"))
  assert_eq(styled.declared(y, "fill"), Some("#fff"))
  assert_eq(styled.declared(y, "stroke-width"), Some("2"))
  assert_eq(styled.declared(circle, "fill"), Some("Red"))
  assert_eq(styled.declared(circle, "stroke"), Some("url(#g)"))
  assert_eq(styled.declared(plain, "stroke"), Some("navy"))
  assert_eq(styled.declared(plain, "missing"), None)
  assert_eq(styled.tree.warnings.length(), 0)
}

///|
test "SVG selectors comments descendant combinator and style CDATA" {
  let src =
    #|<svg><style>/*x*/ &gt; {fill:red} &gt; , rect, &gt;&gt; {fill:blue} g &gt; rect {stroke:green} </style><style><![CDATA[ .a {fill:gold} /* unmatched ]]></style><g><g><rect id="r" class="a a"/></g></g></svg>
  let styled = parse_styled_tree(@utf8.encode(src))
  let r = styled.tree.ids["r"]
  assert_eq(styled.declared(r, "fill"), Some("gold"))
  assert_eq(styled.declared(r, "stroke"), Some("green"))
  assert_eq(styled.tree.nodes[1].children.length(), 0)
  assert_eq(styled.tree.warnings.length(), 0)
}

///|
test "SVG style match budget produces partial results" {
  let src = "<svg><style>*{fill:red} rect{stroke:blue}</style><rect id=\"r\"/></svg>"
  let one = parse_styled_tree(@utf8.encode(src), max_style_matches=1)
  assert_eq(one.declared(0, "fill"), Some("red"))
  assert_eq(one.declared(one.tree.ids["r"], "fill"), None)
  assert_eq(one.tree.warnings.length(), 1)
  let exact = parse_styled_tree(
    b"<svg><style>svg{fill:red}</style></svg>",
    max_style_matches=1,
  )
  assert_eq(exact.declared(0, "fill"), Some("red"))
  assert_eq(exact.tree.warnings.length(), 0)
}

///|
test "SVG stylesheet limits and inert URLs" {
  let big = String::from_array(Array::make(262145, 'x'))
  let doc = parse_styled_tree(
    @utf8.encode("<svg><style>" + big + "</style><rect id=\"r\"/></svg>"),
  )
  assert_eq(doc.tree.warnings.length(), 1)
  assert_eq(doc.declared(doc.tree.ids["r"], "fill"), None)
  let safe = parse_styled_tree(
    b"<svg><style>@import url(https://example.com/x); rect{fill:url(https://example.com/x)}</style><rect id=\"r\"/></svg>",
  )
  assert_eq(safe.declared(safe.tree.ids["r"], "fill"), None)
  assert_true(
    try {
      ignore(
        parse_styled_tree(
          b"<!DOCTYPE svg SYSTEM 'https://example.com/x'><svg/>",
        ),
      )
      false
    } catch {
      _ => true
    },
  )
}

///|
test "SVG stylesheet resource limits warn instead of partial application" {
  let selector = StringBuilder()
  for _ in 0..<33 {
    selector.write_string(".a")
  }
  let source = "<svg><style>" +
    selector.to_string() +
    "{fill:red}</style><rect id=\"r\" class=\"a\"/></svg>"
  let doc = parse_styled_tree(@utf8.encode(source))
  assert_eq(doc.tree.warnings.length(), 1)
  assert_eq(doc.declared(doc.tree.ids["r"], "fill"), None)
  let rules = StringBuilder()
  for _ in 0..<2049 {
    rules.write_string("rect{fill:red}")
  }
  let too_many = parse_styled_tree(
    @utf8.encode("<svg><style>" + rules.to_string() + "</style><rect/></svg>"),
  )
  assert_eq(too_many.tree.warnings.length(), 1)
  let raw = String::from_array(Array::make(4097, 'a'))
  let too_long = parse_styled_tree(
    @utf8.encode(
      "<svg><style>*{fill:red}</style><rect class=\"" + raw + "\"/></svg>",
    ),
  )
  assert_eq(too_long.tree.warnings.length(), 1)
}

///|
test "SVG styled tree access checks malformed public values" {
  let tree = parse_tree(b"<svg/>")
  let styled : SvgStyledTree = { tree, sheets: [], }
  assert_eq(styled.declared(0, "fill"), None)
  assert_eq(styled.declared(-1, "fill"), None)
}

///|
test "SVG CSS declaration work cap retains partial sheet and warns" {
  let style = StringBuilder()
  for i in 0..<513 {
    if i > 0 {
      style.write_string(",")
    }
    style.write_string("rect")
  }
  style.write_string("{")
  for _ in 0..<512 {
    style.write_string("fill:red;")
  }
  style.write_string("}")
  let xml = "<svg><style>" +
    style.to_string() +
    "</style><rect id=\"r\"/></svg>"
  let doc = parse_styled_tree(@utf8.encode(xml))
  assert_eq(doc.tree.warnings.length(), 1)
  assert_eq(doc.declared(doc.tree.ids["r"], "fill"), Some("red"))
}

///|
test "SVG CSS ancestor work cap warns independently of match budget" {
  let style = StringBuilder()
  for i in 0..<1040 {
    if i > 0 {
      style.write_string(",")
    }
    style.write_string("missing rect")
  }
  style.write_string("{fill:red}")
  let xml = StringBuilder()
  xml.write_string("<svg><style>" + style.to_string() + "</style>")
  for _ in 0..<254 {
    xml.write_string("<g>")
  }
  xml.write_string("<rect/>")
  for _ in 0..<254 {
    xml.write_string("</g>")
  }
  xml.write_string("</svg>")
  let doc = parse_styled_tree(@utf8.encode(xml.to_string()))
  assert_eq(doc.tree.warnings.length(), 1)
  assert_true(doc.tree.warnings[0].contains("stylesheet work limit"))
}

///|
test "SVG inline declared scans large style and returns first occurrence" {
  let style = StringBuilder()
  style.write_string("fill: first !important;")
  for _ in 0..<10000 {
    style.write_string("other: value;")
  }
  style.write_string("fill: second;stroke: url(#x:y)")
  let xml = "<svg><rect id=\"r\" style=\"" + style.to_string() + "\"/></svg>"
  let doc = parse_styled_tree(@utf8.encode(xml))
  let index = doc.tree.ids["r"]
  assert_eq(doc.declared(index, "fill"), Some("first"))
  assert_eq(doc.declared(index, "stroke"), Some("url(#x:y)"))
  assert_eq(doc.declared(index, "missing"), None)
}

///|
test "SVG CSS preserves fixed upstream comma and CDATA limitations" {
  // These quirks are deliberate fixed-upstream compatibility, not full CSS.
  let commas = parse_styled_tree(
    b"<svg><style>rect[data=\",rect,\"]{fill:red}</style><rect id=\"r\"/></svg>",
  )
  assert_eq(commas.declared(commas.tree.ids["r"], "fill"), Some("red"))
  let cdata = parse_styled_tree(
    b"<svg><style>re<![CDATA[ct{fill:red}]]></style><rect id=\"r\"/></svg>",
  )
  assert_eq(cdata.declared(cdata.tree.ids["r"], "fill"), None)
}

///|
test "SVG stylesheet trims and fields match Go Unicode whitespace" {
  let doc = parse_styled_tree(@utf8.encode("<svg><style>\u{00A0}rect\u{3000}{\u{00A0}fill:\u{00A0}red!important\u{00A0}}</style><rect id=\"r\" stroke=\"\u{00A0}blue\u{3000}\"/></svg>"))
  let r = doc.tree.ids["r"]
  assert_eq(doc.declared(r, "fill"), Some("red"))
  assert_eq(doc.declared(r, "stroke"), Some("blue"))
}

///|
test "SVG declaration keys use simple lowercase but selectors stay case sensitive" {
  let doc = parse_styled_tree(@utf8.encode("<svg><style>.İ{FİLL:whİte;--Écart:wide;--𖺠cart:new}</style><rect id=\"r\" class=\"İ\"/><rect id=\"s\" class=\"i\"/><rect id=\"t\" style=\"FİLL:red;--Écart:inline;--𖺠cart:new-inline\"/></svg>"))
  assert_eq(doc.declared(doc.tree.ids["r"], "fill"), Some("whİte"))
  assert_eq(doc.declared(doc.tree.ids["r"], "--𖺻cart"), Some("new"))
  assert_eq(doc.declared(doc.tree.ids["t"], "--𖺻cart"), Some("new-inline"))
  assert_eq(doc.declared(doc.tree.ids["r"], "--écart"), Some("wide"))
  assert_eq(doc.declared(doc.tree.ids["t"], "--écart"), Some("inline"))
  assert_eq(doc.declared(doc.tree.ids["s"], "fill"), None)
  assert_eq(doc.declared(doc.tree.ids["t"], "fill"), Some("red"))
}

///|
test "SVG stylesheet documents and preserves selector combinator inheritance and declaration boundaries" {
  let src =
    #|<svg xmlns="http://www.w3.org/2000/svg"><style>@import url(https://example.com/a.css); @media screen { rect { x-media: 1; } } @keyframes spin { from { opacity: 0; } } [x-attr] { x-attr: yes; } rect[x-attr="1"] { x-attr-eq: yes; } rect[class~="a"] { x-class-tilde: yes; } rect.a[width] { x-compound-attr: yes; } :root { x-pseudo: yes; } rect:first-child { x-first: yes; } rect:nth-child(2) { x-nth: yes; } rect::before { x-before: yes; } rect + circle { x-adj: yes; } rect ~ circle { x-sib: yes; } #target { fill: yellow; } rect { fill: blue !important; stroke: red !important; stroke: green; }</style><g id="grp" fill="red" stroke="blue" style="opacity:0.5"><rect id="child" class="a" x-attr="1" width="10"/><circle id="sib" fill="url(#loop)" stroke="url(https://example.com/x)"/></g><rect id="target"/><rect id="inl" style="fill: first !important; fill: second"/></svg>
  let styled = parse_styled_tree(@utf8.encode(src))
  assert_eq(styled.tree.warnings.length(), 0)
  let child = styled.tree.ids["child"]
  let sib = styled.tree.ids["sib"]
  let grp = styled.tree.ids["grp"]
  let target = styled.tree.ids["target"]
  let inl = styled.tree.ids["inl"]
  for
    prop in [
      "x-attr-eq", "x-class-tilde", "x-compound-attr", "x-pseudo", "x-first", "x-nth",
      "x-before", "x-media",
    ] {
    assert_eq(styled.declared(child, prop), None)
  }
  assert_eq(styled.declared(0, "x-pseudo"), None)
  assert_eq(styled.declared(sib, "x-adj"), None)
  assert_eq(styled.declared(sib, "x-sib"), None)
  // Non-inheritance: parent attributes/inline styles never inherit into child.
  assert_eq(styled.declared(grp, "fill"), Some("red"))
  assert_eq(styled.declared(grp, "stroke"), Some("blue"))
  assert_eq(styled.declared(grp, "opacity"), Some("0.5"))
  assert_eq(styled.declared(child, "opacity"), None)
  // !important is stripped without priority boost; ID beats tag rule, source order wins within rule, inline keeps first.
  assert_eq(styled.declared(target, "fill"), Some("yellow"))
  assert_eq(styled.declared(target, "stroke"), Some("green"))
  assert_eq(styled.declared(inl, "fill"), Some("first"))
  // URL references stay inert strings without external fetches or loop resolution.
  assert_eq(styled.declared(sib, "fill"), Some("url(#loop)"))
  assert_eq(styled.declared(sib, "stroke"), Some("url(https://example.com/x)"))
  // Simple declaration lexer boundaries (semicolon inside quotes, first colon split, no CSS escapes).
  assert_eq(parse_declarations("content:\"a;b\";fill:green"), [
    ("content", "\"a"),
    ("fill", "green"),
  ])
  assert_eq(parse_declarations("content:\"a:b\""), [("content", "\"a:b\"")])
  assert_eq(parse_declarations("\\66 ill:red"), [("\\66 ill", "red")])
}
