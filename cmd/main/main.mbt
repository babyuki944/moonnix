///|
let usage : String =
  #|MoonNix evaluates a Nix expression or prints its syntax tree.
  #|
  #|  moon run cmd/main -- eval --expr '1 + 2'
  #|  moon run cmd/main -- eval --file examples/demo.nix
  #|  moon run cmd/main -- ast --expr '{ a = 1; }.a'
  #|  moon run cmd/main -- eval --file examples/multi/main.nix
  #|  moon run cmd/main -- eval --root examples/multi --expr 'import ./defaults.nix'
  #|  moon run cmd/main -- lock --file examples/flake.lock
  #|  moon run cmd/main -- drv --file examples/demo.drv
  #|  moon run cmd/main -- --version

///|
fn[T] cli_error(message : String, status : Int32) -> T {
  println(message)
  @env.exit(status)
}

///|
fn run(
  command : String,
  source : String,
  label : String,
  root? : String,
  variables~ : Map[String, String] = Map([]),
) -> Unit {
  if command == "drv" {
    let description = @moonnix.parse_drv(source) catch {
      err => cli_error(label + ": " + Show::to_string(err), 1)
    }
    println(
      ToJson::to_json(description).stringify(indent=2, escape_slash=false),
    )
    return
  }
  if command == "lock" {
    let graph = @moonnix.parse_flake_lock(source) catch {
      err => cli_error(label + ": " + Show::to_string(err), 1)
    }
    println(ToJson::to_json(graph).stringify(indent=2, escape_slash=false))
    return
  }
  let result = try {
    if command == "eval" {
      if root is Some(dir) {
        let filename = @vfs.clean(
          dir + "/" + @vfs.base(label.replace_all(old="\\", new="/")),
        )
        @moonnix.eval_in(source, filename, host_files(dir, variables))
      } else {
        @moonnix.eval_to_json(source)
      }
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
    ["eval", "--root", root, "--expr", source] =>
      run("eval", source, "expression.nix", root=absolute(root))
    ["eval" | "ast" | "lock" | "drv" as command, "--file", path, .. options] => {
      let variables = Map([])
      match options {
        [] => ()
        ["--env", key] => variables[key] = @env.get_env_var(key).unwrap_or("")
        _ => cli_error("Expected --env NAME", 2)
      }
      let source = @fs.read_file_to_string(path) catch {
        @fs.IOError(reason) => cli_error("\{path}: \{reason}", 1)
      }
      run(command, source, path, root=@vfs.dir(absolute(path)), variables~)
    }
    _ => cli_error("Expected eval, ast, lock or drv.\n\n\{usage}", 2)
  }
}
