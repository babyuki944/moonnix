///|
struct Environment {
  session : Session
  filename : String
  names : Map[String, Thunk]
  parent : Environment?
  with_scope : Thunk?
}

///|
fn Environment::child(parent : Environment, with_scope? : Thunk) -> Environment {
  {
    names: Map([]),
    parent: Some(parent),
    with_scope,
    filename: parent.filename,
    session: parent.session,
  }
}

///|
fn Engine::lookup(
  self : Engine,
  env : Environment,
  at : @syntax.Position,
  name : String,
) -> Value raise @syntax.Diagnostic {
  // All lexical frames take precedence over the scopes introduced by with.
  let mut frame = Some(env)
  while frame is Some(current) {
    if current.names.get(name) is Some(thunk) {
      return thunk.force(self)
    }
    frame = current.parent
  }
  frame = Some(env)
  while frame is Some(current) {
    if current.with_scope is Some(scope) {
      let attributes = expect_set(scope.force(self), scope.at)
      if attributes.get(name) is Some(thunk) {
        return thunk.force(self)
      }
    }
    frame = current.parent
  }
  raise @syntax.Evaluation(at, "undefined variable '\{name}'")
}

///|
priv struct AttributeBranch {
  at : @syntax.Position
  mut leaf : Thunk?
  children : Map[String, AttributeBranch]
}

///|
fn add_binding(
  tree : Map[String, AttributeBranch],
  path : Array[String],
  value : Thunk,
) -> Unit raise @syntax.Diagnostic {
  let mut level = tree
  for index, name in path {
    let branch = match level.get(name) {
      Some(branch) => branch
      None => {
        let branch : AttributeBranch = {
          at: value.at,
          leaf: None,
          children: Map([]),
        }
        level[name] = branch
        branch
      }
    }
    if index + 1 == path.length() {
      if branch.leaf is Some(_) {
        raise @syntax.Evaluation(
          value.at,
          "attribute '\{name}' is already defined",
        )
      }
      branch.leaf = Some(value)
    }
    level = branch.children
  }
}

///|
fn Engine::attribute_names(
  self : Engine,
  env : Environment,
  path : Array[@syntax.Expr],
) -> Array[String]? raise @syntax.Diagnostic {
  let names = []
  for segment in path {
    match self.evaluate(segment, env) {
      Str(name) => names.push(name)
      Nil => return None
      value =>
        raise @syntax.Evaluation(
          segment.at,
          "attribute names must be strings, found \{value.type_name()}",
        )
    }
  }
  Some(names)
}

///|
fn merge_definitions(
  left : Map[String, Thunk],
  right : Map[String, Thunk],
) -> Map[String, Thunk] {
  let result = left.copy()
  for name, right_item in right {
    result[name] = match result.get(name) {
      None => right_item
      Some(left_item) =>
        delay(right_item.at, engine => {
          match (left_item.force(engine), right_item.force(engine)) {
            (Set(left), Set(right)) => Set(merge_definitions(left, right))
            _ =>
              raise @syntax.Evaluation(
                right_item.at,
                "attribute '\{name}' is already defined",
              )
          }
        })
    }
  }
  result
}

///|
fn binding_thunks(tree : Map[String, AttributeBranch]) -> Map[String, Thunk] {
  let values : Map[String, Thunk] = Map([])
  for name, branch in tree {
    values[name] = match branch.leaf {
      Some(leaf) if branch.children.is_empty() => leaf
      Some(leaf) =>
        delay(branch.at, engine => {
          let set = expect_set(leaf.force(engine), branch.at)
          Set(merge_definitions(set, binding_thunks(branch.children)))
        })
      None => ready(branch.at, Set(binding_thunks(branch.children)))
    }
  }
  values
}

///|
fn Engine::bind(
  self : Engine,
  bindings : Array[@syntax.Binding],
  env : Environment,
  outer : Environment,
) -> Map[String, Thunk] raise @syntax.Diagnostic {
  let tree : Map[String, AttributeBranch] = Map([])
  for binding in bindings {
    match binding {
      Assign(at, path, expr) =>
        if self.attribute_names(outer, path) is Some(names) {
          add_binding(
            tree,
            names,
            delay(at, runner => runner.evaluate(expr, env)),
          )
        }
      Inherit(at, None, names) =>
        for name in names {
          add_binding(
            tree,
            [name],
            delay(at, engine => engine.lookup(outer, at, name)),
          )
        }
      Inherit(at, Some(source), names) => {
        let scope = lazy_expr(source, env)
        for name in names {
          let getter = delay(at, engine => {
            let fields = expect_set(scope.force(engine), at)
            guard fields.get(name) is Some(field) else {
              raise @syntax.Evaluation(
                at,
                "missing inherited attribute '\{name}'",
              )
            }
            field.force(engine)
          })
          add_binding(tree, [name], getter)
        }
      }
    }
  }
  binding_thunks(tree)
}

///|
fn Engine::select(
  self : Engine,
  source : Value,
  path : Array[@syntax.Expr],
  env : Environment,
) -> Thunk? raise @syntax.Diagnostic {
  let mut current = source
  for index, segment in path {
    let name = expect_string(self.evaluate(segment, env), segment.at)
    guard current is Set(fields) && fields.get(name) is Some(item) else {
      return None
    }
    if index + 1 == path.length() {
      return Some(item)
    }
    current = item.force(self)
  }
  None
}
