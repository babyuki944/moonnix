///|
/// A Nix value in weak head normal form. Lists and sets retain lazy members.
pub enum Value {
  Nil
  Boolean(Bool)
  Integer(Int64)
  Real(Double)
  Str(String)
  Context(String, Map[String, Json])
  Path(String)
  List(Array[Thunk])
  Set(Map[String, Thunk])
  Closure(@syntax.Parameter, @syntax.Expr, Environment)
  Primitive(Builtin, Array[Thunk])
}

///|
struct Thunk {
  at : @syntax.Position
  mut state : ThunkState
}

///|
priv enum ThunkState {
  Suspended((Engine) -> Value raise @syntax.Diagnostic)
  Evaluating
  Evaluated(Value)
}

///|
priv struct Engine {
  mut fuel : Int32
  mut depth : Int32
}

///|
fn Engine::new() -> Engine {
  { fuel: 200000, depth: 0, }
}

///|
fn Engine::enter(
  self : Engine,
  at : @syntax.Position,
) -> Unit raise @syntax.Diagnostic {
  if self.fuel <= 0 {
    raise @syntax.Evaluation(at, "evaluation step limit exceeded")
  }
  if self.depth >= 512 {
    raise @syntax.Evaluation(at, "evaluation nesting limit exceeded")
  }
  self.fuel -= 1
  self.depth += 1
}

///|
fn Engine::leave(self : Engine) -> Unit {
  self.depth -= 1
}

///|
fn delay(
  at : @syntax.Position,
  compute : (Engine) -> Value raise @syntax.Diagnostic,
) -> Thunk {
  { at, state: Suspended(compute), }
}

///|
fn ready(at : @syntax.Position, value : Value) -> Thunk {
  { at, state: Evaluated(value), }
}

///|
fn Thunk::force(
  self : Thunk,
  engine : Engine,
) -> Value raise @syntax.Diagnostic {
  match self.state {
    Evaluated(value) => value
    Evaluating => raise @syntax.Evaluation(self.at, "infinite recursion")
    Suspended(compute) => {
      engine.enter(self.at)
      defer engine.leave()
      self.state = Evaluating
      errdefer {
        self.state = Suspended(compute)
      }
      let result = compute(engine)
      self.state = Evaluated(result)
      result
    }
  }
}

///|
fn lazy_expr(expr : @syntax.Expr, env : Environment) -> Thunk {
  delay(expr.at, engine => engine.evaluate(expr, env))
}

///|
/// Return the name used by Nix's typeOf.
pub fn Value::type_name(self : Value) -> String {
  match self {
    Nil => "null"
    Boolean(_) => "bool"
    Integer(_) => "int"
    Real(_) => "float"
    Str(_) | Context(_, _) => "string"
    Path(_) => "path"
    List(_) => "list"
    Set(_) => "set"
    Closure(_, _, _) | Primitive(_, _) => "lambda"
  }
}

///|
fn expect_bool(
  value : Value,
  at : @syntax.Position,
) -> Bool raise @syntax.Diagnostic {
  guard value is Boolean(result) else {
    raise @syntax.Evaluation(at, "expected a bool, found \{value.type_name()}")
  }
  result
}

///|
fn expect_string(
  value : Value,
  at : @syntax.Position,
) -> String raise @syntax.Diagnostic {
  guard value is (Str(result) | Context(result, _)) else {
    raise @syntax.Evaluation(
      at,
      "expected a string, found \{value.type_name()}",
    )
  }
  result
}

///|
fn expect_set(
  value : Value,
  at : @syntax.Position,
) -> Map[String, Thunk] raise @syntax.Diagnostic {
  guard value is Set(result) else {
    raise @syntax.Evaluation(at, "expected a set, found \{value.type_name()}")
  }
  result
}

///|
fn expect_list(
  value : Value,
  at : @syntax.Position,
) -> Array[Thunk] raise @syntax.Diagnostic {
  guard value is List(result) else {
    raise @syntax.Evaluation(at, "expected a list, found \{value.type_name()}")
  }
  result
}

///|
fn sorted_keys(items : Map[String, Thunk]) -> Array[String] {
  let keys = []
  for name, _ in items {
    keys.push(name)
  }
  keys.sort_by(compare_text)
  keys
}

///|
fn start_position() -> @syntax.Position {
  { offset: 0, line: 1, column: 1, }
}

///|
fn Engine::encode(
  self : Engine,
  value : Value,
  at : @syntax.Position,
) -> Json raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match value {
    Nil => Json::null()
    Boolean(flag) => Json::boolean(flag)
    Integer(number) => Json::number(number.to_double(), repr=number.to_string())
    Real(number) => {
      let text = number.to_string()
      if text.contains(".") || text.contains("e") || text.contains("E") {
        Json::number(number, repr=text)
      } else {
        Json::number(number, repr=text + ".0")
      }
    }
    Str(text) | Context(text, _) | Path(text) => Json::string(text)
    List(items) => {
      let result : Array[Json] = []
      for item in items {
        result.push(self.encode(item.force(self), item.at))
      }
      Json::array(result)
    }
    Set(items) if items.contains("__toString") =>
      Json::string(self.coerce_string(value, at, false))
    Set(items) if items.get("outPath") is Some(path) =>
      self.encode(path.force(self), at)
    Set(items) => {
      let result : Map[String, Json] = Map([])
      for name in sorted_keys(items) {
        let item = items[name]
        result[name] = self.encode(item.force(self), item.at)
      }
      Json::object(result)
    }
    Closure(_, _, _) | Primitive(_, _) =>
      raise @syntax.Evaluation(at, "a function cannot be converted to JSON")
  }
}

///|
/// Force the members of an evaluated value and encode it as JSON.
pub fn Value::to_json(self : Value) -> Json raise @syntax.Diagnostic {
  Engine::new().encode(self, start_position())
}
