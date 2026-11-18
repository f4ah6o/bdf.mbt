// Port of pinned shibukawa/bdf encoding/htmlro/parse.go; see LICENSE.

///|
fn text_im(p : Parser) -> Bool {
  match p.tok.kind {
    Eof => ignore(p.oe.pop())
    Text => {
      let mut d = p.tok.text
      if p.top().atom == "textarea" && p.top().first_child == None {
        if d.length() > 0 && d[0] == 13 {
          d = d[1:].to_owned()
        }
        if d.length() > 0 && d[0] == 10 {
          d = d[1:].to_owned()
        }
      }
      if d.length() > 0 {
        p.add_text(d)
      }
      return true
    }
    EndTag => ignore(p.oe.pop())
    _ => ()
  }
  p.im = p.original_im.unwrap_or(InBody)
  p.original_im = None
  p.tok.kind == EndTag
}

///|
fn in_table_im(p : Parser) -> Bool {
  match p.tok.kind {
    Text => {
      p.tok.text = drop_nul(p.tok.text)
      if ["table", "tbody", "tfoot", "thead", "tr"].contains(p.top().atom) &&
        trim_space(p.tok.text).length() == 0 {
        p.add_text(p.tok.text)
        return true
      }
    }
    StartTag =>
      match p.tok.atom {
        "caption" => {
          p.clear_stack_to_context(TableScope)
          p.afe.push(p.marker)
          p.add_element()
          p.im = InCaption
          return true
        }
        "colgroup" => {
          p.clear_stack_to_context(TableScope)
          p.add_element()
          p.im = InColumnGroup
          return true
        }
        "col" => {
          p.parse_implied_token(StartTag, "colgroup", "colgroup")
          return false
        }
        "tbody" | "tfoot" | "thead" => {
          p.clear_stack_to_context(TableScope)
          p.add_element()
          p.im = InTableBody
          return true
        }
        "td" | "th" | "tr" => {
          p.parse_implied_token(StartTag, "tbody", "tbody")
          return false
        }
        "table" => {
          if p.pop_until(TableScope, ["table"]) {
            p.reset_insertion_mode()
            return false
          }
          return true
        }
        "style" | "script" | "template" => return in_head_im(p)
        "input" =>
          for t in p.tok.attrs {
            if t.key == "type" && unicode_equal_fold(t.value, "hidden") {
              p.add_element()
              ignore(p.oe.pop())
              return true
            }
          }
        "form" => {
          if stack_contains(p.oe, "template") || p.form != None {
            return true
          }
          p.add_element()
          p.form = p.oe.pop()
        }
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "table" => {
          if p.pop_until(TableScope, ["table"]) {
            p.reset_insertion_mode()
          }
          return true
        }
        "body"
        | "caption"
        | "col"
        | "colgroup"
        | "html"
        | "tbody"
        | "td"
        | "tfoot"
        | "th"
        | "thead"
        | "tr" => return true
        "template" => return in_head_im(p)
        _ => ()
      }
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return true
    Eof => return in_body_im(p)
    _ => ()
  }
  p.foster_parenting = true
  let result = in_body_im(p)
  p.foster_parenting = false
  result
}

///|
fn in_caption_im(p : Parser) -> Bool {
  match p.tok.kind {
    StartTag =>
      if ["caption", "col", "colgroup", "tbody", "td", "tfoot", "thead", "tr"].contains(
          p.tok.atom,
        ) {
        if !p.pop_until(TableScope, ["caption"]) {
          return true
        }
        p.clear_active_formatting_elements()
        p.im = InTable
        return false
      }
    EndTag =>
      match p.tok.atom {
        "caption" => {
          if p.pop_until(TableScope, ["caption"]) {
            p.clear_active_formatting_elements()
            p.im = InTable
          }
          return true
        }
        "table" => {
          if !p.pop_until(TableScope, ["caption"]) {
            return true
          }
          p.clear_active_formatting_elements()
          p.im = InTable
          return false
        }
        "body"
        | "col"
        | "colgroup"
        | "html"
        | "tbody"
        | "td"
        | "tfoot"
        | "th"
        | "thead"
        | "tr" => return true
        _ => ()
      }
    _ => ()
  }
  in_body_im(p)
}

