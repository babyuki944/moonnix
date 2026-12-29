///|
priv struct Session {
  files : @vfs.Files
  imports : Map[String, Thunk]
  trace : (String) -> Unit
}

///|
fn new_session(files : @vfs.Files, trace : (String) -> Unit) -> Session {
  { files, imports: Map([]), trace, }
}

///|
fn resolve_path(raw : String, file : String, fs : @vfs.Files) -> String {
  if raw.has_prefix("/") {
    return @vfs.clean(raw)
  }
  if raw.has_prefix("~/") {
    return @vfs.clean(
      fs.variables.get("HOME").unwrap_or("~") + "/" + raw[2:].to_owned(),
    )
  }
  if file == "<expression>" {
    raw
  } else {
    @vfs.clean(@vfs.dir(file) + "/" + raw)
  }
}

///|
fn find_file(
  e : Engine,
  paths : Value,
  key : String,
  files : @vfs.Files,
  at : @syntax.Position,
) -> String raise @syntax.Diagnostic {
  for item in expect_list(paths, at) {
    let attrs = expect_set(item.force(e), at)
    let prefix = if attrs.get("prefix") is Some(t) {
      expect_string(t.force(e), at)
    } else {
      ""
    }
    if !prefix.is_empty() && key != prefix && !key.has_prefix((prefix + "/")[:]) {
      continue
    }
    let dir = e.coerce_string(
      require_field(attrs, "path", at).force(e),
      at,
      false,
    )
    let path = @vfs.clean(dir + "/" + key[prefix.length():].to_owned())
    if (files.kind)(path) is Some(_) {
      return path
    }
  }
  if key.has_prefix("nix/") && files.variables.get("NIX_LIB") is Some(lib) {
    let candidate = @vfs.clean(lib + "/" + key[4:].to_owned())
    if (files.kind)(candidate) is Some(_) {
      return candidate
    }
  }
  raise @syntax.Catchable(at, "file not found in search path: " + key)
}

///|
fn install_files(
  fields : Map[String, Thunk],
  session : Session,
  at : @syntax.Position,
) -> Unit {
  for
    name in [
      "import", "scopedImport", "readFile", "readDir", "readFileType", "pathExists",
      "hashFile", "baseNameOf", "dirOf", "toPath", "getEnv", "findFile",
    ] {
    let arity = match name {
      "scopedImport" | "hashFile" | "findFile" => 2
      _ => 1
    }
    fields[name] = ready(
      at,
      Primitive(
        builtin(arity, (e, args, pos) => file_call(session, e, name, args, pos)),
        [],
      ),
    )
  }
  let paths = session.files.search.map(pair => {
    let (prefix, path) = pair
    ready(
      at,
      Set(
        Map([("prefix", ready(at, Str(prefix))), ("path", ready(at, Str(path)))]),
      ),
    )
  })
  fields["nixPath"] = ready(at, List(paths))
  fields["currentSystem"] = ready(
    at,
    Str(session.files.variables.get("system").unwrap_or("unknown")),
  )
}

///|
fn file_call(
  s : Session,
  e : Engine,
  op : String,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let fs = s.files
  let v = args[args.length() - 1].force(e)
  let raw = e.coerce_string(v, at, false)
  match op {
    "getEnv" => return Str(fs.variables.get(raw).unwrap_or(""))
    "findFile" => return Path(find_file(e, args[0].force(e), raw, fs, at))
    "baseNameOf" => return Str(@vfs.base(raw))
    "dirOf" =>
      return if v is Path(_) { Path(@vfs.dir(raw)) } else { Str(@vfs.dir(raw)) }
    _ => ()
  }
  guard raw.has_prefix("/") else {
    raise @syntax.Evaluation(at, "expected an absolute path")
  }
  let path = @vfs.clean(raw)
  let kind = (fs.kind)(path)
  match op {
    "toPath" => Str(path)
    "pathExists" =>
      Boolean(
        kind is Some(_) &&
        (
          !(raw.has_suffix("/") || raw.has_suffix("/.")) ||
          kind == Some("directory")
        ),
      )
    "readFileType" => {
      guard kind is Some(t) else {
        raise @syntax.Evaluation(at, "missing file: " + path)
      }
      Str(t)
    }
    "readDir" => {
      guard (fs.names)(path) is Some(names) else {
        raise @syntax.Evaluation(at, "cannot read directory: " + path)
      }
      let attrs = Map([])
      for name in names {
        let child = @vfs.clean(path + "/" + name)
        attrs[name] = ready(at, Str((fs.kind)(child).unwrap_or("unknown")))
      }
      Set(attrs)
    }
    "readFile" | "hashFile" => {
      guard (fs.read)(path) is Some(data) else {
        raise @syntax.Evaluation(at, "cannot read file: " + path)
      }
      if op == "hashFile" {
        return digest(expect_string(args[0].force(e), at), data, at)
      }
      Str(decode_file(data, at))
    }
    _ => {
      let file = if kind == Some("directory") {
        @vfs.clean(path + "/default.nix")
      } else {
        path
      }
      let extra = if op == "scopedImport" {
        expect_set(args[0].force(e), at)
      } else {
        Map([])
      }
      if extra.is_empty() && s.imports.get(file) is Some(t) {
        return t.force(e)
      }
      let imported = delay(at, runner => {
        guard (fs.read)(file) is Some(data) else {
          raise @syntax.Evaluation(at, "cannot import " + file)
        }
        let source = decode_file(data, at)
        runner.evaluate_module(@syntax.parse(source), file, s, extra) catch {
          @syntax.Syntax(pos, reason) => {
            let diagnostic : @syntax.Diagnostic = @syntax.Syntax(pos, reason)
            raise @syntax.Syntax(at, "in \{file}:\{diagnostic.render(source)}")
          }
          other => raise other
        }
      })
      if extra.is_empty() {
        s.imports[file] = imported
      }
      imported.force(e)
    }
  }
}

///|
fn decode_file(
  bytes : Bytes,
  at : @syntax.Position,
) -> String raise @syntax.Diagnostic {
  @utf8.decode(bytes[:]) catch {
    _ => raise @syntax.Evaluation(at, "invalid UTF-8 file")
  }
}
