///|
struct Builtin {
  arity : Int32
  invoke : (Engine, Array[Thunk], @syntax.Position) -> Value raise @syntax.Diagnostic
}

///|
fn builtin(
  arity : Int32,
  invoke : (Engine, Array[Thunk], @syntax.Position) -> Value raise @syntax.Diagnostic,
) -> Builtin {
  { arity, invoke, }
}

///|
fn type_predicate(expected : String) -> Builtin {
  builtin(1, (engine, args, _) => {
    Boolean(args[0].force(engine).type_name() == expected)
  })
}

///|
fn primitives(
  at : @syntax.Position,
  filename~ : String = "<expression>",
  session~ : Session = new_session(@vfs.memory(Map([])), fn(_) { () }),
  trace~ : (String) -> Unit = fn(_) { () },
) -> Map[String, Thunk] {
  let definitions = [
    ("getContext", context_op("getContext")),
    ("hasContext", context_op("hasContext")),
    ("appendContext", context_op("appendContext")),
    ("unsafeDiscardStringContext", context_op("unsafeDiscardStringContext")),
    (
      "unsafeDiscardOutputDependency",
      context_op("unsafeDiscardOutputDependency"),
    ),
    ("groupBy", collection("groupBy", 2)),
    ("partition", collection("partition", 2)),
    ("concatMap", collection("concatMap", 2)),
    ("sort", collection("sort", 2)),
    ("mapAttrs", collection("mapAttrs", 2)),
    ("zipAttrsWith", collection("zipAttrsWith", 2)),
    ("catAttrs", collection("catAttrs", 2)),
    ("genList", collection("genList", 2)),
    ("functionArgs", collection("functionArgs", 1)),
    ("genericClosure", collection("genericClosure", 1)),
    ("lessThan", collection("lessThan", 2)),
    ("add", collection("add", 2)),
    ("sub", collection("sub", 2)),
    ("mul", collection("mul", 2)),
    ("div", collection("div", 2)),
    ("bitAnd", collection("bitAnd", 2)),
    ("bitOr", collection("bitOr", 2)),
    ("bitXor", collection("bitXor", 2)),
    ("floor", collection("floor", 1)),
    ("ceil", collection("ceil", 1)),
    ("isNull", collection("isNull", 1)),
    ("isBool", collection("isBool", 1)),
    ("isFloat", collection("isFloat", 1)),
    ("isPath", collection("isPath", 1)),
    ("isFunction", collection("isFunction", 1)),
    ("match", text_op("match", 2)),
    ("split", text_op("split", 2)),
    ("splitVersion", text_op("splitVersion", 1)),
    ("parseDrvName", text_op("parseDrvName", 1)),
    ("compareVersions", text_op("compareVersions", 2)),
    ("replaceStrings", text_op("replaceStrings", 3)),
    ("fromTOML", text_op("fromTOML", 1)),
    ("toXML", text_op("toXML", 1)),
    ("seq", control("seq", 2, trace, filename)),
    ("deepSeq", control("deepSeq", 2, trace, filename)),
    ("tryEval", control("tryEval", 1, trace, filename)),
    ("abort", control("abort", 1, trace, filename)),
    ("trace", control("trace", 2, trace, filename)),
    ("traceVerbose", control("traceVerbose", 2, trace, filename)),
    ("addErrorContext", control("addErrorContext", 2, trace, filename)),
    ("unsafeGetAttrPos", control("unsafeGetAttrPos", 2, trace, filename)),
    ("hashString", control("hashString", 2, trace, filename)),
    ("derivation", builtin(1, derivation_attrs)),
    ("break", builtin(1, (e, args, _) => args[0].force(e))),
    (
      "placeholder",
      builtin(1, (e, args, pos) => {
        output_placeholder(expect_string(args[0].force(e), pos))
      }),
    ),
    ("map", builtin(2, map_list)),
    ("filter", builtin(2, filter_list)),
    ("foldl'", builtin(3, fold_list)),
    ("length", builtin(1, list_length)),
    ("head", builtin(1, list_head)),
    ("tail", builtin(1, list_tail)),
    ("elemAt", builtin(2, list_at)),
    ("elem", builtin(2, list_contains)),
    ("any", builtin(2, list_any)),
    ("all", builtin(2, list_all)),
    ("concatLists", builtin(1, concat_lists)),
    ("attrNames", builtin(1, names)),
    ("attrValues", builtin(1, values)),
    ("getAttr", builtin(2, get_attr)),
    ("hasAttr", builtin(2, has_attr)),
    ("listToAttrs", builtin(1, list_to_attrs)),
    ("intersectAttrs", builtin(2, intersect_attrs)),
    ("removeAttrs", builtin(2, remove_attrs)),
    ("concatStringsSep", builtin(2, concat_strings)),
    ("stringLength", builtin(1, string_length)),
    ("substring", builtin(3, substring)),
    ("toString", builtin(1, to_string_value)),
    ("toJSON", builtin(1, to_json_string)),
    ("fromJSON", builtin(1, from_json_string)),
    (
      "typeOf",
      builtin(1, (engine, args, _) => Str(args[0].force(engine).type_name())),
    ),
    ("isAttrs", type_predicate("set")),
    ("isList", type_predicate("list")),
    ("isString", type_predicate("string")),
    ("isInt", type_predicate("int")),
    (
      "throw",
      builtin(1, (engine, args, at) => {
        raise @syntax.Catchable(at, expect_string(args[0].force(engine), at))
      }),
    ),
  ]
  let fields : Map[String, Thunk] = Map([])
  for (name, definition) in definitions {
    fields[name] = ready(at, Primitive(definition, []))
  }
  install_files(fields, session, at)
  fields["nixVersion"] = ready(at, Str("2.18.1"))
  fields["langVersion"] = ready(at, Integer(6L))
  fields["builtins"] = ready(at, Set(fields))
  let globals = Map([("builtins", ready(at, Set(fields)))])
  for key, value in fields {
    globals["__" + key] = value
  }
  for name in ["map", "removeAttrs", "throw", "toString", "isNull", "abort"] {
    globals[name] = fields[name]
  }
  for
    key in [
      "import", "scopedImport", "baseNameOf", "dirOf", "derivation", "placeholder",
    ] {
    globals[key] = fields[key]
  }
  globals
}

///|
fn expect_integer(
  value : Value,
  at : @syntax.Position,
) -> Int64 raise @syntax.Diagnostic {
  guard value is Integer(result) else {
    raise @syntax.Evaluation(at, "expected an int, found \{value.type_name()}")
  }
  result
}

///|
/// Names available to a closed expression without a with-scope.
pub fn global_names() -> Array[String] {
  module_names(primitives(start_position()))
}

///|
// __curPos is a source position supplied by the evaluator, not a thunk.
fn module_names(names : Map[String, Thunk]) -> Array[String] {
  names.keys().collect() + ["__curPos"]
}
