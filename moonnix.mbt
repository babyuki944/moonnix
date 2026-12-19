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

///|
/// Evaluate a closed module in an explicit read-only filesystem.
pub fn eval_in(
  source : String,
  filename : String,
  files : @vfs.Files,
  trace~ : (String) -> Unit = fn(_) { () },
) -> Json raise @syntax.Diagnostic {
  @eval.evaluate(parse(source), filename~, files~, trace~).to_json()
}

///|
/// Read an entry point and its imports from an in-memory snapshot.
pub fn eval_files(
  entries : Map[String, String],
  entry : String,
  search~ : Array[(String, String)] = [],
) -> Json raise @syntax.Diagnostic {
  let filename = @vfs.clean("/" + entry)
  let files = @vfs.memory(entries, search~)
  let at : @syntax.Position = { offset: 0, line: 1, column: 1, }
  guard (files.read)(filename) is Some(bytes) else {
    raise @syntax.Evaluation(at, "missing entry file " + filename)
  }
  let source = @utf8.decode(bytes[:]) catch {
    _ => raise @syntax.Evaluation(at, "entry must be UTF-8")
  }
  eval_in(source, filename, files)
}

///|
/// Resolve input references in a version 7 flake.lock document.
pub fn parse_flake_lock(source : String) -> @flake.Graph raise @flake.LockError {
  @flake.parse(source)
}

///|
/// Inspect an ATerm build description without invoking the builder.
pub fn parse_drv(source : String) -> @drv.Derivation raise @drv.ParseError {
  @drv.parse(source)
}

///|
/// Display values such as functions that have no JSON representation.
pub fn render_in(
  source : String,
  filename : String,
  files : @vfs.Files,
) -> String raise @syntax.Diagnostic {
  @eval.evaluate(parse(source), filename~, files~).render()
}
