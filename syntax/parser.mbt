///|
priv struct Parser {
  tokens : Array[Token]
  mut cursor : Int32
  mut depth : Int32
}

///|
fn Parser::current(self : Parser) -> Token {
  self.tokens[self.cursor]
}

///|
fn Parser::peek(self : Parser, distance : Int32) -> TokenKind {
  match self.tokens.get(self.cursor + distance) {
    Some(token) => token.kind
    None => End
  }
}

///|
fn Parser::advance(self : Parser) -> Token {
  let token = self.current()
  if !(token.kind is End) {
    self.cursor += 1
  }
  token
}

///|
fn Parser::eat_symbol(self : Parser, symbol : String) -> Bool {
  if self.current().kind is Symbol(value) && value == symbol {
    ignore(self.advance())
    true
  } else {
    false
  }
}

///|
fn Parser::eat_word(self : Parser, word : String) -> Bool {
  if self.current().kind is Word(value) && value == word {
    ignore(self.advance())
    true
  } else {
    false
  }
}

///|
fn Parser::expect_symbol(
  self : Parser,
  symbol : String,
) -> Unit raise Diagnostic {
  if !self.eat_symbol(symbol) {
    raise Syntax(self.current().at, "expected '\{symbol}'")
  }
}

///|
fn Parser::expect_word(self : Parser, word : String) -> Unit raise Diagnostic {
  if !self.eat_word(word) {
    raise Syntax(self.current().at, "expected '\{word}'")
  }
}

///|
fn Parser::identifier(self : Parser) -> String raise Diagnostic {
  let token = self.advance()
  match token.kind {
    Word(name) => name
    _ => raise Syntax(token.at, "expected an identifier")
  }
}

///|
fn binary_power(operator : String) -> Int32 {
  match operator {
    "->" => 10
    "||" => 15
    "&&" => 20
    "==" | "!=" => 25
    "<" | "<=" | ">" | ">=" => 30
    "//" => 35
    "+" | "-" => 45
    "*" | "/" => 50
    "++" => 55
    _ => -1
  }
}

///|
fn starts_argument(kind : TokenKind) -> Bool {
  match kind {
    Word("then" | "else" | "in" | "inherit" | "if" | "let" | "with" | "assert") =>
      false
    Word(_) | Number(_) | Text(_) | FilePath(_) | Symbol("(" | "[" | "{") =>
      true
    _ => false
  }
}

