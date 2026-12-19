///|
/// Read-only capabilities. Paths are slash-separated and normalized before
/// any callbacks run. A missing capability has no host access.
pub(all) struct Files {
  read : (String) -> Bytes?
  kind : (String) -> String?
  names : (String) -> Array[String]?
  variables : Map[String, String]
  search : Array[(String, String)]
}

///|
pub fn clean(path : String) -> String {
  let absolute = path.has_prefix("/")
  let parts : Array[String] = []
  for segment in path.split("/") {
    let s = segment.to_owned()
    if s == "" || s == "." {
      continue
    }
    if s == ".." {
      if !parts.is_empty() && parts[parts.length() - 1] != ".." {
        ignore(parts.pop())
        continue
      }
      if absolute {
        continue
      }
    }
    parts.push(s)
  }
  let result = parts.join("/")
  if absolute {
    "/" + result
  } else if result == "" {
    "."
  } else {
    result
  }
}

///|
pub fn dir(path : String) -> String {
  match path.rev_split_once("/") {
    Some((prefix, _)) => if prefix.is_empty() { "/" } else { prefix.to_owned() }
    None => "."
  }
}

///|
pub fn base(path : String) -> String {
  let p = path.trim_end(chars="/")
  match p.rev_split_once("/") {
    Some((_, name)) => name.to_owned()
    None => p.to_owned()
  }
}

///|
/// Take a snapshot so that a lazy value cannot observe subsequent edits.
pub fn memory(
  entries : Map[String, String],
  variables~ : Map[String, String] = Map([]),
  search~ : Array[(String, String)] = [],
) -> Files {
  let data : Map[String, Bytes] = Map([])
  let dirs : Map[String, Map[String, Bool]] = Map([("/", Map([]))])
  for name, text in entries {
    let file = clean("/" + name)
    data[file] = @utf8.encode(text)
    let mut cursor = file
    while cursor != "/" {
      let parent = dir(cursor)
      if !dirs.contains(parent) {
        dirs[parent] = Map([])
      }
      dirs[parent][base(cursor)] = true
      cursor = parent
    }
  }
  {
    read: name => data.get(name),
    kind: name => {
      if data.contains(name) {
        Some("regular")
      } else if dirs.contains(name) {
        Some("directory")
      } else {
        None
      }
    },
    names: name => {
      if dirs.get(name) is Some(children) {
        Some(children.keys().collect())
      } else {
        None
      }
    },
    variables: variables.copy(),
    search: search.copy(),
  }
}
