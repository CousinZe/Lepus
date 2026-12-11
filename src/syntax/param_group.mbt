///|
/// 参数组。
///
/// ```bnf
/// param-group ::= "(" identifier+ type-ann? ")"
///               | "{" identifier+ type-ann? "}"
///
/// simple-param-group ::= identifier+ type-ann?
/// ```
///
/// 对应 Java 版 `ParamGroup`。
#derive(@debug.Debug)
pub struct ParamGroup {
  names : Array[Token]
  type_ann : Expr?
  colon : Token?
  delim : (Token, Token)?
}

///|
pub fn ParamGroup::names(self : ParamGroup) -> Array[Token] {
  self.names
}

///|
pub fn ParamGroup::type_ann(self : ParamGroup) -> Expr? {
  self.type_ann
}

///|
pub fn ParamGroup::is_implicit(self : ParamGroup) -> Bool {
  match self.delim {
    Some((l, _)) => l.kind() == Kind::LBrace
    None => false
  }
}

///|
pub impl @source.ILocated for ParamGroup with fn loc(self) -> @source.SourceLoc {
  match self.delim {
    Some((l, r)) => @source.span(l.loc(), r.loc())
    None => {
      let last = match self.type_ann {
        Some(t) => t.loc()
        None => self.names[self.names.length() - 1].loc()
      }
      @source.span(self.names[0].loc(), last)
    }
  }
}

///|
pub impl Show for ParamGroup with fn to_string(self) -> String {
  let buf = StringBuilder()
  match self.delim {
    Some((l, _)) => buf.write_string(l.lexeme())
    None => ()
  }
  for i, name in self.names {
    if i > 0 {
      buf.write_string(" ")
    }
    buf.write_string(name.lexeme())
  }
  match self.type_ann {
    Some(t) => buf.write_string(" : \{t}")
    None => ()
  }
  match self.delim {
    Some((_, r)) => buf.write_string(r.lexeme())
    None => ()
  }
  buf.to_string()
}

///|
pub extend ParamGroup with Show::{to_string}

///|
pub extend ParamGroup with @source.ILocated::{loc}
