///|
fn collection(op : String, arity : Int32) -> Builtin {
  builtin(arity, (e, args, at) => {
    let first = args[0].force(e)
    match op {
      "isNull" => Boolean(first is Nil)
      "isBool" => Boolean(first is Boolean(_))
      "isFloat" => Boolean(first is Real(_))
      "isPath" => Boolean(first is Path(_))
      "isFunction" => Boolean(first is (Closure(_, _, _) | Primitive(_, _)))
      "floor" | "ceil" => {
        if first is Integer(_) {
          return first
        }
        let n = numeric_value(first, at)
        Integer((if op == "floor" { n.floor() } else { n.ceil() }).to_int64())
      }
      "add" | "sub" | "mul" | "div" => {
        let operator = match op {
          "add" => "+"
          "sub" => "-"
          "mul" => "*"
          _ => "/"
        }
        ignore(numeric_value(first, at))
        arithmetic(operator, first, args[1].force(e), at)
      }
      "bitAnd" | "bitOr" | "bitXor" => {
        let a = expect_integer(first, at)
        let b = expect_integer(args[1].force(e), at)
        Integer(
          match op {
            "bitAnd" => a.land(b)
            "bitOr" => a.lor(b)
            _ => a.lxor(b)
          },
        )
      }
      "lessThan" => Boolean(e.compare(first, args[1].force(e), at) < 0)
      "functionArgs" => {
        let out = Map([])
        match first {
          Closure(Pattern(fields, _, _), _, _) =>
            for f in fields {
              out[f.name] = ready(f.at, Boolean(f.default_value is Some(_)))
            }
          Closure(_, _, _) | Primitive(_, _) => ()
          _ => raise @syntax.Evaluation(at, "expected a function")
        }
        Set(out)
      }
      "mapAttrs" => {
        let out = Map([])
        for name, v in expect_set(args[1].force(e), at) {
          out[name] = delay(v.at, runner => {
            runner.call(runner.call(first, ready(at, Str(name)), at), v, at)
          })
        }
        Set(out)
      }
      "genList" => {
        let n = expect_integer(args[1].force(e), at)
        if n < 0L || n > e.fuel.to_int64() {
          raise @syntax.Evaluation(at, "invalid list size")
        }
        List(
          Array::makei(n.to_int(), i => {
            delay(at, runner => {
              runner.call(first, ready(at, Integer(i.to_int64())), at)
            })
          }),
        )
      }
      "genericClosure" => transitive(e, expect_set(first, at), at)
      _ => transform_list(e, op, first, expect_list(args[1].force(e), at), at)
    }
  })
}

///|
fn transform_list(
  e : Engine,
  op : String,
  f : Value,
  xs : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let out : Array[Thunk] = []
  let no = []
  let groups : Map[String, Array[Thunk]] = Map([])
  if op == "sort" {
    return List(stable_sort(e, f, xs[:], at))
  }
  for x in xs {
    match op {
      "catAttrs" =>
        if expect_set(x.force(e), at).get(expect_string(f, at)) is Some(t) {
          out.push(t)
        }
      "concatMap" => out.append(expect_list(e.call(f, x, at), at)[:])
      "partition" =>
        if expect_bool(e.call(f, x, at), at) {
          out.push(x)
        } else {
          no.push(x)
        }
      "groupBy" => {
        let key = expect_string(e.call(f, x, at), at)
        if !groups.contains(key) {
          groups[key] = []
        }
        groups[key].push(x)
      }
      "zipAttrsWith" =>
        for key, v in expect_set(x.force(e), at) {
          if !groups.contains(key) {
            groups[key] = []
          }
          groups[key].push(v)
        }
      _ => raise @syntax.Evaluation(at, "unknown transformation")
    }
  }
  match op {
    "partition" =>
      Set(
        Map([("right", ready(at, List(out))), ("wrong", ready(at, List(no)))]),
      )
    "zipAttrsWith" | "groupBy" => {
      let fields = Map([])
      for key, items in groups {
        let values = ready(at, List(items))
        fields[key] = if op == "groupBy" {
          values
        } else {
          delay(at, runner => {
            runner.call(runner.call(f, ready(at, Str(key)), at), values, at)
          })
        }
      }
      Set(fields)
    }
    _ => List(out)
  }
}

///|
// The comparator may force thunks or fail. Preserve order on ties.
fn stable_sort(
  e : Engine,
  f : Value,
  items : ArrayView[Thunk],
  at : @syntax.Position,
) -> Array[Thunk] raise @syntax.Diagnostic {
  let n = items.length()
  if n < 2 {
    return items.to_owned()
  }
  let a = stable_sort(e, f, items[:n / 2], at)
  let b = stable_sort(e, f, items[n / 2:], at)
  let result = []
  let mut i = 0
  let mut j = 0
  while i < a.length() || j < b.length() {
    if i == a.length() ||
      (j < b.length() && expect_bool(e.call(e.call(f, b[j], at), a[i], at), at)) {
      result.push(b[j])
      j += 1
    } else {
      result.push(a[i])
      i += 1
    }
  }
  result
}

///|
fn transitive(
  e : Engine,
  attrs : Map[String, Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let queue = expect_list(require_field(attrs, "startSet", at).force(e), at).copy()
  let keys = []
  let reached = []
  let mut i = 0
  while i < queue.length() {
    let x = queue[i]
    i += 1
    let k = require_field(expect_set(x.force(e), at), "key", at).force(e)
    let mut seen = false
    for old in keys {
      if e.compare(k, old, at) == 0 {
        seen = true
        break
      }
    }
    if seen {
      continue
    }
    reached.push(x)
    keys.push(k)
    let f = require_field(attrs, "operator", at).force(e)
    queue.append(expect_list(e.call(f, x, at), at)[:])
  }
  List(reached)
}
