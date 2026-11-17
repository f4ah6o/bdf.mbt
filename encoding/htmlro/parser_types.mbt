// Port of pinned shibukawa/bdf parse.go. See LICENSE.

///|
#derive(Eq, Debug)
pub enum ParseError {
  TokenTooLarge
  TooDeep
  InvalidContext
  InvalidUtf8
  InternalError
}

///|
#derive(Eq)
priv enum Scope {
  DefaultScope
  ListItemScope
  ButtonScope
  TableScope
  TableRowScope
  TableBodyScope
}

///|
#derive(Eq)
priv enum InsertionMode {
  Initial
  BeforeHtml
  BeforeHead
  InHead
  InHeadNoscript
  AfterHead
  InBody
  TextMode
  InTable
  InCaption
  InColumnGroup
  InTableBody
  InRow
  InCell
  InTemplate
  AfterBody
  InFrameset
  AfterFrameset
  AfterAfterBody
  AfterAfterFrameset
  IgnoreRemaining
}

///|
struct Token {
  mut kind : Kind
  mut atom : String
  mut data : String
  mut text : Bytes
  attrs : Array[Attribute]
}

///|
fn token(
  kind : Kind,
  atom~ : String = "",
  data~ : String = "",
  text~ : Bytes = b"",
  attrs~ : Array[Attribute] = [],
) -> Token {
  { kind, atom, data, text, attrs, }
}

///|
struct Parser {
  r : Reader
  mut tok : Token
  mut has_self_closing_token : Bool
  max_depth : Int32
  mut error : ParseError?
  mut text_node : Node?
  text_buf : Array[Byte]
  doc : Node
  oe : Array[Node]
  afe : Array[Node]
  marker : Node
  mut head : Node?
  mut form : Node?
  scripting : Bool
  mut frameset_ok : Bool
  template_stack : Array[InsertionMode]
  mut im : InsertionMode
  mut original_im : InsertionMode?
  mut foster_parenting : Bool
  mut quirks : Bool
  fragment : Bool
  context : Node?
}

///|
fn Parser::top(p : Parser) -> Node {
  p.oe.last().unwrap_or(p.doc)
}