///|
fn Parser::expression(self : Parser, minimum : Int32) -> Expr raise Diagnostic {
  if self.depth >= 192 {
    raise Syntax(self.current().at, "expression nesting limit exceeded")
  }
  self.depth += 1
  defer {
    self.depth -= 1
  }
  if self.current().kind is Word("or") && minimum != 81 {
    raise Syntax(self.current().at, "unexpected 'or' outside an application")
  }
  let mut left = self.prefix()
  let mut previous_non_associative = -1
  while true {
    let at = left.at
    match self.current().kind {
      Symbol(".") if minimum <= 90 => {
        ignore(self.advance())
        let path = self.attr_path()
        let fallback = if self.eat_word("or") {
          Some(self.expression(90))
        } else {
          None
        }
        left = { at, kind: Select(left, path, fallback), }
      }
      kind if minimum <= 80 && starts_argument(kind) =>
        left = { at, kind: Apply(left, self.expression(81)), }
      Symbol("?") if minimum <= 60 => {
        let question = self.advance()
        if previous_non_associative == 60 {
          raise Syntax(
            question.at,
            "attribute tests require parentheses when chained",
          )
        }
        left = { at, kind: HasAttr(left, self.attr_path()), }
        previous_non_associative = 60
      }
      Symbol(operator) if binary_power(operator) >= minimum => {
        let token = self.advance()
        let power = binary_power(operator)
        if previous_non_associative == power {
          raise Syntax(
            token.at,
            "comparison operators require parentheses when chained",
          )
        }
        let right_power = match operator {
          "->" | "++" | "//" => power
          _ => power + 1
        }
        let right = self.expression(right_power)
        left = { at, kind: Binary(operator, left, right), }
        if power == 25 || power == 30 {
          previous_non_associative = power
        }
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::pattern_ahead(self : Parser) -> Bool {
  let mut nesting = 0
  for index = self.cursor; index < self.tokens.length(); index = index + 1 {
    match self.tokens[index].kind {
      Symbol("{" | "${") => nesting += 1
      Symbol("}") => {
        nesting -= 1
        if nesting == 0 {
          let distance = index - self.cursor
          return self.peek(distance + 1) is Symbol(":") ||
            (
              self.peek(distance + 1) is Symbol("@") &&
              self.peek(distance + 2) is Word(_) &&
              self.peek(distance + 3) is Symbol(":")
            )
        }
      }
      _ => ()
    }
  }
  false
}

///|
fn Parser::pattern(
  self : Parser,
  leading_name : String?,
) -> Parameter raise Diagnostic {
  self.expect_symbol("{")
  let formals : Array[Formal] = []
  let names : Map[String, Bool] = Map([])
  let mut ellipsis = false
  while !self.eat_symbol("}") {
    if self.eat_symbol("...") {
      ellipsis = true
      self.expect_symbol("}")
      break
    }
    let at = self.current().at
    let name = self.identifier()
    if names.contains(name) {
      raise Syntax(at, "duplicate formal parameter '\{name}'")
    }
    names[name] = true
    let default_value = if self.eat_symbol("?") {
      Some(self.expression(0))
    } else {
      None
    }
    formals.push({ at, name, default_value, })
    if !self.eat_symbol(",") {
      self.expect_symbol("}")
      break
    }
  }
  let at = self.current().at
  let whole = if self.eat_symbol("@") {
    if leading_name is Some(_) {
      raise Syntax(at, "argument pattern has two aliases")
    }
    Some(self.identifier())
  } else {
    leading_name
  }
  if whole is Some(name) && names.contains(name) {
    raise Syntax(at, "argument alias '\{name}' duplicates a formal parameter")
  }
  self.expect_symbol(":")
  Pattern(formals, ellipsis, whole)
}

///|
fn Parser::prefix(self : Parser) -> Expr raise Diagnostic {
  let token = self.current()
  let at = token.at
  if token.kind is Symbol("{") && self.pattern_ahead() {
    let parameter = self.pattern(None)
    return { at, kind: Lambda(parameter, self.expression(0)), }
  }
  ignore(self.advance())
  let kind : ExprKind = match token.kind {
    Word("if") => {
      let condition = self.expression(0)
      self.expect_word("then")
      let yes = self.expression(0)
      self.expect_word("else")
      If(condition, yes, self.expression(0))
    }
    Word("assert") => {
      let condition = self.expression(0)
      self.expect_symbol(";")
      Assert(condition, self.expression(0))
    }
    Word("with") => {
      let scope = self.expression(0)
      self.expect_symbol(";")
      With(scope, self.expression(0))
    }
    Word("let") =>
      if self.eat_symbol("{") {
        let scope : Expr = { at, kind: AttrSet(true, self.bindings("}")), }
        Select(scope, [literal_name(at, "body")], None)
      } else {
        let bindings = self.bindings("in")
        Let(bindings, self.expression(0))
      }
    Word("rec") => {
      self.expect_symbol("{")
      AttrSet(true, self.bindings("}"))
    }
    Word("true") => Bool(true)
    Word("false") => Bool(false)
    Word("null") => Null
    Word("then" | "else" | "in" | "inherit") =>
      raise Syntax(at, "expected an expression")
    Word(name) =>
      if self.eat_symbol(":") {
        Lambda(Identifier(name), self.expression(0))
      } else if self.eat_symbol("@") {
        let parameter = self.pattern(Some(name))
        Lambda(parameter, self.expression(0))
      } else {
        Variable(name)
      }
    Number(number) => Number(number)
    Text(parts) => Text(parse_fragments(parts, self.depth))
    FilePath(parts) => FilePath(parse_fragments(parts, self.depth))
    Symbol("{") => AttrSet(false, self.bindings("}"))
    Symbol("(") => {
      let inner = self.expression(0)
      self.expect_symbol(")")
      return inner
    }
    Symbol("[") => {
      let items = []
      while !self.eat_symbol("]") {
        if !starts_argument(self.current().kind) {
          raise Syntax(self.current().at, "expected a list item or ']'")
        }
        items.push(self.expression(90))
      }
      List(items)
    }
    Symbol("-") => Unary("-", self.expression(70))
    Symbol("!") => Unary("!", self.expression(40))
    _ => raise Syntax(at, "expected an expression")
  }
  { at, kind, }
}

///|
fn Parser::attr_name(self : Parser) -> Expr raise Diagnostic {
  let token = self.advance()
  match token.kind {
    Word(name) => literal_name(token.at, name)
    Text(parts) =>
      { at: token.at, kind: Text(parse_fragments(parts, self.depth)), }
    Symbol("${") => {
      let value = self.expression(0)
      self.expect_symbol("}")
      value
    }
    _ => raise Syntax(token.at, "expected an attribute name")
  }
}

///|
fn Parser::attr_path(self : Parser) -> Array[Expr] raise Diagnostic {
  let path = [self.attr_name()]
  while self.eat_symbol(".") {
    if path.length() >= 128 {
      raise Syntax(self.current().at, "attribute path nesting limit exceeded")
    }
    path.push(self.attr_name())
  }
  path
}

///|
fn Parser::bindings(
  self : Parser,
  end : String,
) -> Array[Binding] raise Diagnostic {
  let bindings = []
  while !(self.eat_symbol(end) || self.eat_word(end)) {
    let at = self.current().at
    if self.eat_word("inherit") {
      let source = if self.eat_symbol("(") {
        let source = self.expression(0)
        self.expect_symbol(")")
        Some(source)
      } else {
        None
      }
      let names = []
      while !self.eat_symbol(";") {
        let name = self.attr_name()
        match name.kind {
          Text([Literal(value)]) => names.push(value)
          _ => raise Syntax(name.at, "inherit expects a static attribute name")
        }
      }
      bindings.push(Inherit(at, source, names))
    } else {
      let path = self.attr_path()
      self.expect_symbol("=")
      let value = self.expression(0)
      self.expect_symbol(";")
      bindings.push(Assign(at, path, value))
    }
  }
  merge_bindings(bindings, 0)
}

///|
fn parse_fragments(
  tokens : Array[TextToken],
  depth : Int32,
) -> Array[Fragment] raise Diagnostic {
  let parts : Array[Fragment] = []
  for token in tokens {
    match token {
      Literal(text) => parts.push(Literal(text))
      Interpolation(inner) =>
        parts.push(Interpolation(parse_tokens(inner, depth)))
    }
  }
  parts
}

///|
fn parse_tokens(tokens : Array[Token], depth : Int32) -> Expr raise Diagnostic {
  let parser : Parser = { tokens, cursor: 0, depth, }
  let expr = parser.expression(0)
  if !(parser.current().kind is End) {
    raise Syntax(parser.current().at, "unexpected token after expression")
  }
  expr
}

///|
pub fn parse(source : String) -> Expr raise Diagnostic {
  let root = parse_tokens(lex(source), 0)
  check_tree_depth(root)
  root
}
