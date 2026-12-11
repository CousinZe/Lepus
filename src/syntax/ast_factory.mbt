///|
/// AST 手工构造工厂。
///
/// `Expr` / `Command` / `ParamGroup` 等的构造器与字段对包外只读，
/// 而繁饰器（`elab` 包）与其测试偶尔需要手工拼装 AST（例如构造解析器会
/// 拒绝的重复参数名），故此处提供与 Java 版 `@TestOnly` 构造器对应的工厂。

///|
/// 构造参数组。对应 Java 版 `ParamGroup` 的规范构造器。
pub fn make_param_group(
  names : Array[Token],
  type_ann : Expr?,
  colon : Token?,
  delim : (Token, Token)?,
) -> ParamGroup {
  { names, type_ann, colon, delim, }
}

///|
/// 构造变量表达式。对应 Java 版 `Expr.Var`。
pub fn make_expr_var(name : Token) -> Expr {
  Var(name)
}

///|
/// 构造 Hole 表达式。对应 Java 版 `Expr.Hole`。
pub fn make_expr_hole(hole : Token) -> Expr {
  Hole(hole)
}

///|
/// 构造匿名函数（省略 `fun`/`=>` 记号，对应 Java 版 `@TestOnly` 构造器）。
pub fn make_expr_fun(param_groups : Array[ParamGroup], body : Expr) -> Expr {
  let fun_tok = Token::sym(Kind::KWFun, "fun", @source.nil_sentinel())
  let arrow_tok = Token::sym(Kind::DArrow, "=>", @source.nil_sentinel())
  Fun(param_groups, body, fun_tok, arrow_tok)
}

///|
/// 构造应用表达式（显式实参）。
pub fn make_expr_app(func : Expr, args : Array[Argument]) -> Expr {
  App(func, args, false)
}

///|
/// 构造显式实参。
pub fn make_arg_explicit(expr : Expr) -> Argument {
  Explicit(expr)
}

///|
/// 无实义位置处的下划线记号（对应 Java 版 `Token.sym(Token.Kind.UNDERSCORE)`）。
pub fn underscore_token() -> Token {
  Token::sym(Kind::Underscore, "_", @source.nil_sentinel())
}

///|
/// 记号是否为匿名占位 `_`。
/// `Kind` 的构造器对包外只读，故跨包调用方经此谓词判别。
pub fn is_underscore(tok : Token) -> Bool {
  tok.kind() == Kind::Underscore
}
