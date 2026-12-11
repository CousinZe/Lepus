///|
/// 记号类别。对应 Java 版 `Token.Kind`。
#derive(Eq, @debug.Debug)
pub enum Kind {
  /// 标识符
  Ident
  /// 前缀运算符
  Prefix
  /// 中缀运算符
  Infix
  /// 字符串
  LitString
  /// 自然数
  LitNat
  /// 左括号
  LParen
  /// 右括号
  RParen
  /// 左中括号
  LBracket
  /// 右中括号
  RBracket
  /// 左大括号
  LBrace
  /// 右大括号
  RBrace
  /// `->`
  Arrow
  /// `=>`
  DArrow
  /// `.`
  Dot
  /// `,`
  Comma
  /// `Type`
  Univ
  /// `forall`
  Forall
  /// `:`
  Colon
  /// `:=`
  ColonEq
  /// `??`
  DQues
  /// `_`
  Underscore
  /// End Of Input
  EOI
  // IDLE 状态的关键字
  KWAxiom
  KWPostulate
  KWAssumption
  KWDefinition
  KWTheorem
  KWLemma
  KWConjecture
  KWCorollary
  KWHypothesis
  KWProposition
  KWCheck
  KWNotation
  KWMacro
  // BVR 状态的关键字
  KWFun
  KWLet
  KWIn
  KWIf
  KWThen
  KWElse
  KWCase
  KWOf
  KWLoop
  KWBreak
  KWContinue
  KWReturn
  KWEnd
}

///|
/// 记号。对应 Java 版 `Token`：`Simple` / `LitString` / `LitNat` / `Infix`。
#derive(@debug.Debug)
pub enum Token {
  Simple(Kind, String, @source.SourceLoc)
  LitString(String, String, @source.SourceLoc)
  LitNat(@bigint.BigInt, String, @source.SourceLoc)
  Infix(Operator, @source.SourceLoc)
}

///|
pub fn Token::kind(self : Token) -> Kind {
  match self {
    Simple(kind, _, _) => kind
    LitString(_, _, _) => Kind::LitString
    LitNat(_, _, _) => Kind::LitNat
    Infix(_, _) => Kind::Infix
  }
}

///|
pub fn Token::lexeme(self : Token) -> String {
  match self {
    Simple(_, lexeme, _) => lexeme
    LitString(_, lexeme, _) => lexeme
    LitNat(_, lexeme, _) => lexeme
    Infix(op, _) => op.lexeme
  }
}

///|
pub fn Token::loc(self : Token) -> @source.SourceLoc {
  match self {
    Simple(_, _, loc) => loc
    LitString(_, _, loc) => loc
    LitNat(_, _, loc) => loc
    Infix(_, loc) => loc
  }
}

///|
/// `LitNat` 的数值。
pub fn Token::nat_value(self : Token) -> @bigint.BigInt {
  match self {
    LitNat(value, _, _) => value
    _ => abort("Token::nat_value: 不是自然数字面量")
  }
}

///|
/// `LitString` 的字符串值。
pub fn Token::string_value(self : Token) -> String {
  match self {
    LitString(value, _, _) => value
    _ => abort("Token::string_value: 不是字符串字面量")
  }
}

///|
/// `Infix` 的运算符。
pub fn Token::infix_op(self : Token) -> Operator {
  match self {
    Infix(op, _) => op
    _ => abort("Token::infix_op: 不是中缀运算符")
  }
}

///|
/// 与 Java 版一致的相等语义：`IDENT` 比较词素，其余按类别。
pub impl Eq for Token with fn equal(a : Token, b : Token) -> Bool {
  match (a, b) {
    (Simple(k1, l1, _), Simple(k2, l2, _)) =>
      if k1 == Kind::Ident {
        k1 == k2 && l1 == l2
      } else {
        k1 == k2
      }
    (LitString(_, s1, _), LitString(_, s2, _)) => s1 == s2
    (LitNat(v1, _, _), LitNat(v2, _, _)) => v1 == v2
    (Infix(o1, _), Infix(o2, _)) => o1 == o2
    _ => false
  }
}

///|
pub impl Show for Token with fn to_string(self) -> String {
  self.lexeme()
}

///|
pub impl @source.ILocated for Token with fn loc(self) -> @source.SourceLoc {
  Token::loc(self)
}

///|
pub extend Token with Show::{to_string}

///|
pub fn Token::ident(lexeme : String, loc : @source.SourceLoc) -> Token {
  Simple(Kind::Ident, lexeme, loc)
}

///|
pub fn Token::string_token(
  string : String,
  lexeme : String,
  loc : @source.SourceLoc,
) -> Token {
  LitString(string, lexeme, loc)
}

