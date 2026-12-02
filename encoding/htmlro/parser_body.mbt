// In-body insertion mode and adoption agency, ported from pinned
// shibukawa/bdf encoding/htmlro/parse.go. See LICENSE (Go Authors BSD).

///|
fn copy_attributes(dst : Node, src : Token) -> Unit {
  let keys : Map[String, Bool] = Map([])
  for attr in dst.attrs {
    keys[attr.key] = true
  }
  for attr in src.attrs {
    if !keys.contains(attr.key) {
      dst.attrs.push(attr)
      keys[attr.key] = true
    }
  }
}

///|
fn in_body_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      let mut d = p.tok.text
      let n = p.top()
      if (n.atom == "pre" || n.atom == "listing") && n.first_child == None {
        if d.length() > 0 && d[0] == b'\r' {
          d = d[1:].to_owned()
        }
        if d.length() > 0 && d[0] == b'\n' {
          d = d[1:].to_owned()
        }
      }
      d = drop_nul(d)
      if d.length() == 0 {
        return true
      }
      p.reconstruct_active_formatting_elements()
      p.add_text(d)
      if p.frameset_ok && bytes_contains_nonspace(d) {
        p.frameset_ok = false
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => {
          if stack_contains(p.oe, "template") {
            return true
          }
          copy_attributes(p.oe[0], p.tok)
        }
        "base"
        | "basefont"
        | "bgsound"
        | "link"
        | "meta"
        | "noframes"
        | "script"
        | "style"
        | "template"
        | "title" => return in_head_im(p)
        "body" => {
          if stack_contains(p.oe, "template") {
            return true
          }
          if p.oe.length() >= 2 {
            let body = p.oe[1]
            if body.node_type == Element && body.atom == "body" {
              p.frameset_ok = false
              copy_attributes(body, p.tok)
            }
          }
        }
        "frameset" => {
          if !p.frameset_ok || p.oe.length() < 2 || p.oe[1].atom != "body" {
            return true
          }
          let body = p.oe[1]
          if body.parent_node is Some(parent) {
            parent.remove_child(body)
          }
          truncate(p.oe, 1)
          p.add_element()
          p.im = InFrameset
          return true
        }
        "address"
        | "article"
        | "aside"
        | "blockquote"
        | "center"
        | "details"
        | "dialog"
        | "dir"
        | "div"
        | "dl"
        | "fieldset"
        | "figcaption"
        | "figure"
        | "footer"
        | "header"
        | "hgroup"
        | "main"
        | "menu"
        | "nav"
        | "ol"
        | "p"
        | "search"
        | "section"
        | "summary"
        | "ul" => {
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
        }
        "h1" | "h2" | "h3" | "h4" | "h5" | "h6" => {
          ignore(p.pop_until(ButtonScope, ["p"]))
          match p.top().atom {
            "h1" | "h2" | "h3" | "h4" | "h5" | "h6" => ignore(p.oe.pop())
            _ => ()
          }
          p.add_element()
        }
        "pre" | "listing" => {
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
          p.frameset_ok = false
        }
        "form" => {
          if p.form != None && !stack_contains(p.oe, "template") {
            return true
          }
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
          if !stack_contains(p.oe, "template") {
            p.form = Some(p.top())
          }
        }
        "li" => {
          p.frameset_ok = false
          let mut i = p.oe.length() - 1
          while i >= 0 {
            let node = p.oe[i]
            if node.atom == "li" {
              truncate(p.oe, i)
              break
            }
            if node.atom != "address" &&
              node.atom != "div" &&
              node.atom != "p" &&
              is_special_element(node) {
              break
            }
            i -= 1
          }
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
        }
        "dd" | "dt" => {
          p.frameset_ok = false
          let mut i = p.oe.length() - 1
          while i >= 0 {
            let node = p.oe[i]
            if node.atom == "dd" || node.atom == "dt" {
              truncate(p.oe, i)
              break
            }
            if node.atom != "address" &&
              node.atom != "div" &&
              node.atom != "p" &&
              is_special_element(node) {
              break
            }
            i -= 1
          }
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
        }
        "plaintext" => {
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.add_element()
        }
        "button" => {
          if p.element_in_scope(DefaultScope, ["button"]) {
            p.generate_implied_end_tags([])
            ignore(p.pop_until(DefaultScope, ["button"]))
          }
          p.reconstruct_active_formatting_elements()
          p.add_element()
          p.frameset_ok = false
        }
        "a" => {
          let mut i = p.afe.length() - 1
          while i >= 0 && p.afe[i].node_type != ScopeMarker {
            let n = p.afe[i]
            if n.node_type == Element && n.atom == "a" {
              p.in_body_end_tag_formatting("a", "a")
              stack_remove(p.oe, n)
              stack_remove(p.afe, n)
              break
            }
            i -= 1
          }
          p.reconstruct_active_formatting_elements()
          p.add_formatting_element()
        }
        "b"
        | "big"
        | "code"
        | "em"
        | "font"
        | "i"
        | "s"
        | "small"
        | "strike"
        | "strong"
        | "tt"
        | "u" => {
          p.reconstruct_active_formatting_elements()
          p.add_formatting_element()
        }
        "nobr" => {
          p.reconstruct_active_formatting_elements()
          if p.element_in_scope(DefaultScope, ["nobr"]) {
            p.in_body_end_tag_formatting("nobr", "nobr")
            p.reconstruct_active_formatting_elements()
          }
          p.add_formatting_element()
        }
        "applet" | "marquee" | "object" => {
          p.reconstruct_active_formatting_elements()
          p.add_element()
          p.afe.push(p.marker)
          p.frameset_ok = false
        }
        "table" => {
          if !p.quirks {
            ignore(p.pop_until(ButtonScope, ["p"]))
          }
          p.add_element()
          p.frameset_ok = false
          p.im = InTable
          return true
        }
        "area" | "br" | "embed" | "img" | "keygen" | "wbr" => {
          p.reconstruct_active_formatting_elements()
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
          p.frameset_ok = false
        }
        "input" => {
          if p.fragment &&
            p.context is Some(context) &&
            context.atom == "select" {
            return true
          }
          ignore(p.pop_until(DefaultScope, ["select"]))
          p.reconstruct_active_formatting_elements()
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
          if p.tok.atom == "input" {
            for attr in p.tok.attrs {
              if attr.key == "type" && unicode_equal_fold(attr.value, "hidden") {
                return true
              }
            }
          }
          p.frameset_ok = false
        }
        "param" | "source" | "track" => {
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
        }
        "hr" => {
          if p.element_in_scope(ButtonScope, ["p"]) {
            p.generate_implied_end_tags(["p"])
            ignore(p.pop_until(DefaultScope, ["p"]))
          }
          if p.element_in_scope(DefaultScope, ["select"]) {
            p.generate_implied_end_tags([])
          }
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
          p.frameset_ok = false
        }
        "image" => {
          p.tok.atom = "img"
          p.tok.data = "img"
          return false
        }
        "textarea" => {
          p.add_element()
          p.set_original_im()
          p.frameset_ok = false
          p.im = TextMode
        }
        "xmp" => {
          ignore(p.pop_until(ButtonScope, ["p"]))
          p.reconstruct_active_formatting_elements()
          p.frameset_ok = false
          p.parse_generic_raw_text_element()
        }
        "iframe" => {
          p.frameset_ok = false
          p.parse_generic_raw_text_element()
        }
        "noembed" => p.parse_generic_raw_text_element()
        "noscript" => {
          if p.scripting {
            p.parse_generic_raw_text_element()
            return true
          }
          p.reconstruct_active_formatting_elements()
          p.add_element()
          p.r.next_is_not_raw_text()
        }
        "select" => {
          if p.fragment &&
            p.context is Some(context) &&
            context.atom == "select" {
            return true
          }
          if p.pop_until(DefaultScope, ["select"]) {
            return true
          }
          p.reconstruct_active_formatting_elements()
          p.add_element()
          p.frameset_ok = false
          return true
        }
        "option" => {
          if p.element_in_scope(DefaultScope, ["select"]) {
            p.generate_implied_end_tags(["optgroup"])
          } else if p.top().atom == "option" {
            ignore(p.oe.pop())
          }
          p.reconstruct_active_formatting_elements()
          p.add_element()
        }
        "optgroup" => {
          if p.element_in_scope(DefaultScope, ["select"]) {
            p.generate_implied_end_tags([])
          } else if p.top().atom == "option" {
            ignore(p.oe.pop())
          }
          p.reconstruct_active_formatting_elements()
          p.add_element()
        }
        "rb" | "rtc" => {
          if p.element_in_scope(DefaultScope, ["ruby"]) {
            p.generate_implied_end_tags([])
          }
          p.add_element()
        }
        "rp" | "rt" => {
          if p.element_in_scope(DefaultScope, ["ruby"]) {
            p.generate_implied_end_tags(["rtc"])
          }
          p.add_element()
        }
        "math" | "svg" => {
          p.reconstruct_active_formatting_elements()
          if p.tok.atom == "math" {
            adjust_mathml_attributes(p.tok.attrs)
          } else {
            adjust_svg_attributes(p.tok.attrs)
          }
          adjust_foreign_attributes(p.tok.attrs)
          p.add_element()
          p.top().namespace_uri = p.tok.data
          if p.has_self_closing_token {
            ignore(p.oe.pop())
            p.acknowledge_self_closing_tag()
          }
          return true
        }
        "caption"
        | "col"
        | "colgroup"
        | "frame"
        | "head"
        | "tbody"
        | "td"
        | "tfoot"
        | "th"
        | "thead"
        | "tr" => ()
        _ => {
          p.reconstruct_active_formatting_elements()
          p.add_element()
        }
      }
    EndTag =>
      match p.tok.atom {
        "body" =>
          if p.element_in_scope(DefaultScope, ["body"]) {
            p.im = AfterBody
          }
        "html" => {
          if p.element_in_scope(DefaultScope, ["body"]) {
            p.parse_implied_token(EndTag, "body", "body")
            return false
          }
          return true
        }
        "address"
        | "article"
        | "aside"
        | "blockquote"
        | "button"
        | "center"
        | "details"
        | "dialog"
        | "dir"
        | "div"
        | "dl"
        | "fieldset"
        | "figcaption"
        | "figure"
        | "footer"
        | "header"
        | "hgroup"
        | "listing"
        | "main"
        | "menu"
        | "nav"
        | "ol"
        | "pre"
        | "search"
        | "section"
        | "select"
        | "summary"
        | "ul" => {
          if !p.element_in_scope(DefaultScope, [p.tok.atom]) {
            return true
          }
          p.generate_implied_end_tags([])
          ignore(p.pop_until(DefaultScope, [p.tok.atom]))
        }
        "form" =>
          if stack_contains(p.oe, "template") {
            let i = p.index_in_scope(DefaultScope, ["form"])
            if i == -1 {
              return true
            }
            p.generate_implied_end_tags([])
            if p.oe[i].atom != "form" {
              return true
            }
            ignore(p.pop_until(DefaultScope, ["form"]))
          } else {
            let node = p.form
            p.form = None
            let i = p.index_in_scope(DefaultScope, ["form"])
            if node == None || i == -1 || Some(p.oe[i]) != node {
              return true
            }
            p.generate_implied_end_tags([])
            stack_remove(p.oe, node.unwrap())
          }
        "p" => {
          if !p.element_in_scope(ButtonScope, ["p"]) {
            p.parse_implied_token(StartTag, "p", "p")
          }
          ignore(p.pop_until(ButtonScope, ["p"]))
        }
        "li" => ignore(p.pop_until(ListItemScope, ["li"]))
        "dd" | "dt" => ignore(p.pop_until(DefaultScope, [p.tok.atom]))
        "h1" | "h2" | "h3" | "h4" | "h5" | "h6" =>
          ignore(
            p.pop_until(DefaultScope, ["h1", "h2", "h3", "h4", "h5", "h6"]),
          )
        "a"
        | "b"
        | "big"
        | "code"
        | "em"
        | "font"
        | "i"
        | "nobr"
        | "s"
        | "small"
        | "strike"
        | "strong"
        | "tt"
        | "u" => p.in_body_end_tag_formatting(p.tok.atom, p.tok.data)
        "applet" | "marquee" | "object" =>
          if p.pop_until(DefaultScope, [p.tok.atom]) {
            p.clear_active_formatting_elements()
          }
        "br" => {
          p.tok.kind = StartTag
          return false
        }
        "template" => return in_head_im(p)
        _ => p.in_body_end_tag_other(p.tok.atom, p.tok.data)
      }
    Comment => p.add_child(new_node(CommentNode, data=p.tok.data))
    Eof =>
      if p.template_stack.length() > 0 {
        p.im = InTemplate
        return false
      }
    // The upstream's remaining open-element checks only report parse errors.
    _ => ()
  }
  true
}

