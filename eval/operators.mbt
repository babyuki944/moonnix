///|
fn parse_number(
  text : String,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  if text.contains(".") || text.contains("e") || text.contains("E") {
    let value = @string.parse_double(text[:]) catch {
      _ => raise @syntax.Evaluation(at, "invalid float '\{text}'")
    }
    finite(value, at)
  } else {
    let value = @string.parse_int64(text[:]) catch {
      _ =>
        raise @syntax.Evaluation(
          at, "integer is outside the signed 64-bit range",
        )
    }
    Integer(value)
  }
}

///|
fn finite(
  value : Double,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  if value.is_inf() || value.is_nan() {
    raise @syntax.Evaluation(at, "floating-point result is not finite")
  }
  Real(value)
}

///|
fn min_int64() -> Int64 {
  -9223372036854775807L - 1L
}

///|
// Unicode scalar ordering is the same as ordering valid UTF-8 byte sequences.
fn compare_text(left : String, right : String) -> Int32 {
  let lhs = left.iter()
  let rhs = right.iter()
  for ;; {
    match (lhs.next(), rhs.next()) {
      (Some(a), Some(b)) if a == b => continue
      (Some(a), Some(b)) => return a.to_int().compare(b.to_int())
      (Some(_), None) => return 1
      (None, Some(_)) => return -1
      (None, None) => return 0
    }
  }
}

///|
fn int_arithmetic(
  operator : String,
  a : Int64,
  b : Int64,
  at : @syntax.Position,
) -> Int64 raise @syntax.Diagnostic {
  let (answer, overflow) = match operator {
    "+" => {
      let answer = a + b
      (answer, (b > 0L && answer < a) || (b < 0L && answer > a))
    }
    "-" => {
      let answer = a - b
      (answer, (b > 0L && answer > a) || (b < 0L && answer < a))
    }
    "*" => {
      let answer = a * b
      let overflow = if b == -1L {
        a == min_int64()
      } else {
        b != 0L && answer / b != a
      }
      (answer, overflow)
    }
    "/" => {
      if b == 0L {
        raise @syntax.Evaluation(at, "division by zero")
      }
      if a == min_int64() && b == -1L {
        (0L, true)
      } else {
        (a / b, false)
      }
    }
    _ => raise @syntax.Evaluation(at, "unknown numeric operator '\{operator}'")
  }
  if overflow {
    raise @syntax.Evaluation(at, "signed 64-bit integer overflow")
  }
  answer
}

///|
fn numeric_value(
  value : Value,
  at : @syntax.Position,
) -> Double raise @syntax.Diagnostic {
  match value {
    Integer(number) => number.to_double()
    Real(number) => number
    _ =>
      raise @syntax.Evaluation(
        at,
        "expected a number, found \{value.type_name()}",
      )
  }
}

///|
fn arithmetic(
  operator : String,
  lhs : Value,
  rhs : Value,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  match (operator, lhs, rhs) {
    ("+", Str(a), Str(b) | Path(b)) => Str(a + b)
    ("+", Path(a), Str(b) | Path(b)) => Path(@vfs.clean(a + b))
    (_, Integer(a), Integer(b)) => Integer(int_arithmetic(operator, a, b, at))
    _ => {
      let a = numeric_value(lhs, at)
      let b = numeric_value(rhs, at)
      match operator {
        "+" => finite(a + b, at)
        "-" => finite(a - b, at)
        "*" => finite(a * b, at)
        "/" =>
          if b == 0.0 {
            raise @syntax.Evaluation(at, "division by zero")
          } else {
            finite(a / b, at)
          }
        _ =>
          raise @syntax.Evaluation(at, "unknown numeric operator '\{operator}'")
      }
    }
  }
}

