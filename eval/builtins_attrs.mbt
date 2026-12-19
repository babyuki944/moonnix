///|
fn names(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let fields = expect_set(args[0].force(engine), at)
  List(sorted_keys(fields).map(name => ready(at, Str(name))))
}

///|
fn values(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let fields = expect_set(args[0].force(engine), at)
  List(sorted_keys(fields).map(name => fields[name]))
}

///|
fn require_field(
  fields : Map[String, Thunk],
  name : String,
  at : @syntax.Position,
) -> Thunk raise @syntax.Diagnostic {
  guard fields.get(name) is Some(item) else {
    raise @syntax.Evaluation(at, "missing attribute '\{name}'")
  }
  item
}

///|
fn get_attr(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let name = expect_string(args[0].force(engine), at)
  let fields = expect_set(args[1].force(engine), at)
  require_field(fields, name, at).force(engine)
}

///|
fn has_attr(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let name = expect_string(args[0].force(engine), at)
  let fields = expect_set(args[1].force(engine), at)
  Boolean(fields.contains(name))
}

///|
fn list_to_attrs(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let result : Map[String, Thunk] = Map([])
  for item in expect_list(args[0].force(engine), at) {
    let fields = expect_set(item.force(engine), item.at)
    let name = expect_string(
      require_field(fields, "name", item.at).force(engine),
      item.at,
    )
    if !result.contains(name) {
      result[name] = require_field(fields, "value", item.at)
    }
  }
  Set(result)
}

///|
fn intersect_attrs(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let left = expect_set(args[0].force(engine), at)
  let right = expect_set(args[1].force(engine), at)
  let result : Map[String, Thunk] = Map([])
  for name, item in right {
    if left.contains(name) {
      result[name] = item
    }
  }
  Set(result)
}

///|
fn remove_attrs(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let result = expect_set(args[0].force(engine), at).copy()
  for item in expect_list(args[1].force(engine), at) {
    result.remove(expect_string(item.force(engine), item.at))
  }
  Set(result)
}

///|
// Project a derivation's lazy metadata. Store paths must never be invented.
fn derivation_attrs(
  e : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let attrs = expect_set(args[0].force(e), at)
  let out = attrs.copy()
  out["drvAttrs"] = args[0]
  out["type"] = ready(at, Str("derivation"))
  for key in ["drvPath", "outPath"] {
    out[key] = delay(at, _ => {
      raise @syntax.Evaluation(
        at,
        "derivation " + key + " requires a Nix store",
      )
    })
  }
  Set(out)
}
