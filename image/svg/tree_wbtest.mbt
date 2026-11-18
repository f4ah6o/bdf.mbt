///|
test "SVG tree namespaces attributes first ID and text" {
  let xml =
    #|<s:svg xmlns:s="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="10" s:height="20"><s:defs><s:rect id="a" width="1"/><s:circle id="a"/></s:defs><s:use xlink:href="#old" href="#new"/><s:use href="#new" xlink:href="#old"/><s:g>ignored<s:text>one<s:tspan>two</s:tspan>three</s:text><s:a>link</s:a><s:title>ignored</s:title></s:g></s:svg>
  let doc = parse_tree(@utf8.encode(xml))
  assert_eq(doc.nodes[0].name, "svg")
  assert_eq(doc.nodes[0].parent, None)
  assert_eq(doc.nodes[0].attributes.get("width"), Some("10"))
  assert_eq(doc.nodes[0].attributes.get("height"), Some("20"))
  assert_eq(doc.nodes[0].attributes.length(), 2)
  assert_eq(doc.nodes[doc.ids["a"]].name, "rect")
  let children = doc.nodes[0].children
  assert_eq(children.length(), 4)
  assert_eq(doc.nodes[children[1]].attributes.get("href"), Some("#new"))
  assert_eq(doc.nodes[children[2]].attributes.get("href"), Some("#new"))
  let group = doc.nodes[children[3]]
  assert_eq(group.children.length(), 3)
  let text = doc.nodes[group.children[0]]
  assert_eq(text.name, "text")
  assert_eq(text.children.length(), 3)
  assert_eq(doc.nodes[text.children[0]].text, "one")
  assert_eq(doc.nodes[text.children[1]].name, "tspan")
  assert_eq(doc.nodes[doc.nodes[text.children[1]].children[0]].text, "two")
  assert_eq(doc.nodes[text.children[2]].text, "three")
  assert_eq(doc.nodes[text.children[0]].parent, Some(group.children[0]))
  assert_eq(doc.nodes[group.children[2]].children.length(), 0)
  assert_eq(doc.warnings.length(), 0)
}

///|
test "SVG tree text references and CDATA are inert" {
  let doc = parse_tree(b"<svg><text>A&amp;B<![CDATA[<C>]]>D</text></svg>")
  let t = doc.nodes[doc.nodes[0].children[0]]
  assert_eq(t.children.length(), 3)
  assert_eq(doc.nodes[t.children[0]].text, "A&B")
  assert_eq(doc.nodes[t.children[1]].text, "<C>")
  assert_eq(doc.nodes[t.children[2]].text, "D")
}

///|
test "SVG tree limits stop with warning" {
  let depth = parse_tree(b"<svg><g><rect/></g></svg>", max_depth=2)
  assert_eq(depth.nodes.length(), 2)
  assert_eq(depth.warnings.length(), 1)
  let nodes = parse_tree(b"<svg><g/><rect/></svg>", max_nodes=2)
  assert_eq(nodes.nodes.length(), 2)
  assert_eq(nodes.warnings.length(), 1)
  let text = parse_tree(
    b"<svg><text>a<tspan>b</tspan></text></svg>",
    max_nodes=2,
  )
  assert_eq(text.nodes.length(), 2)
  assert_eq(text.warnings.length(), 1)
  let dflt = parse_tree(b"<svg><g/></svg>", max_depth=0, max_nodes=-1)
  assert_eq(dflt.nodes.length(), 2)
  assert_eq(dflt.warnings.length(), 0)
}

