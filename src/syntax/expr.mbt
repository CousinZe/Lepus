///|
/// 表达式。对应 Java 版 `Expr`。
///
/// ```bnf
/// expr ::= fun | pi | ann
/// ```
#derive(@debug.Debug)
pub enum Expr {
  /// (expr, ann, colon) — `ann ::= arrow (":" expr)?`
  Ann(Expr, Expr, Token)
  /// `univ ::= "Type"`
  Univ(Token)
  /// (paramGroup, body, pi, comma) — `pi ::= "forall" param-group "," expr`
  Pi(ParamGroup, Expr, Token, Token)
  /// (from, to, arrow) — `arrow ::= term ("->" arrow)?`
  Arrow(Expr, Expr, Token)
  /// `var ::= identifier`
  Var(Token)
  /// `lit ::= nat | string`
  Lit(Token)
  /// (func, args, infix) — `app ::= atom arg*`
  App(Expr, Array[Argument], Bool)
  /// (func, args, at, lparen, rparen) — `partial-app ::= "@(" expression argument+ ")"`
  PartialApp(Expr, Array[Argument], Token, Token, Token)
  /// (paramGroups, body, fun, arrow) — `fun ::= "fun" param-group+ "=>" expr`
  Fun(Array[ParamGroup], Expr, Token, Token)
  /// `hole ::= "_"`
  Hole(Token)
  /// (expr, lParen, rParen) — `paren ::= "(" expr ")"`
  Paren(Expr, Token, Token)
}

///|
fn expr_loc(self : Expr) -> @source.SourceLoc {
  match self {
    Ann(expr, ann, _) => @source.span(expr.loc(), ann.loc())
    Univ(univ) => univ.loc()
    Pi(_, body, pi, _) => @source.span(pi.loc(), body.loc())
    Arrow(from, to, _) => @source.span(from.loc(), to.loc())
    Var(name) => name.loc()
    Lit(lit) => lit.loc()
    App(func, args, infix) => {
      if args.is_empty() {
        return func.loc()
      }
      let start = if infix { args[0].loc() } else { func.loc() }
      @source.span(start, args[args.length() - 1].loc())
    }
    PartialApp(_, _, at, _, rparen) => @source.span(at.loc(), rparen.loc())
    Fun(_, body, fun, _) => @source.span(fun.loc(), body.loc())
    Hole(hole) => hole.loc()
    Paren(_, lParen, rParen) => @source.span(lParen.loc(), rParen.loc())
  }
}

///|
pub impl @source.ILocated for Expr with fn loc(self) -> @source.SourceLoc {
  expr_loc(self)
}

///|
/// 左操作数按形态决定是否加括号。对应 Java 版 `Arrow.toString`。
fn parenthesize_arrow_from(from : Expr) -> String {
  match from {
    App(_, _, _)
    | Fun(_, _, _, _)
    | Pi(_, _, _, _)
    | Arrow(_, _, _)
    | Ann(_, _, _) => "(\{from})"
    _ => from.to_string()
  }
}

///|
/// 函数部按形态决定是否加括号。对应 Java 版 `App.toString` 的函数部。
fn parenthesize_app_func(func : Expr) -> String {
  match func {
    Fun(_, _, _, _) | Pi(_, _, _, _) | Arrow(_, _, _) | Ann(_, _, _) =>
      "(\{func})"
    _ => func.to_string()
  }
}

///|
/// 实参按形态决定是否加括号。对应 Java 版 `App.toString` 的实参部。
fn parenthesize_app_arg(arg : Argument) -> String {
  match arg {
    Explicit(expr) =>
      match expr {
        App(_, _, _)
        | Fun(_, _, _, _)
        | Pi(_, _, _, _)
        | Arrow(_, _, _)
        | Ann(_, _, _) => "(\{expr})"
        _ => expr.to_string()
      }
    _ => arg.to_string()
  }
}

///|
pub impl Show for Expr with fn to_string(self) -> String {
  match self {
    Ann(expr, ann, _) =>
      match expr {
        Var(_) | Univ(_) => "\{expr} : \{ann}"
        _ => "(\{expr}) : \{ann}"
      }
    Univ(_) => "Type"
    Pi(paramGroup, body, _, _) => "forall \{paramGroup}, \{body}"
    Arrow(from, to, _) => "\{parenthesize_arrow_from(from)} -> \{to}"
    Var(name) => name.lexeme()
    Lit(lit) => lit.lexeme()
    App(func, args, _) => {
      let buf = StringBuilder()
      buf.write_string(parenthesize_app_func(func))
      buf.write_string(" ")
      for i, arg in args {
        if i > 0 {
          buf.write_string(" ")
        }
        buf.write_string(parenthesize_app_arg(arg))
      }
      buf.to_string()
    }
    Fun(paramGroups, body, _, _) => {
      let buf = StringBuilder()
      buf.write_string("fun ")
      for i, group in paramGroups {
        if i > 0 {
          buf.write_string(" ")
        }
        buf.write_string(group.to_string())
      }
      buf.write_string(" => ")
      match body {
        Ann(_, _, _) | Pi(_, _, _, _) => buf.write_string("(\{body})")
        _ => buf.write_string(body.to_string())
      }
      buf.to_string()
    }
    Hole(_) => "_"
    Paren(expr, _, _) => "(\{expr})"
    // Java 版无 override，走 record 默认 `PartialApp[func=…, args=…, …]`
    PartialApp(func, args, at, lparen, rparen) =>
      "PartialApp[func=\{func}, args=\{args}, at=\{at}, lparen=\{lparen}, rparen=\{rparen}]"
  }
}

///|
pub extend Expr with Show::{to_string}

///|
pub extend Expr with @source.ILocated::{loc}
