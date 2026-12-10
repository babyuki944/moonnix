///|
/// Evaluate a parsed expression without forcing its list or set members.
pub fn evaluate(expr : @syntax.Expr) -> Value raise @syntax.Diagnostic {
  let bindings = primitives(expr.at)
  let env : Environment = { names: bindings, parent: None, with_scope: None, }
  Engine::new().evaluate(expr, env)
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
    Variable(name) => self.lookup(env, at, name)
    Number(text) => parse_number(text, at)
    Bool(flag) => Boolean(flag)
    Null => Nil
    Text(parts) => Str(self.join_fragments(parts, env))
    FilePath(parts) => Path(self.join_fragments(parts, env))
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
        raise @syntax.Evaluation(condition.at, "assertion failed")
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
  env
}

///|
fn Engine::join_fragments(
  self : Engine,
  parts : Array[@syntax.Fragment],
  env : Environment,
) -> String raise @syntax.Diagnostic {
  let result = StringBuilder()
  for fragment in parts {
    match fragment {
      Literal(text) => result.write_string(text)
      Interpolation(expr) =>
        match self.evaluate(expr, env) {
          Str(text) | Path(text) => result.write_string(text)
          value =>
            raise @syntax.Evaluation(
              expr.at,
              "cannot interpolate a \{value.type_name()} as a string",
            )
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
    Primitive(name, arity, args) => {
      let args = args.copy()
      args.push(arg)
      if args.length() < arity {
        Primitive(name, arity, args)
      } else {
        self.primitive(name, args, at)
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

///|
fn primitives(at : @syntax.Position) -> Map[String, Thunk] {
  let throw_fn = ready(at, Primitive("throw", 1, []))
  let builtins = Map([("throw", throw_fn)])
  Map([("builtins", ready(at, Set(builtins))), ("throw", throw_fn)])
}

///|
fn Engine::primitive(
  self : Engine,
  name : String,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  match name {
    "throw" =>
      raise @syntax.Evaluation(at, expect_string(args[0].force(self), at))
    _ => raise @syntax.Evaluation(at, "unknown built-in '\{name}'")
  }
}
