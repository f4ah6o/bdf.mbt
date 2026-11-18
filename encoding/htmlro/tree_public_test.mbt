///|
test "public tree handles are traversable snapshots" {
  let root = match @htmlro.parse_bytes(b"<p id=x>Hello") {
    Ok(n) => n
    Err(_) => abort("parse")
  }
  let html = root.children()[0]
  let body = html.children()[1]
  let p = body.children()[0]
  assert_eq(p.data(), "p")
  assert_true(p.parent() == Some(body))
  let attrs = p.attributes()
  attrs.clear()
  assert_eq(p.attributes()[0].value, "x")
  let children = body.children()
  children.clear()
  assert_eq(body.children().length(), 1)
  let context = @htmlro.Node::element("textarea")
  match @htmlro.parse_fragment(b"<b>&amp;", context=Some(context)) {
    Ok(nodes) => assert_eq(nodes[0].data(), "<b>&")
    Err(_) => fail("fragment")
  }
}
