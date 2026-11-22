///|
priv enum AtomKind {
  Symbol(Char, Bool)
  Group(Char, Char, Array[Atom], Bool)
  Frac(Array[Atom], Array[Atom])
  Sqrt(Array[Atom]?, Array[Atom])
  LargeOp(Char)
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
fn large_op_char(cmd : String) -> Char? {
  match cmd {
    "sum" => Some('\u2211')
    "prod" => Some('\u220f')
    "int" => Some('\u222b')
    _ => None
  }
}

///|
fn command_symbol(cmd : String) -> (Char, Bool)? {
  match cmd {
    "cdot" => Some(('\u22c5', true))
    "times" => Some(('\u00d7', true))
    "pm" => Some(('\u00b1', true))
    "le" | "leq" => Some(('\u2264', true))
    "ge" | "geq" => Some(('\u2265', true))
    "neq" | "ne" => Some(('\u2260', true))
    "approx" => Some(('\u2248', true))
    "to" | "rightarrow" => Some(('\u2192', true))
    "alpha" => Some(('α', false))
    "beta" => Some(('β', false))
    "gamma" => Some(('γ', false))
    "delta" => Some(('δ', false))
    "epsilon" | "varepsilon" => Some(('ε', false))
    "theta" => Some(('θ', false))
    "lambda" => Some(('λ', false))
    "mu" => Some(('μ', false))
    "pi" => Some(('π', false))
    "sigma" => Some(('σ', false))
    "phi" | "varphi" => Some(('φ', false))
    "omega" => Some(('ω', false))
    "Delta" => Some(('Δ', false))
    "Sigma" => Some(('Σ', false))
    "Omega" => Some(('Ω', false))
    "infty" => Some(('∞', false))
    "partial" => Some(('∂', false))
    _ => None
  }
}

///|
fn is_relational_op(ch : Char) -> Bool {
  ch == '=' ||
  ch == '<' ||
  ch == '>' ||
  ch == '\u2264' ||
  ch == '\u2265' ||
  ch == '\u2260' ||
  ch == '\u2248' ||
  ch == '\u2192'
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
fn Parser::peek_is_right_command(self : Parser) -> Bool {
  let saved = self.pos
  let matched = match self.peek() {
    Some('\\') => {
      let start = self.pos + 1
      let word : Array[Char] = ['r', 'i', 'g', 'h', 't']
      if start + word.length() <= self.input.length() {
        let mut ok = true
        for i in 0..<word.length() {
          if self.input[start + i] != word[i] {
            ok = false
            break
          }
        }
        if ok {
          match self.input.get(start + word.length()) {
            Some(next) => !is_ascii_letter(next)
            None => true
          }
        } else {
          false
        }
      } else {
        false
      }
    }
    _ => false
  }
  self.pos = saved
  matched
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
fn Parser::bracketed_group(
  self : Parser,
  depth : Int32,
) -> Array[Atom] raise FormulaError {
  guard depth <= MAX_SCRIPT_DEPTH else {
    raise FormulaError("script nesting exceeds 4")
  }
  guard self.peek() is Some('[') else {
    raise FormulaError("expected opening bracket")
  }
  self.pos += 1
  let contents = self.sequence(depth)
  guard self.peek() is Some(']') else {
    raise FormulaError("missing closing bracket")
  }
  self.pos += 1
  contents
}

///|
fn Parser::read_delimiter(
  self : Parser,
  is_open : Bool,
) -> Char raise FormulaError {
  match self.peek() {
    Some('(' | '[' | '|' as ch) if is_open => {
      self.pos += 1
      ch
    }
    Some(')' | ']' | '|' as ch) if !is_open => {
      self.pos += 1
      ch
    }
    _ => raise FormulaError("expected delimiter")
  }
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
    Some('\\') => {
      self.pos += 1
      let cmd = self.command()
      match command_symbol(cmd) {
        Some((ch, false)) => [symbol_atom(ch)]
        _ => raise FormulaError("expected a script glyph or group")
      }
    }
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
  stop_on_right~ : Bool = false,
) -> Array[Atom] raise FormulaError {
  let atoms : Array[Atom] = []
  let mut expects_operand = true
  let mut allow_unary_minus = true
  while true {
    if stop_on_right && self.peek_is_right_command() {
      break
    }
    match self.peek() {
      None | Some('}' | ')' | ']') => break
      Some('-') if expects_operand && allow_unary_minus => {
        self.pos += 1
        atoms.push(symbol_atom('-', is_binary_op=false))
        allow_unary_minus = false
      }
      Some('+' | '-' | '=' | '<' | '>' as ch) if !expects_operand => {
        self.pos += 1
        atoms.push(symbol_atom(ch, is_binary_op=true))
        expects_operand = true
        allow_unary_minus = is_relational_op(ch)
      }
      Some(',') if !expects_operand => {
        self.pos += 1
        atoms.push(symbol_atom(',', is_binary_op=false))
        expects_operand = true
        allow_unary_minus = true
      }
      Some('.') if !expects_operand => {
        self.pos += 1
        atoms.push(symbol_atom('.', is_binary_op=false))
        expects_operand = true
        allow_unary_minus = false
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
        let a = {
          kind: Group('(', ')', inner, false),
          superscript: None,
          subscript: None,
        }
        self.parse_scripts(a, depth)
        atoms.push(a)
        expects_operand = false
        allow_unary_minus = false
      }
      Some('[') => {
        guard depth + 1 <= MAX_SCRIPT_DEPTH else {
          raise FormulaError("script nesting exceeds 4")
        }
        self.pos += 1
        let inner = self.sequence(depth + 1)
        guard self.peek() is Some(']') else {
          raise FormulaError("missing closing bracket")
        }
        self.pos += 1
        let a = {
          kind: Group('[', ']', inner, false),
          superscript: None,
          subscript: None,
        }
        self.parse_scripts(a, depth)
        atoms.push(a)
        expects_operand = false
        allow_unary_minus = false
      }
      Some('\\') => {
        self.pos += 1
        let cmd = self.command()
        if cmd == "frac" {
          let num = self.braced_group(depth + 1)
          let den = self.braced_group(depth + 1)
          let a = { kind: Frac(num, den), superscript: None, subscript: None, }
          self.parse_scripts(a, depth)
          atoms.push(a)
          expects_operand = false
          allow_unary_minus = false
        } else if cmd == "sqrt" {
          guard depth + 1 <= MAX_SCRIPT_DEPTH else {
            raise FormulaError("script nesting exceeds 4")
          }
          let idx = if self.peek() is Some('[') {
            Some(self.bracketed_group(depth + 1))
          } else {
            None
          }
          let radicand = self.braced_group(depth + 1)
          let a = {
            kind: Sqrt(idx, radicand),
            superscript: None,
            subscript: None,
          }
          self.parse_scripts(a, depth)
          atoms.push(a)
          expects_operand = false
          allow_unary_minus = false
        } else if cmd == "left" {
          guard depth + 1 <= MAX_SCRIPT_DEPTH else {
            raise FormulaError("script nesting exceeds 4")
          }
          let open_ch = self.read_delimiter(true)
          let inner = self.sequence(depth + 1, stop_on_right=true)
          guard self.peek() is Some('\\') else {
            raise FormulaError("expected \\right delimiter")
          }
          self.pos += 1
          guard self.command() == "right" else {
            raise FormulaError("expected \\right delimiter")
          }
          let close_ch = self.read_delimiter(false)
          let a = {
            kind: Group(open_ch, close_ch, inner, true),
            superscript: None,
            subscript: None,
          }
          self.parse_scripts(a, depth)
          atoms.push(a)
          expects_operand = false
          allow_unary_minus = false
        } else if cmd == "right" {
          raise FormulaError("unexpected \\right")
        } else if large_op_char(cmd) is Some(op_ch) {
          let a = { kind: LargeOp(op_ch), superscript: None, subscript: None, }
          self.parse_scripts(a, depth)
          atoms.push(a)
          expects_operand = false
          allow_unary_minus = false
        } else {
          match command_symbol(cmd) {
            Some((ch, true)) => {
              guard !expects_operand else {
                raise FormulaError("expected a glyph")
              }
              atoms.push(symbol_atom(ch, is_binary_op=true))
              expects_operand = true
              allow_unary_minus = is_relational_op(ch)
            }
            Some((ch, false)) => {
              let a = symbol_atom(ch)
              self.parse_scripts(a, depth)
              atoms.push(a)
              expects_operand = false
              allow_unary_minus = false
            }
            None => raise FormulaError("unsupported formula syntax")
          }
        }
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
