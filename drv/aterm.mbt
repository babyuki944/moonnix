///|
/// The four fields of an output entry in a Derive term.
#derive(ToJson)
pub struct Output {
  path : String
  algorithm : String
  hash : String
}

///|
#derive(ToJson)
pub struct Derivation {
  outputs : Map[String, Output]
  inputDrvs : Map[String, Array[String]]
  inputSrcs : Array[String]
  system : String
  builder : String
  args : Array[String]
  env : Map[String, String]
}

///|
pub(all) suberror ParseError {
  InvalidTerm(Int32, String)
}

///|
pub impl Show for ParseError with fn output(self, logger) {
  let InvalidTerm(offset, reason) = self
  logger.write_string("ATerm offset \{offset}: \{reason}")
}

///|
priv struct Reader {
  chars : Array[Char]
  mut i : Int32
}

///|
fn Reader::eat(self : Reader, c : Char) -> Bool {
  while self.chars.get(self.i) is Some(' ' | '\n' | '\r' | '\t') {
    self.i += 1
  }
  if self.chars.get(self.i) != Some(c) {
    return false
  }
  self.i += 1
  true
}

///|
fn Reader::need(self : Reader, c : Char) -> Unit raise ParseError {
  if !self.eat(c) {
    raise InvalidTerm(self.i, "expected '\{c}'")
  }
}

///|
fn Reader::quoted(self : Reader) -> String raise ParseError {
  self.need('"')
  let out = StringBuilder()
  while self.chars.get(self.i) is Some(c) {
    self.i += 1
    match c {
      '"' => return out.to_string()
      '\\' => {
        guard self.chars.get(self.i) is Some(escaped) else {
          raise InvalidTerm(self.i, "unfinished escape")
        }
        self.i += 1
        out.write_char(
          match escaped {
            'n' => '\n'
            't' => '\t'
            'r' => '\r'
            '\\' | '"' => escaped
            _ => raise InvalidTerm(self.i - 1, "unsupported string escape")
          },
        )
      }
      _ => out.write_char(c)
    }
  }
  raise InvalidTerm(self.i, "unterminated string")
}

///|
fn Reader::strings(self : Reader) -> Array[String] raise ParseError {
  self.need('[')
  let out = []
  if self.eat(']') {
    return out
  }
  while true {
    out.push(self.quoted())
    if self.eat(']') {
      break
    }
    self.need(',')
  }
  out
}

///|
// Entries have a fixed shape. Parse the value at the point it occurs,
// without a generic ATerm tree or unbounded recursive descent.
fn[T] Reader::entries(
  self : Reader,
  read_value : (Reader) -> T raise ParseError,
) -> Map[String, T] raise ParseError {
  self.need('[')
  let out = Map([])
  if self.eat(']') {
    return out
  }
  while true {
    self.need('(')
    let key = self.quoted()
    if out.contains(key) {
      raise InvalidTerm(self.i, "duplicate key " + key)
    }
    self.need(',')
    out[key] = read_value(self)
    self.need(')')
    if self.eat(']') {
      break
    }
    self.need(',')
  }
  out
}

///|
/// Decode a classic .drv file. No builders are executed or fetched.
pub fn parse(source : String) -> Derivation raise ParseError {
  let s = source.trim().to_owned()
  guard s.has_prefix("Derive(") else {
    raise InvalidTerm(0, "expected Derive(")
  }
  let r : Reader = { chars: s.to_array(), i: 7, }
  let outputs : Map[String, Output] = r.entries(reader => {
    let path = reader.quoted()
    reader.need(',')
    let algorithm = reader.quoted()
    reader.need(',')
    let hash = reader.quoted()
    { path, algorithm, hash, }
  })
  r.need(',')
  let inputDrvs = r.entries(reader => reader.strings())
  for path, _ in inputDrvs {
    if !path.has_suffix(".drv") {
      raise InvalidTerm(r.i, "input derivation must end in .drv")
    }
  }
  r.need(',')
  let inputSrcs = r.strings()
  r.need(',')
  let system = r.quoted()
  r.need(',')
  let builder = r.quoted()
  r.need(',')
  let args = r.strings()
  r.need(',')
  let env = r.entries(reader => reader.quoted())
  r.need(')')
  if r.i != r.chars.length() {
    raise InvalidTerm(r.i, "trailing input")
  }
  { outputs, inputDrvs, inputSrcs, system, builder, args, env, }
}