///|
test "SVG tree refuses DTD and bounds input" {
  for
    input in [
      "<!DOCTYPE svg [<!ENTITY e SYSTEM 'file:///tmp/secret'>]><svg><text>&e;</text></svg>",
      "<!DOCTYPE svg SYSTEM 'https://example.com/x'><svg/>", "<!DOCTYPE svg [<!ENTITY e 'expansion'>]><svg><text>&e;</text></svg>",
      "<!-- <!DOCTYPE svg> --><svg/>", "<html><svg/></html>", "", "<svg",
    ] {
    assert_true(
      try {
        ignore(parse_tree(@utf8.encode(input)))
        false
      } catch {
        _ => true
      },
    )
  }
  let large = Bytes::make(MAX_SVG_INPUT_BYTES + 1, b'x')
  assert_true(
    try {
      ignore(parse_tree(large))
      false
    } catch {
      _ => true
    },
  )
  assert_true(
    try {
      ignore(parse_tree(b"\xff"))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "SVG tree stops on malformed suffix with warning" {
  let doc = parse_tree(b"<svg><g/><bad")
  assert_eq(doc.nodes.length(), 2)
  assert_eq(doc.warnings.length(), 1)
}

///|
test "SVG tree bounds attribute scan before XML parsing" {
  let many = String::from_array(Array::make(MAX_SVG_EQUALS + 1, '='))
  let allowed = String::from_array(Array::make(MAX_SVG_EQUALS, '='))
  assert_true(
    try {
      ignore(parse_tree(@utf8.encode("<svg><text>" + many + "</text></svg>")))
      false
    } catch {
      _ => true
    },
  )
  let tree = parse_tree(@utf8.encode("<svg><text>" + allowed + "</text></svg>"))
  assert_eq(tree.nodes[2].text, allowed)
  let tags = StringBuilder()
  tags.write_string("<svg ")
  for i in 0..<=MAX_SVG_EQUALS {
    tags.write_string("a" + i.to_string() + "=\"\" ")
  }
  tags.write_string("/>")
  assert_true(
    try {
      ignore(parse_tree(@utf8.encode(tags.to_string()), max_nodes=1))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "SVG tree bounds entity reference events before XML parsing" {
  let input = StringBuilder()
  input.write_string("<svg><text>")
  for _ in 0..<=MAX_SVG_REFERENCES {
    input.write_string("&amp;")
  }
  input.write_string("</text></svg>")
  assert_true(
    try {
      ignore(parse_tree(@utf8.encode(input.to_string()), max_nodes=1))
      false
    } catch {
      _ => true
    },
  )
}

///|
test "SVG tree bounds shared namespace expansion before namespace reader" {
  let uri = String::from_array(Array::make(4097, 'u'))
  let input = "<svg xmlns:p=\"" + uri + "\" p:a=\"1\" p:b=\"2\"/>"
  assert_true(
    try {
      ignore(parse_tree(@utf8.encode(input)))
      false
    } catch {
      SvgTreeInvalid(message) =>
        message == "svg: namespace URI exceeds length limit"
    },
  )
  let allowed = String::from_array(Array::make(4096, 'u'))
  let doc = parse_tree(
    @utf8.encode("<svg xmlns:p=\"" + allowed + "\" p:a=\"1\" p:b=\"2\"/>"),
  )
  assert_eq(doc.nodes[0].attributes.get("a"), Some("1"))
  assert_eq(doc.nodes[0].attributes.get("b"), Some("2"))
}

///|
test "SVG namespace preflight stops at reachable depth and element limits" {
  let uri = String::from_array(Array::make(4097, 'u'))
  let unreachable = "<g xmlns:p=\"" + uri + "\"/>"
  // Main reads the boundary g event, then stops before the oversized namespace.
  let depth = parse_tree(
    @utf8.encode("<svg><g>" + unreachable + "</g></svg>"),
    max_depth=1,
  )
  assert_eq(depth.nodes.length(), 1)
  assert_eq(depth.warnings.length(), 1)
  let nodes = parse_tree(
    @utf8.encode("<svg><g>" + unreachable + "</g></svg>"),
    max_nodes=1,
  )
  assert_eq(nodes.nodes.length(), 1)
  assert_eq(nodes.warnings.length(), 1)
  let many = StringBuilder()
  many.write_string("<svg>")
  for _ in 0..<4096 {
    many.write_string("<g>")
  }
  many.write_string(unreachable)
  let bounded = parse_tree(@utf8.encode(many.to_string()))
  assert_eq(bounded.nodes.length(), 256)
  assert_eq(bounded.warnings.length(), 1)
}

///|
test "SVG preflight counts retained text before later namespaces" {
  let uri = String::from_array(Array::make(4097, 'u'))
  let later = "<g xmlns:p=\"" + uri + "\"/>"
  for content in ["x", "<![CDATA[x]]>", "x<!-- flush -->", "x&amp;y"] {
    let doc = parse_tree(
      @utf8.encode("<svg><text>" + content + "</text>" + later + "</svg>"),
      max_nodes=2,
    )
    assert_eq(doc.nodes.length(), 2)
    assert_eq(doc.warnings.length(), 1)
  }
  let prefixed = parse_tree(
    @utf8.encode(
      "<s:svg xmlns:s=\"urn:test\"><s:text>x</s:text>" + later + "</s:svg>",
    ),
    max_nodes=2,
  )
  assert_eq(prefixed.nodes.length(), 2)
  assert_eq(prefixed.warnings.length(), 1)
}

///|
test "SVG namespace safety guard may precede malformed namespace recovery" {
  let uri = String::from_array(Array::make(4097, 'u'))
  let input = "<svg><undeclared:g/><g xmlns:p=\"" + uri + "\"/></svg>"
  assert_true(try { ignore(parse_tree(@utf8.encode(input))); false } catch {
    SvgTreeInvalid(message) => message == "svg: namespace URI exceeds length limit"
  })
}
