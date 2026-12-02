// Port of pinned shibukawa/bdf encoding/htmlro/parse.go; see LICENSE.

///|
fn initial_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      p.tok.text = trim_left_space(p.tok.text)
      if p.tok.text.length() == 0 {
        return true
      }
    }
    Comment => {
      p.doc.append_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => {
      let (n, q) = parse_doctype(p.tok.data)
      p.doc.append_child(n)
      p.quirks = q
      p.im = BeforeHtml
      return true
    }
    _ => ()
  }
  p.quirks = true
  p.im = BeforeHtml
  false
}

///|
fn before_html_im(p : Parser) -> Bool {
  match p.tok.kind {
    Doctype => return true
    Text => {
      p.tok.text = trim_left_space(p.tok.text)
      if p.tok.text.length() == 0 {
        return true
      }
    }
    StartTag =>
      if p.tok.atom == "html" {
        p.add_element()
        p.im = BeforeHead
        return true
      }
    EndTag =>
      if !["head", "body", "html", "br"].contains(p.tok.atom) {
        return true
      }
    Comment => {
      p.doc.append_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    _ => ()
  }
  p.parse_implied_token(StartTag, "html", "html")
  false
}

///|
fn before_head_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      p.tok.text = trim_left_space(p.tok.text)
      if p.tok.text.length() == 0 {
        return true
      }
    }
    StartTag =>
      match p.tok.atom {
        "head" => {
          p.add_element()
          p.head = Some(p.top())
          p.im = InHead
          return true
        }
        "html" => return in_body_im(p)
        _ => ()
      }
    EndTag =>
      if !["head", "body", "html", "br"].contains(p.tok.atom) {
        return true
      }
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return true
    _ => ()
  }
  p.parse_implied_token(StartTag, "head", "head")
  false
}

///|
fn in_head_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      let s = trim_left_space(p.tok.text)
      if s.length() < p.tok.text.length() {
        p.add_text(p.tok.text[:p.tok.text.length() - s.length()].to_owned())
        if s.length() == 0 {
          return true
        }
        p.tok.text = s
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "base" | "basefont" | "bgsound" | "link" | "meta" => {
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
          return true
        }
        "noscript" => {
          if p.scripting {
            p.parse_generic_raw_text_element()
            return true
          }
          p.add_element()
          p.im = InHeadNoscript
          p.r.next_is_not_raw_text()
          return true
        }
        "script" | "title" => {
          p.add_element()
          p.set_original_im()
          p.im = TextMode
          return true
        }
        "noframes" | "style" => {
          p.parse_generic_raw_text_element()
          return true
        }
        "head" => return true
        "template" => {
          // Preserve the pinned upstream foreign/template divergence.
          for e in p.oe {
            if e.namespace_uri != "" {
              p.im = IgnoreRemaining
              return true
            }
          }
          p.add_element()
          p.afe.push(p.marker)
          p.frameset_ok = false
          p.im = InTemplate
          p.template_stack.push(InTemplate)
          return true
        }
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "head" => {
          ignore(p.oe.pop())
          p.im = AfterHead
          return true
        }
        "body" | "html" | "br" => {
          p.parse_implied_token(EndTag, "head", "head")
          return false
        }
        "template" => {
          if !stack_contains(p.oe, "template") {
            return true
          }
          p.generate_implied_end_tags([])
          let mut i = p.oe.length() - 1
          while i >= 0 {
            let n = p.oe[i]
            if n.namespace_uri == "" && n.atom == "template" {
              truncate(p.oe, i)
              break
            }
            i -= 1
          }
          p.clear_active_formatting_elements()
          ignore(p.template_stack.pop())
          p.reset_insertion_mode()
          return true
        }
        _ => return true
      }
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return true
    _ => ()
  }
  p.parse_implied_token(EndTag, "head", "head")
  false
}

///|
fn in_head_noscript_im(p : Parser) -> Bool {
  match p.tok.kind {
    Doctype => return true
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "basefont" | "bgsound" | "link" | "meta" | "noframes" | "style" =>
          return in_head_im(p)
        "head" => return true
        "noscript" => {
          p.r.next_is_not_raw_text()
          return true
        }
        _ => ()
      }
    EndTag => if !["noscript", "br"].contains(p.tok.atom) { return true }
    Text =>
      if trim_left_space(p.tok.text).length() == 0 {
        return in_head_im(p)
      }
    Comment => return in_head_im(p)
    _ => ()
  }
  ignore(p.oe.pop())
  if p.top().atom != "head" {
    p.error = Some(InternalError)
    return true
  }
  p.im = InHead
  p.tok.atom == "noscript"
}

///|
fn after_head_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      let s = trim_left_space(p.tok.text)
      if s.length() < p.tok.text.length() {
        p.add_text(p.tok.text[:p.tok.text.length() - s.length()].to_owned())
        if s.length() == 0 {
          return true
        }
        p.tok.text = s
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "body" => {
          p.add_element()
          p.frameset_ok = false
          p.im = InBody
          return true
        }
        "frameset" => {
          p.add_element()
          p.im = InFrameset
          return true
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
        | "title" =>
          match p.head {
            Some(h) => {
              p.insert_open_element(h)
              let result = in_head_im(p)
              stack_remove(p.oe, h)
              return result
            }
            None => {
              p.error = Some(InternalError)
              return true
            }
          }
        "head" => return true
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "body" | "html" | "br" => ()
        "template" => return in_head_im(p)
        _ => return true
      }
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return true
    _ => ()
  }
  p.parse_implied_token(StartTag, "body", "body")
  p.frameset_ok = true
  p.tok.kind == Eof
}