///|
fn in_column_group_im(p : Parser) -> Bool {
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
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    Doctype => return true
    StartTag =>
      match p.tok.atom {
        "html" => return in_body_im(p)
        "col" => {
          p.add_element()
          ignore(p.oe.pop())
          p.acknowledge_self_closing_tag()
          return true
        }
        "template" => return in_head_im(p)
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "colgroup" => {
          if p.top().atom == "colgroup" {
            ignore(p.oe.pop())
            p.im = InTable
          }
          return true
        }
        "col" => return true
        "template" => return in_head_im(p)
        _ => ()
      }
    Eof => return in_body_im(p)
    _ => ()
  }
  if p.top().atom != "colgroup" {
    return true
  }
  ignore(p.oe.pop())
  p.im = InTable
  false
}

///|
fn in_table_body_im(p : Parser) -> Bool {
  match p.tok.kind {
    StartTag =>
      match p.tok.atom {
        "tr" => {
          p.clear_stack_to_context(TableBodyScope)
          p.add_element()
          p.im = InRow
          return true
        }
        "td" | "th" => {
          p.parse_implied_token(StartTag, "tr", "tr")
          return false
        }
        "caption" | "col" | "colgroup" | "tbody" | "tfoot" | "thead" => {
          if p.pop_until(TableScope, ["tbody", "thead", "tfoot"]) {
            p.im = InTable
            return false
          }
          return true
        }
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "tbody" | "tfoot" | "thead" => {
          if p.element_in_scope(TableScope, [p.tok.atom]) {
            p.clear_stack_to_context(TableBodyScope)
            ignore(p.oe.pop())
            p.im = InTable
          }
          return true
        }
        "table" => {
          if p.pop_until(TableScope, ["tbody", "thead", "tfoot"]) {
            p.im = InTable
            return false
          }
          return true
        }
        "body" | "caption" | "col" | "colgroup" | "html" | "td" | "th" | "tr" =>
          return true
        _ => ()
      }
    Comment => {
      p.add_child(new_node(CommentNode, data=p.tok.data))
      return true
    }
    _ => ()
  }
  in_table_im(p)
}

///|
fn in_row_im(p : Parser) -> Bool {
  match p.tok.kind {
    StartTag =>
      match p.tok.atom {
        "td" | "th" => {
          p.clear_stack_to_context(TableRowScope)
          p.add_element()
          p.afe.push(p.marker)
          p.im = InCell
          return true
        }
        "caption" | "col" | "colgroup" | "tbody" | "tfoot" | "thead" | "tr" => {
          if p.element_in_scope(TableScope, ["tr"]) {
            p.clear_stack_to_context(TableRowScope)
            ignore(p.oe.pop())
            p.im = InTableBody
            return false
          }
          return true
        }
        _ => ()
      }
    EndTag =>
      match p.tok.atom {
        "tr" | "table" => {
          if p.element_in_scope(TableScope, ["tr"]) {
            p.clear_stack_to_context(TableRowScope)
            ignore(p.oe.pop())
            p.im = InTableBody
            return p.tok.atom == "tr"
          }
          return true
        }
        "tbody" | "tfoot" | "thead" => {
          if p.element_in_scope(TableScope, [p.tok.atom]) &&
            p.element_in_scope(TableScope, ["tr"]) {
            p.clear_stack_to_context(TableRowScope)
            ignore(p.oe.pop())
            p.im = InTableBody
            return false
          }
          return true
        }
        "body" | "caption" | "col" | "colgroup" | "html" | "td" | "th" =>
          return true
        _ => ()
      }
    _ => ()
  }
  in_table_im(p)
}

///|
fn in_cell_im(p : Parser) -> Bool {
  match p.tok.kind {
    StartTag =>
      if [
          "caption", "col", "colgroup", "tbody", "td", "tfoot", "th", "thead", "tr",
        ].contains(p.tok.atom) {
        if p.pop_until(TableScope, ["td", "th"]) {
          p.clear_active_formatting_elements()
          p.im = InRow
          return false
        }
        return true
      }
    EndTag =>
      match p.tok.atom {
        "td" | "th" => {
          if !p.pop_until(TableScope, [p.tok.atom]) {
            return true
          }
          p.clear_active_formatting_elements()
          p.im = InRow
          return true
        }
        "body" | "caption" | "col" | "colgroup" | "html" => return true
        "table" | "tbody" | "tfoot" | "thead" | "tr" => {
          if !p.element_in_scope(TableScope, [p.tok.atom]) {
            return true
          }
          if p.pop_until(TableScope, ["td", "th"]) {
            p.clear_active_formatting_elements()
          }
          p.im = InRow
          return false
        }
        _ => ()
      }
    _ => ()
  }
  in_body_im(p)
}
