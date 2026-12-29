///|
let usage : String =
  #|MoonNix checks Nix files, evaluates expressions and inspects dependencies.
  #|
  #|  moon run cmd/main -- check --file examples/demo.nix examples/flake.lock examples/demo.drv
  #|  moon run cmd/main -- check --expr 'let x = 1; in x'
  #|  check exits with 0 on success, 1 for invalid files or 2 for invalid arguments.
  #|
  #|  moon run cmd/main -- eval --expr '1 + 2'
  #|  moon run cmd/main -- eval --file examples/demo.nix
  #|  moon run cmd/main -- ast --expr '{ a = 1; }.a'
  #|  moon run cmd/main -- eval --file examples/multi/main.nix
  #|  moon run cmd/main -- eval --root examples/multi --expr 'import ./defaults.nix'
  #|  moon run cmd/main -- lock --file examples/flake.lock
  #|  moon run cmd/main -- drv --file examples/demo.drv
  #|  moon run cmd/main -- show --expr '[ null (n: n) ]'
  #|  moon run cmd/main -- eval --file main.nix -I lib -I dep=vendor/dep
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
  includes~ : Array[(String, String)] = [],
) -> Unit {
  if command == "show" {
    let pretty = try {
      if root is Some(dir) {
        @moonnix.render_in(
          source,
          absolute(label),
          host_files(dir, variables, includes),
        )
      } else {
        @moonnix.eval(source).render()
      }
    } catch {
      err => cli_error("\{label}:\{err.render(source)}", 1)
    }
    println(pretty)
    return
  }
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
        @moonnix.eval_in(source, filename, host_files(dir, variables, includes))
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
    ["check", "--expr", source] =>
      if !check_source(source, "<expression>") {
        @env.exit(1)
      }
    ["check", "--file", .. paths] => check_files(paths)
    ["check", ..] =>
      cli_error(
        "Expected check --expr SOURCE or check --file PATH [PATH ...]", 2,
      )
    ["eval" | "show" | "ast" as command, "--expr", source] =>
      run(command, source, "<expression>")
    ["eval", "--root", root, "--expr", source] =>
      run("eval", source, "expression.nix", root=absolute(root))
    [
      "eval"
      | "show"
      | "ast"
      | "lock"
      | "drv" as command,
      "--file",
      path,
      .. options,
    ] => {
      if !options.is_empty() && command != "eval" && command != "show" {
        cli_error("Only eval and show accept file options", 2)
      }
      let variables = Map([])
      let dir = @vfs.dir(absolute(path))
      let includes = []
      if options.length() % 2 != 0 {
        cli_error("Expected a value for each file option", 2)
      }
      for i in 0..<(options.length() / 2) {
        let key = options[i * 2 + 1]
        match options[i * 2] {
          "--env" => variables[key] = @env.get_env_var(key).unwrap_or("")
          "--nix-lib" => variables["NIX_LIB"] = @vfs.clean(dir + "/" + key)
          "-I" => {
            let (prefix, rel) = match key.split_once("=") {
              Some((name, value)) => (name.to_owned(), value.to_owned())
              None => ("", key)
            }
            includes.push((prefix, @vfs.clean(dir + "/" + rel)))
          }
          _ => cli_error("Expected -I DIR, --nix-lib DIR or --env NAME", 2)
        }
      }
      let source = @fs.read_file_to_string(path) catch {
        @fs.IOError(reason) => cli_error("\{path}: \{reason}", 1)
      }
      run(command, source, path, root=dir, variables~, includes~)
    }
    _ =>
      cli_error("Expected check, eval, show, ast, lock or drv.\n\n\{usage}", 2)
  }
}
