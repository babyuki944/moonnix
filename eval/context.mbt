///|
// A string can carry references without performing store IO. Context objects
// retain Nix's path / allOutputs / outputs fields for offline analysis.
fn contextual(text : String, refs : Map[String, Json]) -> Value {
  if refs.is_empty() {
    Str(text)
  } else {
    Context(text, refs)
  }
}

///|
fn collect_refs(value : Value, refs : Map[String, Json]) -> Unit {
  if value is Context(_, more) {
    for path, entry in more {
      refs[path] = match (refs.get(path), entry) {
        (Some(Object(old)), Object(extra)) => {
          let merged = old.copy()
          for key, flag in extra {
            match (key, merged.get(key), flag) {
              ("outputs", Some(Array(left)), Array(right)) => {
                let both = left.copy()
                for item in right {
                  if !both.contains(item) {
                    both.push(item)
                  }
                }
                merged[key] = Json::array(both)
              }
              _ => merged[key] = flag
            }
          }
          Json::object(merged)
        }
        _ => entry
      }
    }
  }
}

///|
fn context_op(name : String) -> Builtin {
  builtin(if name == "appendContext" { 2 } else { 1 }, (engine, args, at) => {
    let value = args[0].force(engine)
    let text = expect_string(value, at)
    let refs = Map([])
    collect_refs(value, refs)
    match name {
      "getContext" => decode_json(Json::object(refs), at, 0)
      "hasContext" => Boolean(!refs.is_empty())
      "appendContext" => {
        let more = expect_set(args[1].force(engine), at)
        let extra : Map[String, Json] = Map([])
        for path, item in more {
          let props = expect_set(item.force(engine), at)
          let result : Map[String, Json] = Map([])
          for key, flag in props {
            match key {
              "path" | "allOutputs" =>
                if expect_bool(flag.force(engine), at) {
                  result[key] = Json::boolean(true)
                }
              "outputs" => {
                let outputs = expect_list(flag.force(engine), at)
                let out = []
                for v in outputs {
                  out.push(Json::string(expect_string(v.force(engine), at)))
                }
                if !out.is_empty() {
                  result[key] = Json::array(out)
                }
              }
              _ => raise @syntax.Evaluation(at, "invalid context key")
            }
          }
          if !result.is_empty() {
            extra[path] = Json::object(result)
          }
        }
        collect_refs(Context(text, extra), refs)
        contextual(text, refs)
      }
      "unsafeDiscardOutputDependency" => {
        for path, entry in refs {
          if entry is { "allOutputs": True, .. } {
            refs[path] = { "path": true }
          }
        }
        contextual(text, refs)
      }
      _ => Str(text)
    }
  })
}
