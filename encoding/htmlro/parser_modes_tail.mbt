// Port of pinned shibukawa/bdf encoding/htmlro/parse.go; see LICENSE.

///|
fn in_template_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text | Comment | Doctype => return in_body_im(p)
    StartTag => {
      let mode = match p.tok.atom {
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
        "caption" | "colgroup" | "tbody" | "tfoot" | "thead" => InTable
        "col" => InColumnGroup
        "tr" => InTableBody
        "td" | "th" => InRow
        _ => InBody
      }
      ignore(p.template_stack.pop())
      p.template_stack.push(mode)
      p.im = mode
      return false
    }
    EndTag => {
      if p.tok.atom == "template" {
        return in_head_im(p)
      }
      return true
    }
    Eof => {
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
      return false
    }
    _ => ()
  }
  false
}

///|
fn after_body_im(p : Parser) -> Bool {
  match p.tok.kind {
    Eof => return true
    Text =>
      if trim_left_space(p.tok.text).length() == 0 {
        return in_body_im(p)
      }
    StartTag => if p.tok.atom == "html" { return in_body_im(p) }
    EndTag =>
      if p.tok.atom == "html" {
        if !p.fragment {
          p.im = AfterAfterBody
        }
        return true
      }
    Comment => {
      if p.oe.length() < 1 || p.oe[0].atom != "html" {
        p.error = Some(InternalError)
        return true
      }
      p.oe[0].append_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    _ => ()
  }
  p.im = InBody
  false
}

///|
fn in_frameset_im(p : Parser) -> Bool {
  match p.tok.kind {
    Comment => p.add_child(new_node(CommentNode, data=p.tok.data))
    Text => {
      let s = keep_whitespace(p.tok.text)
      if s.length() > 0 {
        p.add_text(s)
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "frameset" => p.add_element()
        "frame" => {
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
        }
        "noframes" => return in_head_im(p)
        _ => ()
      }
    EndTag =>
      if p.tok.atom == "frameset" && p.top().atom != "html" {
        ignore(p.oe.pop())
        if p.top().atom != "frameset" {
          p.im = AfterFrameset
          return true
        }
      }
    _ => ()
  }
  true
}

///|
fn after_frameset_im(p : Parser) -> Bool {
  match p.tok.kind {
    Comment => p.add_child(new_node(CommentNode, data=p.tok.data))
    Text => {
      let s = keep_whitespace(p.tok.text)
      if s.length() > 0 {
        p.add_text(s)
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "noframes" => return in_head_im(p)
        _ => ()
      }
    EndTag =>
      if p.tok.atom == "html" {
        p.im = AfterAfterFrameset
        return true
      }
    _ => ()
  }
  true
}

///|
fn after_after_body_im(p : Parser) -> Bool {
  match p.tok.kind {
    Eof => return true
    Text =>
      if trim_left_space(p.tok.text).length() == 0 {
        return in_body_im(p)
      }
    StartTag => if p.tok.atom == "html" { return in_body_im(p) }
    Comment => {
      p.doc.append_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return in_body_im(p)
    _ => ()
  }
  p.im = InBody
  false
}

///|
fn after_after_frameset_im(p : Parser) -> Bool {
  match p.tok.kind {
    Comment => p.doc.append_child(new_node(CommentNode, data=p.tok.data))
    Text => {
      let s = keep_whitespace(p.tok.text)
      if s.length() > 0 {
        p.tok.text = s
        return in_body_im(p)
      }
    }
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "noframes" => return in_head_im(p)
        _ => ()
      }
    Doctype => return in_body_im(p)
    _ => ()
  }
  true
}

///|
fn ignore_remaining_im(_p : Parser) -> Bool {
  true
}