///|
fn Engine::equals(
  self : Engine,
  lhs : Value,
  rhs : Value,
  at : @syntax.Position,
) -> Bool raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match (lhs, rhs) {
    (Nil, Nil) => true
    (Boolean(a), Boolean(b)) => a == b
    (Integer(a), Integer(b)) => a == b
    (Real(a), Real(b)) => a == b
    (Integer(a), Real(b)) | (Real(b), Integer(a)) => a.to_double() == b
    (Str(a) | Context(a, _), Str(b) | Context(b, _)) | (Path(a), Path(b)) =>
      a == b
    (List(a), List(b)) => {
      if physical_equal(a, b) {
        return true
      }
      if a.length() != b.length() {
        return false
      }
      for index, item in a {
        if !self.thunks_equal(item, b[index], at) {
          return false
        }
      }
      true
    }
    (Set(a), Set(b)) => {
      if a.get("type") is Some(ta) &&
        b.get("type") is Some(tb) &&
        a.get("outPath") is Some(pa) &&
        b.get("outPath") is Some(pb) &&
        ta.force(self) is Str("derivation") &&
        tb.force(self) is Str("derivation") {
        return self.thunks_equal(pa, pb, at)
      }
      if physical_equal(a, b) {
        return true
      }
      if a.length() != b.length() {
        return false
      }
      for name in sorted_keys(a) {
        guard b.get(name) is Some(other) else { return false }
        if !self.thunks_equal(a[name], other, at) {
          return false
        }
      }
      true
    }
    _ => false
  }
}

///|
fn Engine::thunks_equal(
  self : Engine,
  a : Thunk,
  b : Thunk,
  at : @syntax.Position,
) -> Bool raise @syntax.Diagnostic {
  physical_equal(a, b) || self.equals(a.force(self), b.force(self), at)
}

///|
fn Engine::compare(
  self : Engine,
  lhs : Value,
  rhs : Value,
  at : @syntax.Position,
) -> Int32 raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  match (lhs, rhs) {
    (Integer(a), Integer(b)) => a.compare(b)
    (Str(a) | Context(a, _), Str(b) | Context(b, _)) | (Path(a), Path(b)) =>
      compare_text(a, b)
    (List(a), List(b)) => {
      for index in 0..<a.length().min(b.length()) {
        let left = a[index].force(self)
        let right = b[index].force(self)
        if !self.equals(left, right, at) {
          return self.compare(left, right, at)
        }
      }
      a.length().compare(b.length())
    }
    _ => numeric_value(lhs, at).compare(numeric_value(rhs, at))
  }
}

///|
fn Engine::binary(
  self : Engine,
  operator : String,
  lhs : Value,
  right : Thunk,
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  match operator {
    "&&" =>
      return Boolean(
        expect_bool(lhs, at) && expect_bool(right.force(self), right.at),
      )
    "||" =>
      return Boolean(
        expect_bool(lhs, at) || expect_bool(right.force(self), right.at),
      )
    "->" =>
      return Boolean(
        !expect_bool(lhs, at) || expect_bool(right.force(self), right.at),
      )
    _ => ()
  }
  let rhs = right.force(self)
  if operator == "+" && lhs is (Str(_) | Context(_, _) | Set(_)) {
    let refs = Map([])
    let a = self.coerce_string(lhs, at, false, refs~)
    let b = self.coerce_string(rhs, at, false, refs~)
    return contextual(a + b, refs)
  }
  match operator {
    "==" => Boolean(self.equals(lhs, rhs, at))
    "!=" => Boolean(!self.equals(lhs, rhs, at))
    "<" => Boolean(self.compare(lhs, rhs, at) < 0)
    "<=" => Boolean(self.compare(lhs, rhs, at) <= 0)
    ">" => Boolean(self.compare(lhs, rhs, at) > 0)
    ">=" => Boolean(self.compare(lhs, rhs, at) >= 0)
    "++" => List(expect_list(lhs, at) + expect_list(rhs, right.at))
    "//" => {
      let fields = expect_set(lhs, at).copy()
      for name, field in expect_set(rhs, right.at) {
        fields[name] = field
      }
      Set(fields)
    }
    _ => arithmetic(operator, lhs, rhs, at)
  }
}
