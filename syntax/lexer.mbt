///|
priv struct Scanner {
  source : Array[Char]
  mut offset : Int32
  mut line : Int32
  mut column : Int32
}

///|
priv struct Token {
  kind : TokenKind
  at : Position
}

///|
priv enum TokenKind {
  Word(String)
  Number(String)
  Text(Array[TextToken])
  FilePath(Array[TextToken])
  Symbol(String)
  End
}

///|
priv enum TextToken {
  Literal(String)
  Interpolation(Array[Token])
}

///|
fn Scanner::position(self : Scanner) -> Position {
  { offset: self.offset, line: self.line, column: self.column, }
}

///|
fn Scanner::peek(self : Scanner, ahead~ : Int32 = 0) -> Char? {
  self.source.get(self.offset + ahead)
}

///|
fn Scanner::take(self : Scanner) -> Char {
  let ch = self.source[self.offset]
  self.offset += 1
  if ch == '\n' {
    self.line += 1
    self.column = 1
  } else {
    self.column += 1
  }
  ch
}

///|
fn Scanner::matches(self : Scanner, text : String) -> Bool {
  let mut ahead = 0
  for ch in text {
    if self.peek(ahead~) != Some(ch) {
      return false
    }
    ahead += 1
  }
  true
}

///|
fn Scanner::skip(self : Scanner, count : Int32) -> Unit {
  for index = 0; index < count; index = index + 1 {
    ignore(self.take())
  }
}

