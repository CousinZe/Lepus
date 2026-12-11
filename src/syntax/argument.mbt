///|
/// 实参。对应 Java 版 `Argument`：显式、隐式 `{e}`、具名隐式 `{x = e}`。
///
/// ```bnf
/// arg ::= atom
///       | "{" expr "}"
///       | "{" identifier "=" expr "}"
/// ```
#derive(@debug.Debug)
pub enum Argument {
  /// 显式实参
  Explicit(Expr)
  /// (expr, lbrace, rbrace)
  Implicit(Expr, Token, Token)
  /// (name, expr, lbrace, rbrace, eq)
  NamedImplicit(Token, Expr, Token, Token, Token)
}

///|
pub fn Argument::is_implicit(self : Argument) -> Bool {
  match self {
    Explicit(_) => false
    _ => true
  }
}

///|
pub fn Argument::expr(self : Argument) -> Expr {
  match self {
    Explicit(expr) => expr
    Implicit(expr, _, _) => expr
    NamedImplicit(_, expr, _, _, _) => expr
  }
}

///|
pub impl @source.ILocated for Argument with fn loc(self) -> @source.SourceLoc {
  match self {
    Explicit(expr) => expr.loc()
    Implicit(_, lbrace, rbrace) => @source.span(lbrace.loc(), rbrace.loc())
    NamedImplicit(_, _, lbrace, rbrace, _) =>
      @source.span(lbrace.loc(), rbrace.loc())
  }
}

///|
pub impl Show for Argument with fn to_string(self) -> String {
  match self {
    Explicit(expr) => expr.to_string()
    Implicit(expr, _, _) => "{\{expr}}"
    NamedImplicit(name, expr, _, _, _) => "{\{name.lexeme()} = \{expr}}"
  }
}

///|
pub extend Argument with Show::{to_string}

///|
pub extend Argument with @source.ILocated::{loc}
