///|
fn Engine::coerce_string(
  self : Engine,
  value : Value,
  at : @syntax.Position,
  convert_more : Bool,
  refs~ : Map[String, Json] = Map([]),
) -> String raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match value {
    Str(text) | Path(text) => text
    Context(text, _) => {
      collect_refs(value, refs)
      text
    }
    Integer(number) if convert_more => number.to_string()
    Real(number) if convert_more => number.to_string()
    Boolean(true) if convert_more => "1"
    Nil | Boolean(false) if convert_more => ""
    List(items) if convert_more => {
      let result = StringBuilder()
      for index, item in items {
        if index > 0 {
          result.write_char(' ')
        }
        result.write_string(
          self.coerce_string(item.force(self), item.at, true, refs~),
        )
      }
      result.to_string()
    }
    Set(fields) if fields.get("__toString") is Some(convert) => {
      let text = self.call(convert.force(self), ready(at, value), at)
      self.coerce_string(text, at, convert_more, refs~)
    }
    Set(fields) if fields.get("outPath") is Some(path) =>
      self.coerce_string(path.force(self), at, convert_more, refs~)
    _ =>
      raise @syntax.Evaluation(
        at,
        "cannot coerce type \{value.type_name()} to a string",
      )
  }
}

///|
fn concat_strings(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let refs = Map([])
  let sep = args[0].force(engine)
  let separator = expect_string(sep, at)
  let result = StringBuilder()
  for index, item in expect_list(args[1].force(engine), at) {
    if index > 0 {
      collect_refs(sep, refs)
      result.write_string(separator)
    }
    result.write_string(
      engine.coerce_string(item.force(engine), item.at, false, refs~),
    )
  }
  contextual(result.to_string(), refs)
}

///|
fn string_length(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let text = engine.coerce_string(args[0].force(engine), at, false)
  Integer(@utf8.encode(text).length().to_int64())
}

///|
fn substring(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let start = expect_integer(args[0].force(engine), at)
  let length = expect_integer(args[1].force(engine), at)
  let refs = Map([])
  let bytes = @utf8.encode(
    engine.coerce_string(args[2].force(engine), at, false, refs~),
  )
  if start < 0L {
    raise @syntax.Evaluation(at, "substring start cannot be negative")
  }
  let available = bytes.length().to_int64() - start
  if available <= 0L {
    return contextual("", refs)
  }
  let count = if length < 0L { available } else { length.min(available) }
  let slice = bytes[start.to_int():(start + count).to_int()]
  let result = @utf8.decode(slice) catch {
    _ => raise @syntax.Evaluation(at, "substring splits a UTF-8 character")
  }
  contextual(result, refs)
}

///|
fn to_string_value(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let refs = Map([])
  let text = engine.coerce_string(args[0].force(engine), at, true, refs~)
  contextual(text, refs)
}

///|
fn to_json_string(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let result = StringBuilder()
  write_compact_json(engine.encode(args[0].force(engine), at), result)
  Str(result.to_string())
}

///|
fn write_compact_json(value : Json, buffer : StringBuilder) -> Unit {
  match value {
    Object(fields) => {
      let keys = fields.keys().collect()
      keys.sort_by(compare_text)
      buffer.write_char('{')
      for index, key in keys {
        if index > 0 {
          buffer.write_char(',')
        }
        buffer.write_string(Json::string(key).stringify(escape_slash=false))
        buffer.write_char(':')
        write_compact_json(fields[key], buffer)
      }
      buffer.write_char('}')
    }
    Array(items) => {
      buffer.write_char('[')
      for index, item in items {
        if index > 0 {
          buffer.write_char(',')
        }
        write_compact_json(item, buffer)
      }
      buffer.write_char(']')
    }
    _ => buffer.write_string(value.stringify(escape_slash=false))
  }
}

///|
fn decode_json(
  value : Json,
  at : @syntax.Position,
  depth : Int32,
) -> Value raise @syntax.Diagnostic {
  if depth >= 128 {
    raise @syntax.Evaluation(at, "JSON nesting limit exceeded")
  }
  match value {
    Null => Nil
    True => Boolean(true)
    False => Boolean(false)
    String(text) => Str(text)
    Number(number, repr~) =>
      match repr {
        Some(text) => parse_number(text, at)
        None => finite(number, at)
      }
    Array(items) => {
      let result = []
      for item in items {
        result.push(ready(at, decode_json(item, at, depth + 1)))
      }
      List(result)
    }
    Object(fields) => {
      let result : Map[String, Thunk] = Map([])
      for name, item in fields {
        result[name] = ready(at, decode_json(item, at, depth + 1))
      }
      Set(result)
    }
  }
}

///|
fn from_json_string(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let text = expect_string(args[0].force(engine), at)
  let data = @json.parse(text[:], preserve_number_repr=true) catch {
    error => raise @syntax.Evaluation(at, "invalid JSON: \{error}")
  }
  decode_json(data, at, 0)
}
