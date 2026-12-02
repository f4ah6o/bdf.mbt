// Go Authors BSD; Bytes-input tree entry port of pinned htmlro/parse.go.

///|
fn run_mode(p : Parser, mode : InsertionMode) -> Bool {
  match mode {
    Initial => initial_im(p)
    BeforeHtml => before_html_im(p)
    BeforeHead => before_head_im(p)
    InHead => in_head_im(p)
    InHeadNoscript => in_head_noscript_im(p)
    AfterHead => after_head_im(p)
    InBody => in_body_im(p)
    TextMode => text_im(p)
    InTable => in_table_im(p)
    InCaption => in_caption_im(p)
    InColumnGroup => in_column_group_im(p)
    InTableBody => in_table_body_im(p)
    InRow => in_row_im(p)
    InCell => in_cell_im(p)
    InTemplate => in_template_im(p)
    AfterBody => after_body_im(p)
    InFrameset => in_frameset_im(p)
    AfterFrameset => after_frameset_im(p)
    AfterAfterBody => after_after_body_im(p)
    AfterAfterFrameset => after_after_frameset_im(p)
    IgnoreRemaining => ignore_remaining_im(p)
  }
}

///|
fn new_parser(
  r : Reader,
  max_depth : Int32,
  no_scripting : Bool,
  fragment : Bool,
  context : Node?,
) -> Parser {
  {
    r,
    tok: token(NoToken),
    has_self_closing_token: false,
    max_depth: if max_depth <= 0 {
      512
    } else {
      max_depth
    },
    error: None,
    text_node: None,
    text_buf: [],
    doc: new_node(Document),
    oe: [],
    afe: [],
    marker: new_node(ScopeMarker),
    head: None,
    form: None,
    scripting: !no_scripting,
    frameset_ok: true,
    template_stack: [],
    im: Initial,
    original_im: None,
    foster_parenting: false,
    quirks: false,
    fragment,
    context,
  }
}

///|
fn Parser::parse_implied_token(
  p : Parser,
  kind : Kind,
  atom : String,
  data : String,
) -> Unit {
  let real = p.tok
  let self_closing = p.has_self_closing_token
  p.tok = token(kind, atom~, data~)
  p.has_self_closing_token = false
  p.parse_current_token()
  p.tok = real
  p.has_self_closing_token = self_closing
}

///|
fn Parser::parse_current_token(p : Parser) -> Unit {
  if p.tok.kind == SelfClosingTag {
    p.has_self_closing_token = true
    p.tok.kind = StartTag
  }
  let mut consumed = false
  while !consumed {
    consumed = if p.in_foreign_content() {
      parse_foreign_content(p)
    } else {
      run_mode(p, p.im)
    }
  }
  p.has_self_closing_token = false
}

///|
fn Parser::read_token(p : Parser, kind : Kind) -> Unit {
  p.tok = token(kind)
  match kind {
    StartTag | SelfClosingTag | EndTag => {
      p.tok.data = @utf8.decode_lossy(p.r.name(), ignore_bom=false)
      p.tok.atom = atom_lookup(p.tok.data)
      if kind != EndTag {
        while p.r.next_attr() is Some((name, value)) {
          p.tok.attrs.push({
            namespace_uri: "",
            key: @utf8.decode_lossy(name, ignore_bom=false),
            value: value.to_string(),
          })
        }
      }
    }
    Text => p.tok.text = p.r.text().decode()
    Comment | Doctype => p.tok.data = p.r.text().to_string()
    _ => ()
  }
}

///|
fn Parser::parse(p : Parser) -> ParseError? {
  while true {
    p.r.allow_cdata(p.oe.last().map(n => n.namespace_uri != "").unwrap_or(false))
    let kind = match p.r.next() {
      Ok(k) => k
      Err(_) => return Some(TokenTooLarge)
    }
    p.read_token(kind)
    p.parse_current_token()
    if p.error != None {
      return p.error
    }
    if kind == Eof {
      break
    }
  }
  p.flush_text()
  None
}

///|
/// Parse UTF-8 bytes into a read-only tree. Invalid UTF-8 is rejected, not repaired.
pub fn parse_bytes(
  data : Bytes,
  max_depth~ : Int32 = 512,
  max_token_bytes~ : Int32 = 0,
  no_scripting~ : Bool = false,
) -> Result[Node, ParseError] {
  if (try {
      ignore(@utf8.decode(data, ignore_bom=false))
      false
    } catch {
      _ => true
    }) {
    return Err(InvalidUtf8)
  }
  let p = new_parser(
    Reader::new(data, max_token_bytes~),
    max_depth,
    no_scripting,
    false,
    None,
  )
  match p.parse() {
    Some(e) => Err(e)
    None => Ok(p.doc)
  }
}

///|
/// Parse inner HTML without modifying context or its ancestors. A missing
/// context returns the artificial document's children, matching pinned upstream.
pub fn parse_fragment(
  data : Bytes,
  context~ : Node? = None,
  max_depth~ : Int32 = 512,
  max_token_bytes~ : Int32 = 0,
  no_scripting~ : Bool = false,
) -> Result[Array[Node], ParseError] {
  if (try {
      ignore(@utf8.decode(data, ignore_bom=false))
      false
    } catch {
      _ => true
    }) {
    return Err(InvalidUtf8)
  }
  if context is Some(n) &&
    (n.node_type != Element || n.atom != atom_lookup(n.data)) {
    return Err(InvalidContext)
  }
  let raw = match context {
    Some(n) => if n.namespace_uri == "" { n.atom } else { "" }
    None => ""
  }
  let p = new_parser(
    Reader::new(data, max_token_bytes~, fragment=raw),
    max_depth,
    no_scripting,
    true,
    context,
  )
  let root = new_node(Element, data="html", atom="html")
  p.doc.append_child(root)
  p.oe.push(root)
  if context is Some(n) && n.atom == "template" {
    p.template_stack.push(InTemplate)
  }
  p.reset_insertion_mode()
  let mut ancestor = context
  while ancestor is Some(n) {
    if n.node_type == Element && n.atom == "form" {
      p.form = Some(n)
      break
    }
    ancestor = n.parent_node
  }
  if p.parse() is Some(e) {
    return Err(e)
  }
  let parent = if context == None { p.doc } else { root }
  let out = []
  while parent.first_child is Some(c) {
    parent.remove_child(c)
    out.push(c)
  }
  Ok(out)
}
