///|
test "tree handles expose copies and retain context ancestry without mutation" {
  let attrs = [{ namespace: "", key: "id", value: "original", }]
  let context = Node::element("div", attributes=attrs)
  attrs.clear()
  assert_eq(context.attributes().length(), 1)
  context.attributes().clear()
  assert_eq(context.attributes()[0].value, "original")
  let doc = match parse_bytes(b"<form><div id=x></div></form>") {
    Ok(n) => n
    Err(_) => abort("unexpected parse error")
  }
  let html = doc.children()[0]
  let body = html.children()[1]
  let form = body.children()[0]
  let div = form.children()[0]
  let before = form.children()
  let result = parse_fragment(b"<form><b>x</b></form>", context=Some(div))
  match result {
    Ok(nodes) => {
      assert_eq(nodes.length(), 1)
      assert_eq(nodes[0].data(), "b")
      assert_true(nodes[0].parent() is None)
    }
    Err(_) => fail("fragment failed")
  }
  assert_true(div.parent() == Some(form))
  assert_true(form.children() == before)
  let children = body.children()
  children.clear()
  assert_eq(body.children().length(), 1)
  assert_true(parse_fragment(b"x", context=Some(doc)) is Err(InvalidContext))
}

///|
test "tree error boundaries and internal node identity" {
  assert_true(parse_bytes(b"\xff") is Err(InvalidUtf8))
  assert_true(parse_fragment(b"\xff") is Err(InvalidUtf8))
  assert_eq(Reader::new(b"\xff").next(), Ok(Text))
  assert_true(parse_bytes(b"<p>x", max_depth=1) is Err(TooDeep))
  assert_true(parse_bytes(b"abc", max_token_bytes=3) is Err(TokenTooLarge))
  let a = Node::element("b")
  let b = Node::element("b")
  assert_false(a == b)
  assert_true(a == a)
  assert_true(parse_bytes(b"", max_depth=0) is Ok(_))
  assert_true(parse_bytes(b"", max_depth=-1) is Ok(_))
}

///|
test "tree attribute ordering uses Go byte lex order rather than shortlex" {
  assert_true(string_compare_bytes("action", "name") < 0)
  assert_true(string_compare_bytes("\u{E000}", "\u{10000}") < 0)
  let p = match parse_bytes(b"<b name=a action=b>x") {
    Ok(n) => n.children()[0].children()[1].children()[0]
    Err(_) => abort("unexpected parse error")
  }
  assert_eq(p.attributes()[0].key, "action")
}
