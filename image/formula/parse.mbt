///|
priv enum AtomKind {
  Symbol(Char, Bool)
  Group(Array[Atom])
  Frac(Array[Atom], Array[Atom])
}

///|
priv struct Atom {
  kind : AtomKind
  mut superscript : Array[Atom]?
  mut subscript : Array[Atom]?
}

///|
fn symbol_atom(ch : Char, is_binary_op~ : Bool = false) -> Atom {
  { kind: Symbol(ch, is_binary_op), superscript: None, subscript: None, }
}

///|
fn is_glyph(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9')
}

///|
fn is_ascii_letter(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
priv struct Parser {
  input : Array[Char]
  mut pos : Int32
}

///|
fn Parser::peek(self : Parser) -> Char? {
  while self.input.get(self.pos) is Some(' ' | '\t' | '\r' | '\n') {
    self.pos += 1
  }
  self.input.get(self.pos)
}

///|
const MAX_SCRIPT_DEPTH : Int32 = 4

///|
fn Parser::command(self : Parser) -> String {
  let out = StringBuilder()
  while self.input.get(self.pos) is Some(ch) && is_ascii_letter(ch) {
    out.write_char(ch)
    self.pos += 1
  }
  out.to_string()
}

///|
fn Parser::braced_group(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  guard depth <= MAX_SCRIPT_DEPTH else {
    raise FormulaError("script nesting exceeds 4")
  }
  guard self.peek() is Some('{') else {
    raise FormulaError("expected opening brace")
  }
  self.pos += 1
  let contents = self.sequence(depth)
  guard self.peek() is Some('}') else {
    raise FormulaError("missing closing brace")
  }
  self.pos += 1
  contents
}

///|
fn Parser::script(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  guard depth <= MAX_SCRIPT_DEPTH else {
    raise FormulaError("script nesting exceeds 4")
  }
  match self.peek() {
    Some('{') => self.braced_group(depth)
    Some(ch) if is_glyph(ch) => {
      self.pos += 1
      [symbol_atom(ch)]
    }
    _ => raise FormulaError("expected a script glyph or group")
  }
}

///|
fn Parser::parse_scripts(
  self : Parser,
  atom : Atom,
  depth : Int32,
) -> Unit raise FormulaError {
  while self.peek() is Some('^' | '_') {
    let which = self.input[self.pos]
    self.pos += 1
    if which == '^' {
      guard atom.superscript is None else {
        raise FormulaError("duplicate superscript")
      }
      atom.superscript = Some(self.script(depth + 1))
    } else {
      guard atom.subscript is None else {
        raise FormulaError("duplicate subscript")
      }
      atom.subscript = Some(self.script(depth + 1))
    }
  }
}

///|
fn Parser::sequence(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  let atoms : Array[Atom] = []
  let mut expects_operand = true
  let mut allow_unary_minus = true
  while true {
    match self.peek() {
      None | Some('}' | ')') => break
      Some('-') if expects_operand && allow_unary_minus => {
        self.pos += 1
        atoms.push(symbol_atom('-', is_binary_op=false))
        allow_unary_minus = false
      }
      Some('+' | '-' | '=' as ch) if !expects_operand => {
        self.pos += 1
        atoms.push(symbol_atom(ch, is_binary_op=true))
        expects_operand = true
        allow_unary_minus = ch == '='
      }
      Some('(') => {
        guard depth + 1 <= MAX_SCRIPT_DEPTH else {
          raise FormulaError("script nesting exceeds 4")
        }
        self.pos += 1
        let inner = self.sequence(depth + 1)
        guard self.peek() is Some(')') else {
          raise FormulaError("missing closing parenthesis")
        }
        self.pos += 1
        let a = { kind: Group(inner), superscript: None, subscript: None, }
        self.parse_scripts(a, depth)
        atoms.push(a)
        expects_operand = false
        allow_unary_minus = false
      }
      Some('\\') => {
        self.pos += 1
        let cmd = self.command()
        guard cmd == "frac" else {
          raise FormulaError("unsupported formula syntax")
        }
        let num = self.braced_group(depth + 1)
        let den = self.braced_group(depth + 1)
        let a = { kind: Frac(num, den), superscript: None, subscript: None, }
        self.parse_scripts(a, depth)
        atoms.push(a)
        expects_operand = false
        allow_unary_minus = false
      }
      Some(ch) if is_glyph(ch) => {
        self.pos += 1
        let a = symbol_atom(ch)
        self.parse_scripts(a, depth)
        atoms.push(a)
        expects_operand = false
        allow_unary_minus = false
      }
      _ => raise FormulaError("unsupported formula syntax")
    }
  }
  guard !expects_operand else { raise FormulaError("expected a glyph") }
  atoms
}

///|
fn parse(input : String) -> Array[Atom] raise FormulaError {
  guard input.length() <= 256 else {
    raise FormulaError("formula exceeds 256 characters")
  }
  let parser : Parser = { input: input.iter().collect(), pos: 0, }
  let atoms = parser.sequence(0)
  guard parser.peek() is None else {
    raise FormulaError("unexpected closing delimiter")
  }
  atoms
}
