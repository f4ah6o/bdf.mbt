///|
priv struct Atom {
  symbol : Char
  mut superscript : Array[Atom]?
  mut subscript : Array[Atom]?
}

///|
fn atom(symbol : Char) -> Atom {
  { symbol, superscript: None, subscript: None, }
}

///|
fn is_glyph(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9')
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
fn Parser::script(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  guard depth <= MAX_SCRIPT_DEPTH else {
    raise FormulaError("script nesting exceeds 4")
  }
  match self.peek() {
    Some('{') => {
      self.pos += 1
      let contents = self.sequence(depth)
      guard self.peek() is Some('}') else {
        raise FormulaError("missing closing script brace")
      }
      self.pos += 1
      contents
    }
    Some(ch) if is_glyph(ch) => {
      self.pos += 1
      [atom(ch)]
    }
    _ => raise FormulaError("expected a script glyph or group")
  }
}

///|
fn Parser::sequence(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  let atoms : Array[Atom] = []
  let mut expects_glyph = true
  while true {
    match self.peek() {
      None | Some('}') => break
      Some('+') if !expects_glyph => {
        self.pos += 1
        atoms.push(atom('+'))
        expects_glyph = true
      }
      Some(ch) if is_glyph(ch) => {
        self.pos += 1
        let a = atom(ch)
        while self.peek() is Some('^' | '_') {
          let which = self.input[self.pos]
          self.pos += 1
          if which == '^' {
            guard a.superscript is None else {
              raise FormulaError("duplicate superscript")
            }
            a.superscript = Some(self.script(depth + 1))
          } else {
            guard a.subscript is None else {
              raise FormulaError("duplicate subscript")
            }
            a.subscript = Some(self.script(depth + 1))
          }
        }
        atoms.push(a)
        expects_glyph = false
      }
      _ => raise FormulaError("unsupported formula syntax")
    }
  }
  guard !expects_glyph else { raise FormulaError("expected a glyph") }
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
    raise FormulaError("unexpected closing brace")
  }
  atoms
}
