///|
test "strip common indentation and trailing blank line" {
  assert_eq(
    @moonnix.eval_to_json("''  \n    one\n      two\n  ''"),
    Json::string("one\n  two\n"),
  )
}

///|
test "interpolation is opaque during indentation removal" {
  let source =
    #|''
    #|  ${"foo\nbar"}
    #|    end
    #|''
  assert_eq(@moonnix.eval_to_json(source), Json::string("foo\nbar\n  end\n"))
}

///|
test "escaped dollars quotes and control characters" {
  let source =
    #|''a'''b''${c}''\n''\t!''
  assert_eq(@moonnix.eval_to_json(source), Json::string("a''b${c}\n\t!"))
}

///|
test "empty strings, CRLF, tabs and blank lines" {
  assert_eq(@moonnix.eval_to_json("''   ''"), Json::string(""))
  assert_eq(
    @moonnix.eval_to_json("''\r\n a\r\n\r\n \tb\r\n''"),
    Json::string("a\n\n\tb\n"),
  )
}

///|
test "unterminated indentation" {
  try @moonnix.parse("''oops") catch {
    e => assert_true(Show::to_string(e).contains("unterminated"))
  } noraise {
    _ => fail("expected syntax error")
  }
}