///|
fn digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn letter(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn name_char(ch : Char) -> Bool {
  letter(ch) || digit(ch) || ch == '_' || ch == '-' || ch == '\''
}

///|
fn path_char(ch : Char) -> Bool {
  letter(ch) || digit(ch) || ch == '_' || ch == '-' || ch == '+' || ch == '.'
}

///|
fn Scanner::read_while(self : Scanner, accept : (Char) -> Bool) -> String {
  let content = StringBuilder()
  while self.peek() is Some(ch) && accept(ch) {
    content.write_char(self.take())
  }
  content.to_string()
}

///|
fn Scanner::skip_trivia(self : Scanner) -> Unit raise Diagnostic {
  while self.peek() is Some(ch) {
    match ch {
      ' ' | '\n' | '\r' | '\t' => ignore(self.take())
      '#' => ignore(self.read_while(fn(c) { c != '\n' }))
      '/' if self.matches("/*") => {
        let start = self.position()
        self.skip(2)
        while !self.matches("*/") {
          guard self.peek() is Some(_) else {
            raise Syntax(start, "unterminated block comment")
          }
          ignore(self.take())
        }
        self.skip(2)
      }
      _ => break
    }
  }
}

///|
fn Scanner::starts_path(self : Scanner) -> Bool {
  let mut ahead = 0
  if self.peek() == Some('~') {
    ahead = 1
  }
  while self.peek(ahead~) is Some(ch) && path_char(ch) {
    ahead += 1
  }
  if self.peek(ahead~) != Some('/') {
    return false
  }
  match self.peek(ahead=ahead + 1) {
    Some('$') => self.peek(ahead=ahead + 2) == Some('{')
    Some(ch) => path_char(ch)
    None => false
  }
}

///|
fn Scanner::read_path(
  self : Scanner,
  depth : Int32,
) -> Array[TextToken] raise Diagnostic {
  let parts : Array[TextToken] = []
  let mut text = StringBuilder()
  if self.peek() == Some('~') {
    text.write_char(self.take())
  }
  while self.peek() is Some(ch) {
    if self.matches("${") {
      parts.push(Literal(text.to_string()))
      text = StringBuilder()
      parts.push(Interpolation(self.read_interpolation(depth)))
    } else if path_char(ch) || (ch == '/' && self.peek(ahead=1) != Some('/')) {
      text.write_char(self.take())
    } else {
      break
    }
  }
  if text.to_string().has_suffix("/") {
    raise Syntax(self.position(), "path has a trailing slash")
  }
  parts.push(Literal(text.to_string()))
  parts
}

///|
fn Scanner::read_number(self : Scanner) -> String {
  let number = StringBuilder()
  number.write_string(self.read_while(digit))
  if self.peek() == Some('.') && self.peek(ahead=1) is Some(ch) && digit(ch) {
    number.write_char(self.take())
    number.write_string(self.read_while(digit))
  }
  if self.peek() is Some('e' | 'E') {
    let ahead = if self.peek(ahead=1) is Some('+' | '-') { 2 } else { 1 }
    if self.peek(ahead~) is Some(ch) && digit(ch) {
      number.write_char(self.take())
      if ahead == 2 {
        number.write_char(self.take())
      }
      number.write_string(self.read_while(digit))
    }
  }
  number.to_string()
}

///|
fn Scanner::read_text(
  self : Scanner,
  depth : Int32,
) -> Array[TextToken] raise Diagnostic {
  let start = self.position()
  ignore(self.take())
  let parts : Array[TextToken] = []
  let mut text = StringBuilder()
  while self.peek() is Some(ch) {
    if self.matches("${") {
      parts.push(Literal(text.to_string()))
      text = StringBuilder()
      parts.push(Interpolation(self.read_interpolation(depth)))
    } else if ch == '"' {
      ignore(self.take())
      parts.push(Literal(text.to_string()))
      return parts
    } else if ch == '\\' {
      ignore(self.take())
      guard self.peek() is Some(escaped) else {
        raise Syntax(start, "unterminated string")
      }
      ignore(self.take())
      text.write_char(
        match escaped {
          'n' => '\n'
          'r' => '\r'
          't' => '\t'
          other => other
        },
      )
    } else {
      text.write_char(self.take())
    }
  }
  raise Syntax(start, "unterminated string")
}

///|
fn Scanner::read_interpolation(
  self : Scanner,
  depth : Int32,
) -> Array[Token] raise Diagnostic {
  let start = self.position()
  if depth >= 128 {
    raise Syntax(start, "interpolation nesting limit exceeded")
  }
  self.skip(2)
  let tokens : Array[Token] = []
  let mut braces = 0
  while true {
    let token = self.token(depth + 1)
    match token.kind {
      Symbol("}") if braces == 0 => {
        tokens.push({ kind: End, at: token.at, })
        return tokens
      }
      Symbol("{" | "${") => braces += 1
      Symbol("}") => braces -= 1
      End => raise Syntax(start, "unterminated interpolation")
      _ => ()
    }
    tokens.push(token)
  }
  abort("unreachable")
}

///|
fn Scanner::token(self : Scanner, depth : Int32) -> Token raise Diagnostic {
  self.skip_trivia()
  let at = self.position()
  guard self.peek() is Some(ch) else { return { kind: End, at, } }
  if ch == '"' {
    return { kind: Text(self.read_text(depth)), at, }
  }
  if self.matches("''") {
    return { kind: Text(self.read_indented(depth)), at, }
  }
  if ch == '<' {
    let mut i = 1
    while self.peek(ahead=i) is Some(c) && (path_char(c) || c == '/') {
      i += 1
    }
    if i > 1 && self.peek(ahead=i) == Some('>') {
      self.skip(1)
      let key = self.read_while(fn(c) { c != '>' })
      self.skip(1)
      return { kind: FilePath([Literal("<" + key + ">")]), at, }
    }
  }
  if letter(ch) {
    let mut i = 1
    while self.peek(ahead=i) is Some(c) && path_char(c) && c != '_' {
      i += 1
    }
    if self.peek(ahead=i) == Some(':') &&
      self.peek(ahead=i + 1) is Some(c) &&
      uri_char(c) {
      let uri = self.read_while(uri_char)
      return { kind: Text([Literal(uri)]), at, }
    }
  }
  if self.starts_path() {
    return { kind: FilePath(self.read_path(depth)), at, }
  }
  if digit(ch) || (ch == '.' && self.peek(ahead=1) is Some(next) && digit(next)) {
    return { kind: Number(self.read_number()), at, }
  }
  if letter(ch) || ch == '_' {
    return { kind: Word(self.read_while(name_char)), at, }
  }
  for
    symbol in [
      "...", "${", "++", "//", "==", "!=", "<=", ">=", "&&", "||", "->",
    ] {
    if self.matches(symbol) {
      self.skip(symbol.length())
      return { kind: Symbol(symbol), at, }
    }
  }
  match ch {
    '{'
    | '}'
    | '('
    | ')'
    | '['
    | ']'
    | ';'
    | ':'
    | ','
    | '.'
    | '?'
    | '@'
    | '='
    | '+'
    | '-'
    | '*'
    | '/'
    | '!'
    | '<'
    | '>' => {
      ignore(self.take())
      { kind: Symbol(ch.to_string()), at, }
    }
    _ => raise Syntax(at, "unexpected character '\{ch}'")
  }
}

///|
fn lex(source : String) -> Array[Token] raise Diagnostic {
  let scanner : Scanner = {
    source: source
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
    .iter()
    .collect(),
    offset: 0,
    line: 1,
    column: 1,
  }
  let tokens : Array[Token] = []
  while true {
    let token = scanner.token(0)
    tokens.push(token)
    if token.kind is End {
      return tokens
    }
  }
  abort("unreachable")
}

///|
// Keep interpolation tokens opaque until the common indent is known.
// An escaped newline is content and does not start a physical line.
fn Scanner::read_indented(
  self : Scanner,
  depth : Int32,
) -> Array[TextToken] raise Diagnostic {
  let at = self.position()
  self.skip(2)
  let lines : Array[(Int32, Array[TextToken])] = []
  let mut minimum = self.source.length()
  let mut first = true
  while true {
    let spaces = self.read_while(fn(c) { c == ' ' }).length()
    let tokens : Array[TextToken] = []
    let mut buf = StringBuilder()
    let mut closing = false
    while true {
      guard self.peek() is Some(ch) else {
        raise Syntax(at, "unterminated indented string")
      }
      if ch == '\n' {
        self.skip(1)
        break
      } else if self.matches("'''") {
        self.skip(3)
        buf.write_string("''")
      } else if self.matches("''$") {
        self.skip(3)
        buf.write_char('$')
      } else if self.matches("''\\") {
        self.skip(3)
        guard self.peek() is Some(_) else {
          raise Syntax(at, "incomplete escape")
        }
        buf.write_char(
          match self.take() {
            'n' => '\n'
            'r' => '\r'
            't' => '\t'
            c => c
          },
        )
      } else if self.matches("''") {
        self.skip(2)
        closing = true
        break
      } else if self.matches("${") {
        tokens.push(Literal(buf.to_string()))
        buf = StringBuilder()
        tokens.push(Interpolation(self.read_interpolation(depth)))
      } else {
        buf.write_char(self.take())
      }
    }
    let rest = buf.to_string()
    let blank = tokens.is_empty() && rest.is_empty()
    if !blank {
      minimum = minimum.min(spaces)
    }
    if !blank || (!first && !closing) {
      tokens.push(Literal(rest))
      if !closing {
        tokens.push(Literal("\n"))
      }
      lines.push((spaces, tokens))
    }
    if closing {
      break
    }
    first = false
  }
  let parts : Array[TextToken] = []
  let mut text = StringBuilder()
  for line in lines {
    let (spaces, tokens) = line
    for _ in minimum..<spaces {
      text.write_char(' ')
    }
    for part in tokens {
      match part {
        Literal(s) => text.write_string(s)
        Interpolation(_) => {
          parts.push(Literal(text.to_string()))
          text = StringBuilder()
          parts.push(part)
        }
      }
    }
  }
  parts.push(Literal(text.to_string()))
  parts
}

///|
fn uri_char(c : Char) -> Bool {
  path_char(c) || "!$%&'*,:=@~/?#".contains_char(c)
}
