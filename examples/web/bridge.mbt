///|
// Transfer Unicode scalars instead of exposing a compiler-specific string ABI.
let input : Array[Char] = []

///|
let output : Array[Char] = []

///|
#export_name("reset")
pub fn reset() -> Unit {
  input.clear()
  output.clear()
}

///|
#export_name("push_scalar")
pub fn push_scalar(code : Int32) -> Unit {
  if code.to_char() is Some(c) {
    input.push(c)
  }
}

///|
#export_name("run_nix")
pub fn run_nix(mode : Int32) -> Int32 {
  let source = String::from_array(input[:])
  let text = try {
    match mode {
      1 => @moonnix.ast_to_json(source).stringify(indent=2, escape_slash=false)
      2 => @moonnix.eval(source).render()
      _ => @moonnix.eval_to_json(source).stringify(indent=2, escape_slash=false)
    }
  } catch {
    error => error.render(source)
  }
  output.clear()
  for c in text {
    output.push(c)
  }
  output.length()
}

///|
#export_name("read_scalar")
pub fn read_scalar(index : Int32) -> Int32 {
  if index >= 0 && index < output.length() {
    output[index].to_int()
  } else {
    -1
  }
}
