///|
fn map_list(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let transform = args[0]
  let items = expect_list(args[1].force(engine), at)
  List(
    items.map(item => {
      delay(item.at, runner => runner.call(transform.force(runner), item, at))
    }),
  )
}

///|
fn filter_list(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let predicate = args[0].force(engine)
  let result = []
  for item in expect_list(args[1].force(engine), at) {
    if expect_bool(engine.call(predicate, item, at), at) {
      result.push(item)
    }
  }
  List(result)
}

///|
fn fold_list(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let combine = args[0].force(engine)
  let mut accumulator = args[1]
  for item in expect_list(args[2].force(engine), at) {
    let with_accumulator = engine.call(combine, accumulator, at)
    accumulator = ready(at, engine.call(with_accumulator, item, at))
  }
  accumulator.force(engine)
}

///|
fn list_length(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  Integer(expect_list(args[0].force(engine), at).length().to_int64())
}

///|
fn list_head(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let items = expect_list(args[0].force(engine), at)
  guard items.get(0) is Some(item) else {
    raise @syntax.Evaluation(at, "head requires a non-empty list")
  }
  item.force(engine)
}

///|
fn list_tail(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let items = expect_list(args[0].force(engine), at)
  if items.is_empty() {
    raise @syntax.Evaluation(at, "tail requires a non-empty list")
  }
  List(items[1:].to_owned())
}

///|
fn list_at(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let items = expect_list(args[0].force(engine), at)
  let index = expect_integer(args[1].force(engine), at)
  if index < 0L || index >= items.length().to_int64() {
    raise @syntax.Evaluation(at, "list index \{index} is out of bounds")
  }
  items[index.to_int()].force(engine)
}

///|
fn list_contains(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let items = expect_list(args[1].force(engine), at)
  for item in items {
    if engine.thunks_equal(args[0], item, at) {
      return Boolean(true)
    }
  }
  Boolean(false)
}

///|
fn test_items(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
  stop_when : Bool,
) -> Value raise @syntax.Diagnostic {
  let predicate = args[0].force(engine)
  for item in expect_list(args[1].force(engine), at) {
    if expect_bool(engine.call(predicate, item, at), at) == stop_when {
      return Boolean(stop_when)
    }
  }
  Boolean(!stop_when)
}

///|
fn list_any(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  test_items(engine, args, at, true)
}

///|
fn list_all(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  test_items(engine, args, at, false)
}

///|
fn concat_lists(
  engine : Engine,
  args : Array[Thunk],
  at : @syntax.Position,
) -> Value raise @syntax.Diagnostic {
  let result = []
  for item in expect_list(args[0].force(engine), at) {
    for inner in expect_list(item.force(engine), item.at) {
      result.push(inner)
    }
  }
  List(result)
}
