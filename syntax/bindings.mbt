///|
// Fold dotted definitions into the same subtree as literal sets before
// evaluation. Dynamic keys must remain separate until they can be forced.
fn merge_bindings(
  bindings : Array[Binding],
  depth : Int32,
) -> Array[Binding] raise Diagnostic {
  let out : Array[Binding] = []
  let seen : Map[String, Int32] = Map([])
  for binding in bindings {
    match binding {
      Inherit(at, _, names) => {
        for name in names {
          if seen.contains(name) {
            raise Syntax(at, "attribute '\{name}' is already defined")
          }
          seen[name] = out.length()
        }
        out.push(binding)
      }
      Assign(at, path, value) => {
        if depth >= 128 {
          raise Syntax(at, "attribute path nesting limit exceeded")
        }
        guard path[0].kind is Text([Literal(name)]) else {
          out.push(binding)
          continue
        }
        let current : Expr = if path.length() == 1 {
          value
        } else {
          let rest = Assign(at, path[1:].to_owned(), value)
          { at, kind: AttrSet(false, [rest]), }
        }
        if seen.get(name) is Some(i) {
          guard out[i]
            is Assign(pos, oldpath, { kind: AttrSet(a, earlier), .. }) &&
            current.kind is AttrSet(b, more) else {
            raise Syntax(at, "attribute '\{name}' is already defined")
          }
          let combined = merge_bindings(earlier + more, depth + 1)
          out[i] = Assign(pos, oldpath, {
            at: pos,
            kind: AttrSet(a || b, combined),
          })
        } else {
          seen[name] = out.length()
          out.push(Assign(at, [path[0]], current))
        }
      }
    }
  }
  out
}
