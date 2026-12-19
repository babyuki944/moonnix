///|
fn position_value(at : @syntax.Position, filename : String) -> Value {
  Set(
    Map([
      ("line", ready(at, Integer(at.line.to_int64()))),
      ("column", ready(at, Integer(at.column.to_int64()))),
      ("file", ready(at, Str(filename))),
    ]),
  )
}

///|
fn digest(
  algorithm : String,
  data : Bytes,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let bytes = match algorithm {
    "sha256" => @crypto.sha256(data)
    "sha512" => @crypto.sha512(data)
    "sha1" => @crypto.sha1(data)
    "md5" => @crypto.md5(data)
    _ => raise @syntax.Evaluation(at, "unsupported hash type")
  }
  Str(@crypto.bytes_to_hex_string(bytes))
}

///|
fn force_tree(
  e : Engine,
  t : Thunk,
  seen : Array[Thunk],
) -> Unit raise @syntax.Diagnostic {
  for x in seen {
    if physical_equal(t, x) {
      return
    }
  }
  e.enter(t.at)
  defer e.leave()
  seen.push(t)
  match t.force(e) {
    List(items) =>
      for x in items {
        force_tree(e, x, seen)
      }
    Set(fields) =>
      for key in sorted_keys(fields) {
        force_tree(e, fields[key], seen)
      }
    _ => ()
  }
}

///|
fn control(
  op : String,
  arity : Int32,
  trace : (String) -> Unit,
  filename : String,
) -> Builtin {
  builtin(arity, (e, args, at) => {
    match op {
      "tryEval" => {
        let mut ok = true
        let result = args[0].force(e) catch {
          @syntax.Catchable(_, _) => {
            ok = false
            Boolean(false)
          }
          error => raise error
        }
        Set(
          Map([
            ("success", ready(at, Boolean(ok))),
            ("value", ready(at, result)),
          ]),
        )
      }
      "abort" =>
        raise @syntax.Evaluation(
          at,
          "aborted: " + expect_string(args[0].force(e), at),
        )
      "hashString" =>
        digest(
          expect_string(args[0].force(e), at),
          @utf8.encode(expect_string(args[1].force(e), at)),
          at,
        )
      "unsafeGetAttrPos" => {
        let key = expect_string(args[0].force(e), at)
        let fields = expect_set(args[1].force(e), at)
        guard fields.get(key) is Some(v) && !fields.contains("builtins") else {
          return Nil
        }
        position_value(v.at, filename)
      }
      "addErrorContext" =>
        args[1].force(e) catch {
          @syntax.Evaluation(pos, msg) =>
            raise @syntax.Evaluation(
              pos,
              expect_string(args[0].force(e), at) + ": " + msg,
            )
          other => raise other
        }
      _ => {
        match op {
          "deepSeq" => force_tree(e, args[0], [])
          "seq" => ignore(args[0].force(e))
          "trace" => {
            let value = args[0].force(e)
            trace(
              match value {
                Str(s) | Context(s, _) => s
                Integer(n) => n.to_string()
                _ => "<" + value.type_name() + ">"
              },
            )
          }
          _ => ()
        }
        args[1].force(e)
      }
    }
  })
}

///|
// Nix encodes five-bit groups in descending order. This is a label
// for a future output, never a claim that a store object exists.
fn output_placeholder(name : String) -> Value {
  let bytes = @crypto.sha256(@utf8.encode("nix-output:" + name))
  let alphabet = "0123456789abcdfghijklmnpqrsvwxyz".to_array()
  let result = StringBuilder()
  result.write_char('/')
  for i in 0..<52 {
    let bit = (51 - i) * 5
    let index = bit / 8
    let high = if index + 1 < bytes.length() {
      bytes[index + 1].to_int()
    } else {
      0
    }
    let word = bytes[index].to_int() + high * 256
    result.write_char(alphabet[(word >> (bit % 8)) % 32])
  }
  Str(result.to_string())
}
