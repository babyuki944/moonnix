///|
/// A v7 lock graph with both the raw lock metadata and resolved edges.
/// A flake can legitimately point back at the root.
#derive(ToJson)
pub struct Graph {
  version : Int32
  root : String
  nodes : Map[String, Json]
  edges : Map[String, Map[String, String]]
  orphans : Array[String]
}

///|
pub(all) suberror LockError {
  InvalidLock(String)
}

///|
pub impl Show for LockError with fn output(self, logger) {
  let InvalidLock(reason) = self
  logger.write_string(reason)
}

///|
priv struct Resolver {
  root : String
  inputs : Map[String, Map[String, Json]]
  edges : Map[String, Map[String, String]]
}

///|
// Only cycles in the resolution of a follows path are errors.
fn Resolver::resolve(
  self : Resolver,
  node : String,
  key : String,
  stack : Array[(String, String)],
) -> String raise LockError {
  guard self.inputs.get(node) is Some(inputs) && inputs.get(key) is Some(value) else {
    raise InvalidLock("missing input " + node + "." + key)
  }
  if self.edges[node].get(key) is Some(target) {
    return target
  }
  if stack.length() >= 128 || stack.contains((node, key)) {
    raise InvalidLock("cyclic or too deep follows path at " + node + "." + key)
  }
  stack.push((node, key))
  let target = match value {
    String(id) => id
    Array(steps) => {
      let mut current = self.root
      for step in steps {
        guard step is String(name) else {
          raise InvalidLock("non-string follows component")
        }
        current = self.resolve(current, name, stack)
      }
      current
    }
    _ => raise InvalidLock("expected a node id or a follows path")
  }
  ignore(stack.pop())
  if !self.inputs.contains(target) {
    raise InvalidLock("unknown lock node " + target)
  }
  self.edges[node][key] = target
  target
}

///|
/// Check structure and references without fetching or realizing inputs.
pub fn parse(source : String) -> Graph raise LockError {
  let raw = @json.parse(source[:], preserve_number_repr=true) catch {
    _ => raise InvalidLock("invalid JSON in flake.lock")
  }
  guard raw
    is {
      "version": Number(7.0, ..),
      "root": String(root),
      "nodes": Object(nodes),
      ..
    } &&
    nodes.contains(root) else {
    raise InvalidLock("expected flake.lock version 7 with a valid root")
  }
  let r : Resolver = { root, inputs: Map([]), edges: Map([]), }
  for id, node in nodes {
    guard node is Object(props) else {
      raise InvalidLock("node " + id + " must be an object")
    }
    for field in ["original", "locked"] {
      if props.get(field) is Some(spec) && !(spec is Object(_)) {
        raise InvalidLock("invalid " + field + " on " + id)
      }
    }
    r.inputs[id] = match props.get("inputs") {
      Some(Object(values)) => values
      None => Map([])
      _ => raise InvalidLock("invalid inputs on " + id)
    }
    r.edges[id] = Map([])
  }
  for id, inputs in r.inputs {
    for key, _ in inputs {
      ignore(r.resolve(id, key, []))
    }
  }
  let queue = [root]
  let seen = Map([])
  while queue.pop() is Some(id) {
    if seen.contains(id) {
      continue
    }
    seen[id] = true
    for _, target in r.edges[id] {
      queue.push(target)
    }
  }
  let orphans = []
  for id, _ in nodes {
    if !seen.contains(id) {
      orphans.push(id)
    }
  }
  orphans.sort()
  { version: 7, root, nodes, edges: r.edges, orphans, }
}
