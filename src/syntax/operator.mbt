///|
/// 结合性。对应 Java 版 `Operator.Assoc`。
#derive(Eq, @debug.Debug)
pub enum Assoc {
  Left
  Right
}

///|
/// 记号（Notation）定义的运算符：词素、优先级、结合性。
/// 对应 Java 版 `Operator`。
#derive(@debug.Debug)
pub struct Operator {
  lexeme : String
  prec : Int32
  assoc : Assoc
}

///|
pub fn Operator::lexeme(self : Operator) -> String {
  self.lexeme
}

///|
pub fn Operator::prec(self : Operator) -> Int32 {
  self.prec
}

///|
pub fn Operator::assoc(self : Operator) -> Assoc {
  self.assoc
}

///|
pub impl Show for Operator with fn to_string(self) -> String {
  self.lexeme
}

///|
pub impl Eq for Operator with fn equal(a : Operator, b : Operator) -> Bool {
  a.lexeme == b.lexeme && a.prec == b.prec && a.assoc == b.assoc
}

///|
pub extend Operator with Show::{to_string}
