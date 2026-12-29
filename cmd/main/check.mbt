///|
/// Validate without evaluating the expression or opening imported files.
fn check_source(source : String, label : String) -> Bool {
  let name = @vfs.base(label.replace_all(old="\\", new="/"))
  if name == "flake.lock" {
    ignore(@moonnix.parse_flake_lock(source)) catch {
      error => {
        println("\{label}: \{error}")
        return false
      }
    }
  } else if name.has_suffix(".drv") {
    ignore(@moonnix.parse_drv(source)) catch {
      error => {
        println("\{label}: \{error}")
        return false
      }
    }
  } else {
    try {
      let expr = @moonnix.parse(source)
      @syntax.resolve(expr, @eval.global_names())
    } catch {
      error => {
        println("\{label}:\{error.render(source)}")
        return false
      }
    }
  }
  println("OK \{label}")
  true
}

///|
/// Process every path even if an earlier file has failed.
fn check_files(paths : ArrayView[String]) -> Unit {
  if paths.is_empty() || paths.any(p => p.has_prefix("-")) {
    cli_error("Expected check --file PATH [PATH ...]", 2)
  }
  let mut failed = false
  for path in paths {
    let source = @fs.read_file_to_string(path) catch {
      @fs.IOError(reason) => {
        println("\{path}: \{reason}")
        failed = true
        continue
      }
    }
    if !check_source(source, path) {
      failed = true
    }
  }
  if failed {
    @env.exit(1)
  }
}
