// Go Authors BSD; port of pinned htmlro foreign.go/parse.go. See LICENSE.

///|
fn adjust_attribute_names(
  attrs : Array[Attribute],
  names : Map[String, String],
) -> Unit {
  for i in 0..<attrs.length() {
    let a = attrs[i]
    if names.get(a.key) is Some(key) {
      attrs[i] = { namespace_uri: a.namespace_uri, key, value: a.value, }
    }
  }
}

///|
fn adjust_mathml_attributes(attrs : Array[Attribute]) -> Unit {
  adjust_attribute_names(attrs, math_attribute_names)
}

///|
fn adjust_svg_attributes(attrs : Array[Attribute]) -> Unit {
  adjust_attribute_names(attrs, svg_attribute_names)
}

///|
fn adjust_foreign_attributes(attrs : Array[Attribute]) -> Unit {
  for i in 0..<attrs.length() {
    let a = attrs[i]
    if [
        "xlink:actuate", "xlink:arcrole", "xlink:href", "xlink:role", "xlink:show",
        "xlink:title", "xlink:type", "xml:lang", "xml:space", "xmlns:xlink",
      ].contains(a.key) {
      let parts = a.key.split(":").to_array()
      attrs[i] = {
        namespace_uri: parts[0].to_owned(),
        key: parts[1].to_owned(),
        value: a.value,
      }
    }
  }
}

///|
fn html_integration_point(n : Node) -> Bool {
  if n.node_type != Element {
    return false
  }
  match n.namespace_uri {
    "math" =>
      if n.data == "annotation-xml" {
        n.attrs.any(a => {
          a.key == "encoding" &&
          ["text/html", "application/xhtml+xml"].any(v => {
            unicode_equal_fold(a.value, v)
          })
        })
      } else {
        false
      }
    "svg" => ["desc", "foreignObject", "title"].contains(n.data)
    _ => false
  }
}

///|
fn mathml_text_integration_point(n : Node) -> Bool {
  n.namespace_uri == "math" && ["mi", "mo", "mn", "ms", "mtext"].contains(n.data)
}

///|
fn is_special_element(n : Node) -> Bool {
  match n.namespace_uri {
    "" | "html" => special_elements.get(n.data).unwrap_or(false)
    "math" =>
      ["mi", "mo", "mn", "ms", "mtext", "annotation-xml"].contains(n.data)
    "svg" => ["foreignObject", "desc", "title"].contains(n.data)
    _ => false
  }
}

///|
fn Parser::adjusted_current_node(p : Parser) -> Node {
  if p.oe.length() == 1 && p.fragment {
    p.context.unwrap_or(p.oe[0])
  } else {
    p.top()
  }
}

///|
fn Parser::in_foreign_content(p : Parser) -> Bool {
  if p.oe.is_empty() {
    return false
  }
  let n = p.adjusted_current_node()
  if n.namespace_uri == "" {
    return false
  }
  if mathml_text_integration_point(n) {
    if p.tok.kind == StartTag &&
      p.tok.atom != "mglyph" &&
      p.tok.atom != "malignmark" {
      return false
    }
    if p.tok.kind == Text {
      return false
    }
  }
  if n.namespace_uri == "math" &&
    n.atom == "annotation-xml" &&
    p.tok.kind == StartTag &&
    p.tok.atom == "svg" {
    return false
  }
  if html_integration_point(n) && (p.tok.kind == StartTag || p.tok.kind == Text) {
    return false
  }
  p.tok.kind != Eof
}

///|
fn parse_foreign_content(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      if p.frameset_ok {
        p.frameset_ok = !p.tok.text
          .to_array()
          .any(b => !html_space(b) && b != b'\x00')
      }
      p.tok.text = replace_nul(p.tok.text)
      p.add_text(p.tok.text)
    }
    Comment => p.add_child(new_node(CommentNode, data=p.tok.data))
    StartTag => {
      let breakout = foreign_breakout.get(p.tok.data).unwrap_or(false) ||
        (
          p.tok.atom == "font" &&
          p.tok.attrs.any(a => ["color", "face", "size"].contains(a.key))
        )
      if breakout {
        let mut i = p.oe.length() - 1
        while i >= 0 {
          let n = p.oe[i]
          if n.namespace_uri == "" ||
            html_integration_point(n) ||
            mathml_text_integration_point(n) {
            truncate(p.oe, i + 1)
            break
          }
          i -= 1
        }
        return run_mode(p, p.im)
      }
      let current = p.adjusted_current_node()
      match current.namespace_uri {
        "math" => adjust_mathml_attributes(p.tok.attrs)
        "svg" => {
          if svg_tag_names.get(p.tok.data) is Some(name) {
            p.tok.atom = atom_lookup(name)
            p.tok.data = name
          }
          adjust_svg_attributes(p.tok.attrs)
        }
        _ => {
          p.error = Some(InternalError)
          return true
        }
      }
      adjust_foreign_attributes(p.tok.attrs)
      let ns = current.namespace_uri
      p.add_element()
      p.top().namespace_uri = ns
      if ns != "" {
        p.r.next_is_not_raw_text()
      }
      if p.has_self_closing_token {
        ignore(p.oe.pop())
        p.acknowledge_self_closing_tag()
      }
    }
    EndTag => {
      if unicode_equal_fold(p.top().data, p.tok.data) {
        ignore(p.oe.pop())
        return true
      }
      let mut i = p.oe.length() - 1
      while i >= 0 {
        if unicode_equal_fold(p.oe[i].data, p.tok.data) {
          truncate(p.oe, i)
          return true
        }
        if i > 0 && p.oe[i - 1].namespace_uri == "" {
          break
        }
        i -= 1
      }
      return run_mode(p, p.im)
    }
    _ => ()
  }
  true
}
