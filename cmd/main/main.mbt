///|
let usage : String =
  #|MoonNix evaluates a Nix expression or prints its syntax tree.
  #|
  #|  moon run cmd/main -- eval --expr '1 + 2'
  #|  moon run cmd/main -- eval --file examples/demo.nix
  #|  moon run cmd/main -- ast --expr '{ a = 1; }.a'
  #|  moon run cmd/main -- --version

///|
fn[T] cli_error(message : String, status : Int32) -> T {
  println(message)
  @env.exit(status)
}

///|
fn run(command : String, source : String, label : String) -> Unit {
  let result = try {
    if command == "eval" {
      @moonnix.eval_to_json(source)
    } else {
      @moonnix.ast_to_json(source)
    }
  } catch {
    diagnostic =>
      cli_error("\{label}:\{@syntax.Diagnostic::render(diagnostic, source)}", 1)
  }
  println(result.stringify(indent=2, escape_slash=false))
}

///|
fn main {
  let args = @env.args()
  match args[1:] {
    [] | ["--help" | "-h"] => println(usage)
    ["--version" | "-V"] => println("MoonNix \{@moonnix.version}")
    ["eval" | "ast" as command, "--expr", source] =>
      run(command, source, "<expression>")
    ["eval" | "ast" as command, "--file", path] => {
      let source = @fs.read_file_to_string(path) catch {
        @fs.IOError(reason) => cli_error("\{path}: \{reason}", 1)
      }
      run(command, source, path)
    }
    _ => cli_error("Expected eval or ast with --expr or --file.\n\n\{usage}", 2)
  }
}
