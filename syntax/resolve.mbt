///|
/// Check a closed expression. The parser itself also accepts fragments
/// with free variables, for tooling and scoped imports.
pub fn resolve(expr : Expr, globals : Array[String]) -> Unit raise Diagnostic {
  let names : Map[String, Bool] = Map([])
  for name in globals {
    names[name] = true
  }
  resolve_in(expr, names, false)
}

///|
fn resolve_in(
  e : Expr,
  env : Map[String, Bool],
  dynamic : Bool,
) -> Unit raise Diagnostic {
  match e.kind {
    Variable(name) =>
      if !dynamic && !env.contains(name) {
        raise Syntax(e.at, "undefined variable '\{name}'")
      }
    Text(parts) | FilePath(parts) =>
      for part in parts {
        if part is Interpolation(x) {
          resolve_in(x, env, dynamic)
        }
      }
    List(items) =>
      for x in items {
        resolve_in(x, env, dynamic)
      }
    With(scope, body) => {
      resolve_in(scope, env, dynamic)
      resolve_in(body, env, true)
    }
    Let(bs, body) =>
      resolve_in(body, resolve_group(bs, env, true, dynamic), dynamic)
    AttrSet(recursive, bs) => ignore(resolve_group(bs, env, recursive, dynamic))
    Lambda(param, body) => {
      let scope = env.copy()
      match param {
        Identifier(name) => scope[name] = true
        Pattern(fs, _, whole) => {
          if whole is Some(s) {
            scope[s] = true
          }
          for f in fs {
            scope[f.name] = true
          }
          for f in fs {
            if f.default_value is Some(x) {
              resolve_in(x, scope, dynamic)
            }
          }
        }
      }
      resolve_in(body, scope, dynamic)
    }
    Select(x, path, otherwise) => {
      resolve_in(x, env, dynamic)
      for p in path {
        resolve_in(p, env, dynamic)
      }
      if otherwise is Some(f) {
        resolve_in(f, env, dynamic)
      }
    }
    HasAttr(x, path) => {
      resolve_in(x, env, dynamic)
      for p in path {
        resolve_in(p, env, dynamic)
      }
    }
    Apply(a, b) | Assert(a, b) | Binary(_, a, b) => {
      resolve_in(a, env, dynamic)
      resolve_in(b, env, dynamic)
    }
    If(a, b, c) => {
      resolve_in(a, env, dynamic)
      resolve_in(b, env, dynamic)
      resolve_in(c, env, dynamic)
    }
    Unary(_, x) => resolve_in(x, env, dynamic)
    Null | Number(_) | Bool(_) => ()
  }
}

///|
fn resolve_group(
  bs : Array[Binding],
  env : Map[String, Bool],
  recursive : Bool,
  dynamic : Bool,
) -> Map[String, Bool] raise Diagnostic {
  let scope = env.copy()
  if recursive {
    for b in bs {
      match b {
        Assign(_, path, _) =>
          if path[0].kind is Text([Literal(s)]) {
            scope[s] = true
          }
        Inherit(_, _, names) =>
          for s in names {
            scope[s] = true
          }
      }
    }
  }
  for b in bs {
    match b {
      Assign(_, path, v) => {
        for p in path {
          resolve_in(p, env, dynamic)
        }
        resolve_in(v, scope, dynamic)
      }
      Inherit(_, Some(x), _) => resolve_in(x, scope, dynamic)
      Inherit(at, None, names) =>
        for name in names {
          if !dynamic && !env.contains(name) {
            raise Syntax(at, "undefined variable '\{name}'")
          }
        }
    }
  }
  scope
}
