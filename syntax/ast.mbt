///|
#derive(Debug, ToJson)
pub(all) struct Expr {
  at : Position
  kind : ExprKind
}

///|
#derive(Debug, ToJson)
pub(all) enum ExprKind {
  Variable(String)
  Number(String)
  Bool(Bool)
  Null
  Text(Array[Fragment])
  FilePath(Array[Fragment])
  List(Array[Expr])
  AttrSet(Bool, Array[Binding])
  Let(Array[Binding], Expr)
  With(Expr, Expr)
  Lambda(Parameter, Expr)
  Apply(Expr, Expr)
  Select(Expr, Array[Expr], Expr?)
  HasAttr(Expr, Array[Expr])
  If(Expr, Expr, Expr)
  Assert(Expr, Expr)
  Unary(String, Expr)
  Binary(String, Expr, Expr)
}

///|
#derive(Debug, ToJson)
pub(all) enum Fragment {
  Literal(String)
  Interpolation(Expr)
}

///|
#derive(Debug, ToJson)
pub(all) enum Binding {
  Assign(Position, Array[Expr], Expr)
  Inherit(Position, Expr?, Array[String])
}

///|
#derive(Debug, ToJson)
pub(all) enum Parameter {
  Identifier(String)
  Pattern(Array[Formal], Bool, String?)
}

///|
#derive(Debug, ToJson)
pub(all) struct Formal {
  at : Position
  name : String
  default_value : Expr?
}

///|
fn literal_name(at : Position, name : String) -> Expr {
  { at, kind: Text([Literal(name)]), }
}
