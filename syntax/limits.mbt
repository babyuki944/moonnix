///|
fn check_tree_depth(root : Expr) -> Unit raise Diagnostic {
  let remaining = [(root, 0)]
  while remaining.pop() is Some((expr, depth)) {
    if depth >= 192 {
      raise Syntax(expr.at, "syntax tree nesting limit exceeded")
    }
    let add = child => remaining.push((child, depth + 1))
    match expr.kind {
      Variable(_) | Number(_) | Bool(_) | Null => ()
      Text(parts) | FilePath(parts) =>
        for part in parts {
          if part is Interpolation(child) {
            add(child)
          }
        }
      List(items) => items.each(add)
      AttrSet(_, bindings) => check_bindings(bindings, add)
      Let(bindings, body) => {
        check_bindings(bindings, add)
        add(body)
      }
      Lambda(parameter, body) => {
        if parameter is Pattern(formals, _, _) {
          for formal in formals {
            if formal.default_value is Some(default) {
              add(default)
            }
          }
        }
        add(body)
      }
      Select(base, path, fallback) => {
        add(base)
        path.each(add)
        if fallback is Some(default) {
          add(default)
        }
      }
      HasAttr(base, path) => {
        add(base)
        path.each(add)
      }
      If(condition, yes, no) => {
        add(condition)
        add(yes)
        add(no)
      }
      With(left, right)
      | Apply(left, right)
      | Assert(left, right)
      | Binary(_, left, right) => {
        add(left)
        add(right)
      }
      Unary(_, child) => add(child)
    }
  }
}

///|
fn check_bindings(bindings : Array[Binding], add : (Expr) -> Unit) -> Unit {
  for binding in bindings {
    match binding {
      Assign(_, path, expr) => {
        path.each(add)
        add(expr)
      }
      Inherit(_, Some(source), _) => add(source)
      Inherit(_, None, _) => ()
    }
  }
}
