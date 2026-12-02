// Go Authors BSD; port of pinned htmlro/parse.go. See LICENSE.

///|
fn Parser::index_in_scope(
  p : Parser,
  scope : Scope,
  tags : Array[String],
) -> Int32 {
  let mut i = p.oe.length() - 1
  while i >= 0 {
    let n = p.oe[i]
    let tag = n.atom
    if n.namespace_uri == "" {
      if tags.contains(tag) {
        return i
      }
      match scope {
        ListItemScope => if tag == "ol" || tag == "ul" { return -1 }
        ButtonScope => if tag == "button" { return -1 }
        TableScope =>
          if ["html", "table", "template"].contains(tag) {
            return -1
          }
        _ => ()
      }
    }
    match scope {
      DefaultScope | ListItemScope | ButtonScope => {
        let stops = match n.namespace_uri {
          "" =>
            [
              "applet", "caption", "html", "table", "td", "th", "marquee", "object",
              "template", "select",
            ]
          "math" => ["annotation-xml", "mi", "mn", "mo", "ms", "mtext"]
          "svg" => ["desc", "foreignObject", "title"]
          _ => []
        }
        if stops.contains(tag) {
          return -1
        }
      }
      _ => ()
    }
    i -= 1
  }
  -1
}

///|
fn Parser::pop_until(p : Parser, scope : Scope, tags : Array[String]) -> Bool {
  let i = p.index_in_scope(scope, tags)
  if i < 0 {
    false
  } else {
    truncate(p.oe, i)
    true
  }
}

///|
fn Parser::element_in_scope(
  p : Parser,
  scope : Scope,
  tags : Array[String],
) -> Bool {
  p.index_in_scope(scope, tags) >= 0
}

///|
fn Parser::clear_stack_to_context(p : Parser, scope : Scope) -> Unit {
  let stops = match scope {
    TableScope => ["html", "table", "template"]
    TableRowScope => ["html", "tr", "template"]
    TableBodyScope => ["html", "tbody", "tfoot", "thead", "template"]
    _ => []
  }
  let mut i = p.oe.length() - 1
  while i >= 0 {
    if stops.contains(p.oe[i].atom) {
      truncate(p.oe, i + 1)
      return
    }
    i -= 1
  }
}

///|
fn Parser::parse_generic_raw_text_element(p : Parser) -> Unit {
  p.add_element()
  p.original_im = Some(p.im)
  p.im = TextMode
}

///|
fn Parser::generate_implied_end_tags(
  p : Parser,
  exceptions : Array[String],
) -> Unit {
  while p.oe.last() is Some(n) {
    if n.node_type != Element ||
      !["dd", "dt", "li", "optgroup", "option", "p", "rb", "rp", "rt", "rtc"].contains(
        n.atom,
      ) ||
      exceptions.contains(n.data) {
      break
    }
    ignore(p.oe.pop())
  }
}

///|
fn Parser::insert_open_element(p : Parser, n : Node) -> Unit {
  p.oe.push(n)
  if p.oe.length() > p.max_depth && p.error == None {
    p.error = Some(TooDeep)
  }
}

///|
fn Parser::should_foster_parent(p : Parser) -> Bool {
  p.foster_parenting &&
  ["table", "tbody", "tfoot", "thead", "tr"].contains(p.top().atom)
}

///|
fn Parser::add_child(p : Parser, n : Node) -> Unit {
  if p.should_foster_parent() {
    p.foster_parent(n, b"")
  } else {
    p.top().append_child(n)
  }
  if n.node_type == Element {
    p.insert_open_element(n)
  }
}

