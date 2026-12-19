///|
/// Version of the MoonNix module and command-line tool.
pub let version : String = "0.1.0"

///|
/// Parse a Nix expression and retain its source locations.
pub fn parse(source : String) -> @syntax.Expr raise @syntax.Diagnostic {
  @syntax.parse(source)
}

///|
/// Evaluate a Nix expression. Members of lists and sets are computed on demand.
pub fn eval(source : String) -> @eval.Value raise @syntax.Diagnostic {
  @eval.evaluate(parse(source))
}

///|
/// Evaluate a Nix expression and force the resulting JSON data.
pub fn eval_to_json(source : String) -> Json raise @syntax.Diagnostic {
  eval(source).to_json()
}

///|
/// Encode a parsed syntax tree and its locations as JSON.
pub fn ast_to_json(source : String) -> Json raise @syntax.Diagnostic {
  let expr = parse(source)
  @syntax.resolve(expr, @eval.global_names())
  ToJson::to_json(expr)
}