///|
fn Parser::in_body_end_tag_formatting(
  p : Parser,
  tag_atom : String,
  tag_name : String,
) -> Unit {
  let current = p.top()
  if current.data == tag_name && stack_index(p.afe, current) == -1 {
    ignore(p.oe.pop())
    return
  }
  // The bounded outer loop is the adoption agency algorithm's steps 3–5.
  for _ in 0..<8 {
    let mut formatting : Node? = None
    let mut j = p.afe.length() - 1
    while j >= 0 {
      if p.afe[j].node_type == ScopeMarker {
        break
      }
      if p.afe[j].atom == tag_atom {
        formatting = Some(p.afe[j])
        break
      }
      j -= 1
    }
    guard formatting is Some(formatting_element) else {
      p.in_body_end_tag_other(tag_atom, tag_name)
      return
    }
    let fe_index = stack_index(p.oe, formatting_element)
    if fe_index == -1 {
      stack_remove(p.afe, formatting_element)
      return
    }
    if !p.element_in_scope(DefaultScope, [tag_atom]) {
      return
    }
    let mut furthest : Node? = None
    for i in fe_index..<p.oe.length() {
      if is_special_element(p.oe[i]) {
        furthest = Some(p.oe[i])
        break
      }
    }
    guard furthest is Some(furthest_block) else {
      truncate(p.oe, fe_index)
      stack_remove(p.afe, formatting_element)
      return
    }
    let common_ancestor = p.oe[fe_index - 1]
    let mut bookmark = stack_index(p.afe, formatting_element)
    let mut last_node = furthest_block
    let mut node = furthest_block
    let mut x = stack_index(p.oe, node)
    let mut inner_count = 0
    while true {
      inner_count += 1
      x -= 1
      node = p.oe[x]
      if node == formatting_element {
        break
      }
      let ni = stack_index(p.afe, node)
      if inner_count > 3 && ni > -1 {
        stack_remove(p.afe, node)
        if ni <= bookmark {
          bookmark -= 1
        }
        continue
      }
      if stack_index(p.afe, node) == -1 {
        stack_remove(p.oe, node)
        continue
      }
      let cloned = clone_node(node)
      p.afe[stack_index(p.afe, node)] = cloned
      p.oe[stack_index(p.oe, node)] = cloned
      node = cloned
      if last_node == furthest_block {
        bookmark = stack_index(p.afe, node) + 1
      }
      if last_node.parent_node is Some(parent) {
        parent.remove_child(last_node)
      }
      node.append_child(last_node)
      last_node = node
    }
    if last_node.parent_node is Some(parent) {
      parent.remove_child(last_node)
    }
    match common_ancestor.atom {
      "table" | "tbody" | "tfoot" | "thead" | "tr" =>
        p.foster_parent(last_node, b"")
      _ => common_ancestor.append_child(last_node)
    }
    let cloned = clone_node(formatting_element)
    reparent_children(cloned, furthest_block)
    furthest_block.append_child(cloned)
    let old_loc = stack_index(p.afe, formatting_element)
    if old_loc != -1 && old_loc < bookmark {
      bookmark -= 1
    }
    stack_remove(p.afe, formatting_element)
    p.afe.insert(bookmark, cloned)
    stack_remove(p.oe, formatting_element)
    p.oe.insert(stack_index(p.oe, furthest_block) + 1, cloned)
  }
}

///|
fn Parser::in_body_end_tag_other(
  p : Parser,
  tag_atom : String,
  tag_name : String,
) -> Unit {
  let mut i = p.oe.length() - 1
  while i >= 0 {
    let n = p.oe[i]
    if n.namespace_uri == "" &&
      n.atom == tag_atom &&
      (tag_atom != "" || n.data == tag_name) {
      truncate(p.oe, i)
      break
    }
    if is_special_element(n) {
      break
    }
    i -= 1
  }
}