///|
pub fn Token::nat(
  value : @bigint.BigInt,
  lexeme : String,
  loc : @source.SourceLoc,
) -> Token {
  LitNat(value, lexeme, loc)
}

///|
pub fn Token::sym(
  kind : Kind,
  lexeme : String,
  loc : @source.SourceLoc,
) -> Token {
  Simple(kind, lexeme, loc)
}

///|
pub fn Token::infix_token(op : Operator, loc : @source.SourceLoc) -> Token {
  Infix(op, loc)
}

///|
pub fn Token::eoi(loc : @source.SourceLoc) -> Token {
  Simple(Kind::EOI, "<EOI>", loc)
}

///|
/// IDLE 状态关键字表。对应 Java 版 `Kind.KEYWORDS_MAP`。
pub fn idle_keyword(lexeme : String) -> Kind? {
  match lexeme {
    "forall" => Some(Kind::Forall)
    "Type" => Some(Kind::Univ)
    "Axiom" => Some(Kind::KWAxiom)
    "Postulate" => Some(Kind::KWPostulate)
    "Assumption" => Some(Kind::KWAssumption)
    "Definition" => Some(Kind::KWDefinition)
    "Theorem" => Some(Kind::KWTheorem)
    "Lemma" => Some(Kind::KWLemma)
    "Conjecture" => Some(Kind::KWConjecture)
    "Corollary" => Some(Kind::KWCorollary)
    "Hypothesis" => Some(Kind::KWHypothesis)
    "Proposition" => Some(Kind::KWProposition)
    "Check" => Some(Kind::KWCheck)
    "Notation" => Some(Kind::KWNotation)
    "Macro" => Some(Kind::KWMacro)
    _ => None
  }
}

///|
/// BVR 状态关键字表。对应 Java 版 `Kind.BVR_KEYWORDS_MAP`。
pub fn bvr_keyword(lexeme : String) -> Kind? {
  match lexeme {
    "fun" => Some(Kind::KWFun)
    "let" => Some(Kind::KWLet)
    "in" => Some(Kind::KWIn)
    "if" => Some(Kind::KWIf)
    "then" => Some(Kind::KWThen)
    "else" => Some(Kind::KWElse)
    "case" => Some(Kind::KWCase)
    "of" => Some(Kind::KWOf)
    "loop" => Some(Kind::KWLoop)
    "break" => Some(Kind::KWBreak)
    "continue" => Some(Kind::KWContinue)
    "return" => Some(Kind::KWReturn)
    "end" => Some(Kind::KWEnd)
    _ => None
  }
}

///|
/// Java 版枚举名，用于错误消息文本的逐字对齐。对应 Java 版枚举常量名。
pub fn kind_name(k : Kind) -> String {
  match k {
    Ident => "IDENT"
    Prefix => "PREFIX"
    Infix => "INFIX"
    LitString => "LIT_STRING"
    LitNat => "LIT_NAT"
    LParen => "L_PAREN"
    RParen => "R_PAREN"
    LBracket => "L_BRACKET"
    RBracket => "R_BRACKET"
    LBrace => "L_BRACE"
    RBrace => "R_BRACE"
    Arrow => "ARROW"
    DArrow => "D_ARROW"
    Dot => "DOT"
    Comma => "COMMA"
    Univ => "UNIV"
    Forall => "FORALL"
    Colon => "COLON"
    ColonEq => "COLON_EQ"
    DQues => "D_QUES"
    Underscore => "UNDERSCORE"
    EOI => "EOI"
    KWAxiom => "KW_AXIOM"
    KWPostulate => "KW_POSTULATE"
    KWAssumption => "KW_ASSUMPTION"
    KWDefinition => "KW_DEFINITION"
    KWTheorem => "KW_THEOREM"
    KWLemma => "KW_LEMMA"
    KWConjecture => "KW_CONJECTURE"
    KWCorollary => "KW_COROLLARY"
    KWHypothesis => "KW_HYPOTHESIS"
    KWProposition => "KW_PROPOSITION"
    KWCheck => "KW_CHECK"
    KWNotation => "KW_NOTATION"
    KWMacro => "KW_MACRO"
    KWFun => "KW_BVR_FUN"
    KWLet => "KW_BVR_LET"
    KWIn => "KW_BVR_IN"
    KWIf => "KW_BVR_IF"
    KWThen => "KW_BVR_THEN"
    KWElse => "KW_BVR_ELSE"
    KWCase => "KW_BVR_CASE"
    KWOf => "KW_BVR_OF"
    KWLoop => "KW_BVR_LOOP"
    KWBreak => "KW_BVR_BREAK"
    KWContinue => "KW_BVR_CONTINUE"
    KWReturn => "KW_BVR_RETURN"
    KWEnd => "KW_BVR_END"
  }
}
