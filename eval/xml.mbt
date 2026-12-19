///|
fn escape_xml(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
}

///|
fn Engine::xml(
  self : Engine,
  v : Value,
  p : String,
  at : @syntax.Position,
) -> String raise @syntax.Diagnostic {
  self.enter(at)
  defer self.leave()
  let q = p + "  "
  let b = StringBuilder()
  match v {
    List(xs) => {
      b.write_string(p + "<list>\n")
      for item in xs {
        b.write_string(self.xml(item.force(self), q, item.at))
      }
      b.write_string(p + "</list>\n")
    }
    Set(attrs) => {
      b.write_string(p + "<attrs>\n")
      for k in sorted_keys(attrs) {
        let item = attrs[k]
        b.write_string(q + "<attr name=\"" + escape_xml(k) + "\">\n")
        b.write_string(self.xml(item.force(self), q + "  ", item.at))
        b.write_string(q + "</attr>\n")
      }
      b.write_string(p + "</attrs>\n")
    }
    Closure(param, _, _) => {
      b.write_string(p + "<function>\n")
      match param {
        Identifier(name) =>
          b.write_string(q + "<varpat name=\"" + escape_xml(name) + "\" />\n")
        Pattern(fs, rest, whole) => {
          b.write_string(q + "<attrspat")
          if rest {
            b.write_string(" ellipsis=\"1\"")
          }
          if whole is Some(name) {
            b.write_string(" name=\"" + escape_xml(name) + "\"")
          }
          b.write_string(">\n")
          let fields = fs.map(f => f.name)
          fields.sort_by(compare_text)
          for name in fields {
            b.write_string(q + "  <attr name=\"" + escape_xml(name) + "\" />\n")
          }
          b.write_string(q + "</attrspat>\n")
        }
      }
      b.write_string(p + "</function>\n")
    }
    Primitive(_, _) => b.write_string(p + "<unevaluated />\n")
    Nil => b.write_string(p + "<null />\n")
    _ => {
      let text = match v {
        Boolean(flag) => flag.to_string()
        _ => self.coerce_string(v, at, true)
      }
      b.write_string(
        p + "<" + v.type_name() + " value=\"" + escape_xml(text) + "\" />\n",
      )
    }
  }
  b.to_string()
}
