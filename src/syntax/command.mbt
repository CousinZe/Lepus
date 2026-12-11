///|
/// 命令。对应 Java 版 `Command`。
///
/// ```bnf
/// command ::= axiom | check | definition | notation | macro
/// ```
#derive(@debug.Debug)
pub enum Command {
  /// (names, type, axiom, colon, dot) — `axiom ::= axiom-keyword identifier+ ":" expr "."`
  Axiom(Array[Token], Expr, Token, Token, Token)
  /// (expr, check, dot) — `check ::= "Check" expr "."`
  Check(Expr, Token, Token)
  /// (name, paramGroups, type, body, def, colon, assign, dot)
  ///| `definition ::= definition-keyword identifier param-group* ":" expr ":=" expr "."`
  Definition(Token, Array[ParamGroup], Expr, Expr, Token, Token, Token, Token)
  /// (name, assoc, prec, expr, notation, assocToken, lparen, rparen, assign, dot)
  ///| `notation ::= "Notation" assoc prec "(" identifier ")" ":=" expr "."`
  Notation(Token, Assoc, Int32, Expr, Token, Token, Token, Token, Token, Token)
  /// (name, params, body, macro, lparen, rparen, assign, dot)
  ///| `macro ::= "Macro" identifier ("(" identifier+ ")")? ":=" expr "."`
  Macro(Token, Array[Token], Expr, Token, Token?, Token?, Token, Token)
}

///|
pub impl @source.ILocated for Command with fn loc(self) -> @source.SourceLoc {
  match self {
    Axiom(_, _, axiom, _, dot) => @source.span(axiom.loc(), dot.loc())
    Check(_, check, dot) => @source.span(check.loc(), dot.loc())
    Definition(_, _, _, _, def, _, _, dot) => @source.span(def.loc(), dot.loc())
    Notation(_, _, _, _, notation, _, _, _, _, dot) =>
      @source.span(notation.loc(), dot.loc())
    Macro(_, _, _, macro, _, _, _, dot) => @source.span(macro.loc(), dot.loc())
  }
}

///|
pub impl Show for Command with fn to_string(self) -> String {
  match self {
    Axiom(names, type__, axiom, _, _) => {
      let buf = StringBuilder()
      buf.write_string(axiom.lexeme())
      buf.write_string(" ")
      for name in names {
        buf.write_string("\{name} ")
      }
      buf.write_string(": \{type__}.")
      buf.to_string()
    }
    Check(expr, _, _) => "Check \{expr}."
    Definition(name, paramGroups, type__, body, def, _, _, _) => {
      let buf = StringBuilder()
      buf.write_string(def.lexeme())
      buf.write_string(" ")
      buf.write_string(name.lexeme())
      for group in paramGroups {
        buf.write_string(" \{group}")
      }
      buf.write_string(" : \{type__} := \{body}.")
      buf.to_string()
    }
    Notation(name, _, prec, expr, _, assocToken, _, _, _, _) =>
      "Notation \{assocToken.lexeme()} \{prec} (\{name.lexeme()}) := \{expr}."
    Macro(name, params, body, _, _, _, _, _) => {
      let buf = StringBuilder()
      buf.write_string("Macro ")
      buf.write_string(name.lexeme())
      if !params.is_empty() {
        buf.write_string(" (")
        for i, param in params {
          if i > 0 {
            buf.write_string(" ")
          }
          buf.write_string("\{param}")
        }
        buf.write_string(")")
      }
      buf.write_string(" := \{body}.")
      buf.to_string()
    }
  }
}

///|
pub extend Command with Show::{to_string}

///|
pub extend Command with @source.ILocated::{loc}
