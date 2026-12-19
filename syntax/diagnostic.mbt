///|
#derive(Debug, ToJson)
pub(all) struct Position {
  offset : Int32
  line : Int32
  column : Int32
}

///|
#derive(Debug)
pub(all) suberror Diagnostic {
  Syntax(Position, String)
  Evaluation(Position, String)
  Catchable(Position, String)
}

///|
pub impl Show for Diagnostic with fn output(self, logger) {
  let (position, kind, message) = match self {
    Syntax(position, message) => (position, "syntax", message)
    Evaluation(position, message) | Catchable(position, message) =>
      (position, "evaluation", message)
  }
  logger.write_string(
    "\{position.line}:\{position.column}: \{kind} error: \{message}",
  )
}

///|
pub fn Diagnostic::render(self : Diagnostic, source : String) -> String {
  let position = match self {
    Syntax(position, _) | Evaluation(position, _) | Catchable(position, _) =>
      position
  }
  let lines = source.split("\n").collect()
  guard lines.get(position.line - 1) is Some(line) else {
    return Show::to_string(self)
  }
  let padding = StringBuilder()
  for ch in line.iter().take(position.column - 1) {
    padding.write_char(if ch == '\t' { '\t' } else { ' ' })
  }
  "\{self}\n\{line}\n\{padding}^"
}
