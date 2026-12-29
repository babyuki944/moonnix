///|
/// Evaluate a parsed expression without forcing its list or set members.
pub fn evaluate(
  expr : @syntax.Expr,
  filename~ : String = "<expression>",
  files~ : @vfs.Files = @vfs.memory(Map([])),
  trace~ : (String) -> Unit = fn(_) { () },
) -> Value raise @syntax.Diagnostic {
  let session = new_session(files, trace)
  Engine::new().evaluate_module(expr, filename, session, Map([]))
}

///|
// Resolve a complete source unit once. Its names are known before demand,
// but looking them up here must never force their thunks.
fn Engine::evaluate_module(
  self : Engine,
  expr : @syntax.Expr,
  filename : String,
  session : Session,
  extra : Map[String, Thunk],
) -> Value raise @syntax.Diagnostic {
  let names = primitives(expr.at, filename~, trace=session.trace, session~)
  for key, value in extra {
    names[key] = value
  }
  @syntax.resolve(expr, module_names(names))
  self.evaluate(expr, {
    names,
    parent: None,
    with_scope: None,
    filename,
    session,
  })
}

///|
fn Engine::evaluate(
  self : Engine,
  expr : @syntax.Expr,
  env : Environment,
) -> Value raise @syntax.Diagnostic {
  let at = expr.at
  self.enter(at)
  defer self.leave()
  match expr.kind {
    Variable("__curPos") => position_value(at, env.filename)
    Variable(name) => self.lookup(env, at, name)
    Number(text) => parse_number(text, at)
    Bool(flag) => Boolean(flag)
    Null => Nil
    Text(parts) => {
      let refs = Map([])
      let text = self.join_fragments(parts, env, refs~)
      contextual(text, refs)
    }
    FilePath(parts) => {
      let raw = self.join_fragments(parts, env)
      if raw.has_prefix("<") && raw.has_suffix(">") {
        let paths = self.lookup(env, at, "__nixPath")
        Path(
          find_file(
            self,
            paths,
            raw[1:raw.length() - 1].to_owned(),
            env.session.files,
            at,
          ),
        )
      } else {
        Path(resolve_path(raw, env.filename, env.session.files))
      }
    }
    List(items) => List(items.map(item => lazy_expr(item, env)))
    AttrSet(false, bindings) => Set(self.bind(bindings, env, env))
    AttrSet(true, bindings) => Set(self.recursive_env(bindings, env).names)
    Let(bindings, body) =>
      self.evaluate(body, self.recursive_env(bindings, env))
    With(scope, body) =>
      self.evaluate(
        body,
        Environment::child(env, with_scope=lazy_expr(scope, env)),
      )
    Lambda(parameter, body) => Closure(parameter, body, env)
    Apply(callee, arg) =>
      self.call(self.evaluate(callee, env), lazy_expr(arg, env), at)
    Select(base, path, fallback) => {
      let selected = self.select(self.evaluate(base, env), path, env)
      match (selected, fallback) {
        (Some(item), _) => item.force(self)
        (None, Some(default)) => self.evaluate(default, env)
        (None, None) => raise @syntax.Evaluation(at, "attribute path not found")
      }
    }
    HasAttr(base, path) =>
      Boolean(self.select(self.evaluate(base, env), path, env) is Some(_))
    If(condition, yes, no) =>
      if expect_bool(self.evaluate(condition, env), condition.at) {
        self.evaluate(yes, env)
      } else {
        self.evaluate(no, env)
      }
    Assert(condition, body) => {
      if !expect_bool(self.evaluate(condition, env), condition.at) {
        raise @syntax.Catchable(condition.at, "assertion failed")
      }
      self.evaluate(body, env)
    }
    Unary(operator, operand) => {
      let value = self.evaluate(operand, env)
      if operator == "!" {
        Boolean(!expect_bool(value, at))
      } else {
        arithmetic("-", Integer(0L), value, at)
      }
    }
    Binary(operator, lhs, rhs) =>
      self.binary(operator, self.evaluate(lhs, env), lazy_expr(rhs, env), at)
  }
}

///|
fn Engine::recursive_env(
  self : Engine,
  bindings : Array[@syntax.Binding],
  outer : Environment,
) -> Environment raise @syntax.Diagnostic {
  let env = Environment::child(outer)
  for name, value in self.bind(bindings, env, outer) {
    env.names[name] = value
  }
  if env.names.get("__overrides") is Some(overrides) {
    let attrs = expect_set(overrides.force(self), overrides.at)
    for name, item in attrs {
      env.names[name] = item
    }
  }
  env
}

///|
fn Engine::join_fragments(
  self : Engine,
  parts : Array[@syntax.Fragment],
  env : Environment,
  refs~ : Map[String, Json] = Map([]),
) -> String raise @syntax.Diagnostic {
  let result = StringBuilder()
  for fragment in parts {
    match fragment {
      Literal(text) => result.write_string(text)
      Interpolation(expr) => {
        let value = self.evaluate(expr, env)
        if value is Path(file) && env.filename != "<expression>" {
          if (env.session.files.kind)(file) is None {
            raise @syntax.Evaluation(
              expr.at,
              "missing path in interpolation: " + file,
            )
          }
          refs[file] = { "path": true }
        }
        result.write_string(self.coerce_string(value, expr.at, false, refs~))
      }
    }
  }
  result.to_string()
}

///|
fn Engine::call(
  self : Engine,
  callee : Value,
  arg : Thunk,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match callee {
    Closure(parameter, body, parent) => {
      let env = Environment::child(parent)
      match parameter {
        Identifier(name) => env.names[name] = arg
        Pattern(formals, ellipsis, whole) => {
          let attrs = expect_set(arg.force(self), arg.at)
          if whole is Some(name) {
            env.names[name] = arg
          }
          let mut present = 0
          for formal in formals {
            env.names[formal.name] = match
              (attrs.get(formal.name), formal.default_value) {
              (Some(value), _) => {
                present += 1
                value
              }
              (None, Some(default)) => lazy_expr(default, env)
              (None, None) =>
                raise @syntax.Evaluation(
                  at,
                  "missing argument '\{formal.name}'",
                )
            }
          }
          if !ellipsis && present != attrs.length() {
            raise @syntax.Evaluation(
              at, "unexpected attribute in function argument",
            )
          }
        }
      }
      self.evaluate(body, env)
    }
    Primitive(builtin, args) => {
      let args = args.copy()
      args.push(arg)
      if args.length() < builtin.arity {
        Primitive(builtin, args)
      } else {
        (builtin.invoke)(self, args, at)
      }
    }
    Set(fields) if fields.get("__functor") is Some(callable) => {
      let fn_value = self.call(callable.force(self), ready(at, callee), at)
      self.call(fn_value, arg, at)
    }
    _ =>
      raise @syntax.Evaluation(
        at,
        "cannot call value of type \{callee.type_name()}",
      )
  }
}