///|
fn Parser::foster_parent(p : Parser, n : Node, text : Bytes) -> Unit {
  let mut ti = -1
  let mut template_i = -1
  let mut i = p.oe.length() - 1
  while i >= 0 {
    if p.oe[i].atom == "table" {
      ti = i
      break
    }
    i -= 1
  }
  i = p.oe.length() - 1
  while i >= 0 {
    if p.oe[i].atom == "template" {
      template_i = i
      break
    }
    i -= 1
  }
  if template_i >= 0 && (ti < 0 || template_i > ti) {
    p.oe[template_i].append_child(n)
    return
  }
  let table = if ti < 0 { None } else { Some(p.oe[ti]) }
  let parent = match table {
    None => p.oe[0]
    Some(t) => t.parent_node.unwrap_or_else(fn() { p.oe[ti - 1] })
  }
  let prev = match table {
    Some(t) => t.prev_sibling
    None => parent.last_child
  }
  if prev is Some(v) && v.node_type == TextNode && n.node_type == TextNode {
    if text.length() == 0 {
      // A node moved by adoption may still own the pending text buffer.
      if p.text_node == Some(n) {
        p.flush_text()
      }
      p.append_text(v, b"")
      for b in @utf8.encode(n.data) {
        p.text_buf.push(b)
      }
    } else {
      p.append_text(v, text)
    }
    return
  }
  parent.insert_before(n, table)
  if n.node_type == TextNode && text.length() > 0 {
    p.append_text(n, text)
  }
}

///|
fn Parser::add_text(p : Parser, text : Bytes) -> Unit {
  if text.length() == 0 {
    return
  }
  if p.should_foster_parent() {
    p.foster_parent(new_node(TextNode), text)
    return
  }
  let top = p.top()
  if top.last_child is Some(n) && n.node_type == TextNode {
    p.append_text(n, text)
    return
  }
  let n = new_node(TextNode)
  p.add_child(n)
  p.append_text(n, text)
}

///|
fn Parser::append_text(p : Parser, n : Node, text : Bytes) -> Unit {
  if p.text_node != Some(n) {
    p.flush_text()
    p.text_node = Some(n)
    for b in @utf8.encode(n.data) {
      p.text_buf.push(b)
    }
  }
  for b in text {
    p.text_buf.push(b)
  }
}

///|
fn Parser::flush_text(p : Parser) -> Unit {
  if p.text_node is Some(n) {
    n.data = @utf8.decode_lossy(Bytes::from_array(p.text_buf), ignore_bom=false)
    p.text_node = None
    p.text_buf.clear()
  }
}

///|
fn Parser::add_element(p : Parser) -> Unit {
  p.add_child(
    new_node(Element, data=p.tok.data, atom=p.tok.atom, attrs=p.tok.attrs),
  )
}

///|
fn attr_compare(a : Attribute, b : Attribute) -> Int32 {
  if a.namespace_uri != b.namespace_uri {
    string_compare_bytes(a.namespace_uri, b.namespace_uri)
  } else if a.key != b.key {
    string_compare_bytes(a.key, b.key)
  } else {
    string_compare_bytes(a.value, b.value)
  }
}

///|
fn Parser::add_formatting_element(p : Parser) -> Unit {
  let atom = p.tok.atom
  let attrs = p.tok.attrs
  p.add_element()
  attrs.sort_by(attr_compare)
  let mut identical = 0
  let mut i = p.afe.length() - 1
  while i >= 0 {
    let n = p.afe[i]
    if n.node_type == ScopeMarker {
      break
    }
    if n.node_type == Element &&
      n.namespace_uri == "" &&
      n.atom == atom &&
      n.attrs == attrs {
      identical += 1
      if identical >= 3 {
        stack_remove(p.afe, n)
      }
    }
    i -= 1
  }
  let n = p.top()
  n.attrs.sort_by(attr_compare)
  p.afe.push(n)
}

///|
fn Parser::clear_active_formatting_elements(p : Parser) -> Unit {
  while p.afe.pop() is Some(n) {
    if p.afe.is_empty() || n.node_type == ScopeMarker {
      return
    }
  }
}

