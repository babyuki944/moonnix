///|
/// Nix-style strict display. Unlike JSON this can represent functions and
/// repeated references. Track the thunks, including cyclic list members.
pub fn Value::render(self : Value) -> String raise @syntax.Diagnostic {
  Engine::new().display(self, [], start_position())
}

///|
fn Engine::display_item(
  self : Engine,
  t : Thunk,
  seen : Array[Thunk],
) -> String raise @syntax.Diagnostic {
  let v = t.force(self)
  if v is (List(_) | Set(_)) {
    for x in seen {
      if physical_equal(x, t) {
        return "«repeated»"
      }
    }
    seen.push(t)
  }
  self.display(v, seen, t.at)
}

///|
fn Engine::display(
  self : Engine,
  v : Value,
  seen : Array[Thunk],
  at : @syntax.Position,
) -> String raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match v {
    Nil => "null"
    Boolean(b) => b.to_string()
    Integer(n) => n.to_string()
    Real(n) => n.to_string()
    Str(s) | Context(s, _) =>
      Json::string(s)
      .stringify(escape_slash=false)
      .replace_all(old="${", new="\\${")
    Path(s) => s
    Closure(_, _, _) => "<LAMBDA>"
    Primitive(_, args) =>
      if args.is_empty() {
        "<PRIMOP>"
      } else {
        "<PRIMOP-APP>"
      }
    List(xs) => {
      let out = StringBuilder()
      out.write_string("[ ")
      for item in xs {
        out.write_string(self.display_item(item, seen) + " ")
      }
      out.write_char(']')
      out.to_string()
    }
    Set(attrs) => {
      let out = StringBuilder()
      out.write_string("{ ")
      for key in sorted_keys(attrs) {
        out.write_string(
          key + " = " + self.display_item(attrs[key], seen) + "; ",
        )
      }
      out.write_char('}')
      out.to_string()
    }
  }
}
