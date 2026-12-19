///|
fn text_op(op : String, arity : Int32) -> Builtin {
  builtin(arity, (e, args, at) => {
    let value = args[0].force(e)
    if op == "toXML" {
      let xml = "<?xml version='1.0' encoding='utf-8'?>\n<expr>\n" +
        e.xml(value, "  ", at) +
        "</expr>\n"
      return Str(xml)
    }
    if op == "replaceStrings" {
      return replace_all_strings(e, args, at)
    }
    let s = expect_string(value, at)
    match op {
      "splitVersion" => List(version_parts(s).map(part => ready(at, Str(part))))
      "parseDrvName" => drv_name(s, at)
      "compareVersions" =>
        Integer(
          version_order(s, expect_string(args[1].force(e), at)).to_int64(),
        )
      "fromTOML" => {
        let table = @toml.parse(s) catch {
          _ => raise @syntax.Evaluation(at, "invalid TOML")
        }
        toml_value(table, at, 0)
      }
      _ => {
        let input = expect_string(args[1].force(e), at)
        let flags = @moonregex.posix
        if op == "match" {
          let result = @moonregex.full(s[:], input, flags~, limit=1000000) catch {
            _ =>
              raise @syntax.Evaluation(
                at, "invalid or too complex regular expression",
              )
          }
          match result {
            None => Nil
            Some(hit) => captures(hit, at)
          }
        } else {
          let hits = @moonregex.finditer(s[:], input, flags~, limit=1000000) catch {
            _ =>
              raise @syntax.Evaluation(
                at, "invalid or too complex regular expression",
              )
          }
          let mut offset = 0
          let out = []
          for hit in hits {
            let start = hit.before().length()
            out.push(ready(at, Str(input[offset:start].to_owned())))
            out.push(ready(at, captures(hit, at)))
            offset = start + hit.content().length()
          }
          out.push(ready(at, Str(input[offset:].to_owned())))
          List(out)
        }
      }
    }
  })
}

///|
fn captures(hit : @moonregex.Match, at : @syntax.Position) -> Value {
  List(
    hit
    .groups()
    .map(group => {
      ready(
        at,
        match group {
          Some(text) => Str(text)
          None => Nil
        },
      )
    }),
  )
}

///|
fn replace_all_strings(
  e : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let keys = expect_list(args[0].force(e), at)
  let replacements = expect_list(args[1].force(e), at)
  if keys.length() != replacements.length() {
    raise @syntax.Evaluation(at, "replacement list length mismatch")
  }
  let needles = []
  for item in keys {
    needles.push(expect_string(item.force(e), at))
  }
  let refs = Map([])
  let text = e.coerce_string(args[2].force(e), at, false, refs~)
  let mut offset = 0
  let out = StringBuilder()
  while offset <= text.length() {
    let mut advanced = false
    for i, needle in needles {
      if text[offset:].has_prefix(needle[:]) {
        out.write_string(
          e.coerce_string(replacements[i].force(e), at, false, refs~),
        )
        offset += needle.length()
        advanced = !needle.is_empty()
        break
      }
    }
    if advanced {
      continue
    }
    if offset == text.length() {
      break
    }
    let c = text.get_char(offset).unwrap()
    out.write_char(c)
    offset += if c.to_int() > 65535 { 2 } else { 1 }
  }
  contextual(out.to_string(), refs)
}

///|
fn toml_value(
  v : @toml.TomlValue,
  at : @syntax.Position,
  depth : Int32,
) -> Value raise @syntax.Diagnostic {
  if depth > 128 {
    raise @syntax.Evaluation(at, "TOML nesting limit exceeded")
  }
  match v {
    TomlInteger(i) => Integer(i)
    TomlString(s) => Str(s)
    TomlFloat(f) => finite(f, at)
    TomlBoolean(b) => Boolean(b)
    TomlDateTime(_) =>
      raise @syntax.Evaluation(
        at, "TOML timestamps require an experimental feature",
      )
    TomlTable(fields) => {
      let out = Map([])
      for name, item in fields {
        out[name] = ready(at, toml_value(item, at, depth + 1))
      }
      Set(out)
    }
    TomlArray(xs) => {
      let out = []
      for item in xs {
        out.push(ready(at, toml_value(item, at, depth + 1)))
      }
      List(out)
    }
  }
}
