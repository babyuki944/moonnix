///|
fn absolute(name : String) -> String {
  let path = name.replace_all(old="\\", new="/")
  if path.has_prefix("/") {
    return @vfs.clean(path)
  }
  if path.length() > 1 && path[1:2] == ":" {
    return @vfs.clean("/" + path)
  }
  let base = @env.current_dir().unwrap_or(".").replace_all(old="\\", new="/")
  @vfs.clean("/" + base + "/" + path)
}

///|
fn native_path(name : String) -> String {
  if name.length() > 2 && name[2:3] == ":" {
    name[1:].to_owned()
  } else {
    name
  }
}

///|
fn file_kind(root : String, path : String) -> String? {
  if path != root &&
    !path.has_prefix((root.trim_end(chars="/").to_owned() + "/")[:]) {
    return None
  }
  let mut cursor = root
  let rest = path[root.length():]
  for item in rest.split("/") {
    if item.is_empty() {
      continue
    }
    if item.contains(":") || item.contains("\\") || item == ".." {
      return None
    }
    cursor = @vfs.clean(cursor + "/" + item.to_owned())
    let k = @fs.kind(native_path(cursor)[:], follow_symlink=false) catch {
      _ => return None
    }
    if k is SymLink {
      return if cursor == path { Some("symlink") } else { None }
    }
  }
  let k = @fs.kind(native_path(path)[:], follow_symlink=false) catch {
    _ => return None
  }
  Some(
    match k {
      Directory => "directory"
      Regular => "regular"
      SymLink => "symlink"
      _ => "unknown"
    },
  )
}

///|
// The CLI exposes the entry directory for trusted local configurations.
// Use the memory API for untrusted input, without granting host access.
fn host_files(
  root : String,
  variables : Map[String, String],
  includes : Array[(String, String)],
) -> @vfs.Files {
  {
    read: path => {
      if file_kind(root, path) != Some("regular") {
        return None
      }
      Some(@fs.read_file_to_bytes(native_path(path)) catch { _ => return None })
    },
    kind: path => file_kind(root, path),
    names: path => {
      if file_kind(root, path) != Some("directory") {
        return None
      }
      Some(
        (@fs.read_dir(native_path(path)) catch { _ => return None }).to_owned(),
      )
    },
    variables,
    search: if includes.is_empty() {
      [("", root)]
    } else {
      includes
    },
  }
}