///|
fn Parser::reconstruct_active_formatting_elements(p : Parser) -> Unit {
  if p.afe.is_empty() {
    return
  }
  let mut i = p.afe.length() - 1
  let mut n = p.afe[i]
  if n.node_type == ScopeMarker || stack_index(p.oe, n) >= 0 {
    return
  }
  while n.node_type != ScopeMarker && stack_index(p.oe, n) < 0 {
    if i == 0 {
      i = -1
      break
    }
    i -= 1
    n = p.afe[i]
  }
  while i + 1 < p.afe.length() {
    i += 1
    let clone = clone_node(p.afe[i])
    p.add_child(clone)
    p.afe[i] = clone
  }
}

///|
fn Parser::acknowledge_self_closing_tag(p : Parser) -> Unit {
  p.has_self_closing_token = false
}

///|
fn Parser::set_original_im(p : Parser) -> Unit {
  if p.original_im != None {
    p.error = Some(InternalError)
  }
  p.original_im = Some(p.im)
}

///|
fn Parser::reset_insertion_mode(p : Parser) -> Unit {
  let mut i = p.oe.length() - 1
  while i >= 0 {
    let n = if i == 0 { p.context.unwrap_or(p.oe[i]) } else { p.oe[i] }
    let mode = match n.atom {
      "td" | "th" => Some(InCell)
      "tr" => Some(InRow)
      "tbody" | "thead" | "tfoot" => Some(InTableBody)
      "caption" => Some(InCaption)
      "colgroup" => Some(InColumnGroup)
      "table" => Some(InTable)
      "template" =>
        if n.namespace_uri != "" {
          None
        } else {
          p.template_stack.last()
        }
      "head" => Some(InHead)
      "body" => Some(InBody)
      "frameset" => Some(InFrameset)
      "html" => Some(if p.head == None { BeforeHead } else { AfterHead })
      _ => if i == 0 { Some(InBody) } else { None }
    }
    if mode is Some(m) {
      p.im = m
      return
    }
    i -= 1
  }
}

///|
fn drop_nul(b : Bytes) -> Bytes {
  Bytes::from_array(b.to_array().filter(x => x != b'\x00'))
}

///|
fn replace_nul(b : Bytes) -> Bytes {
  let out = []
  for x in b {
    if x == b'\x00' {
      for y in b"\xef\xbf\xbd" {
        out.push(y)
      }
    } else {
      out.push(x)
    }
  }
  Bytes::from_array(out)
}

///|
fn keep_whitespace(b : Bytes) -> Bytes {
  Bytes::from_array(b.to_array().filter(html_space))
}

///|
fn trim_left_space(b : Bytes) -> Bytes {
  let mut i = 0
  while i < b.length() && html_space(b[i]) {
    i += 1
  }
  bytes_part(b, i, b.length())
}

///|
fn trim_space(b : Bytes) -> Bytes {
  let b = trim_left_space(b)
  let mut end = b.length()
  while end > 0 && html_space(b[end - 1]) {
    end -= 1
  }
  bytes_part(b, 0, end)
}

///|
fn bytes_contains_nonspace(b : Bytes) -> Bool {
  b.to_array().any(x => !html_space(x))
}

///|
fn string_compare_bytes(a : String, b : String) -> Int32 {
  let a = @utf8.encode(a)
  let b = @utf8.encode(b)
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i in 0..<n {
    if a[i] != b[i] {
      return if a[i] < b[i] { -1 } else { 1 }
    }
  }
  a.length().compare(b.length())
}

///|
fn unicode_lower(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    out.write_char(
      tree_unicode_lower.get(c.to_int()).unwrap_or(c.to_int()).unsafe_to_char(),
    )
  }
  out.to_string()
}

///|
fn unicode_equal_fold(a : String, b : String) -> Bool {
  let a = a.to_array()
  let b = b.to_array()
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    if tree_unicode_fold.get(a[i].to_int()).unwrap_or(a[i].to_int()) !=
      tree_unicode_fold.get(b[i].to_int()).unwrap_or(b[i].to_int()) {
      return false
    }
  }
  true
}
