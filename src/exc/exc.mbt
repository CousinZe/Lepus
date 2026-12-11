///|
/// 错误载荷：消息（若位置有效则已前缀位置）、位置与事后追加的踪迹。
/// 对应 Java 版 `PetrelException` 的实例部分。
#derive(@debug.Debug)
pub(all) struct PetrelExc {
  message : String
  loc : @source.SourceLoc
  mut traces : Array[(@source.SourceLoc, String)]
}

///|
pub fn PetrelExc::message(self : PetrelExc) -> String {
  self.message
}

///|
pub fn PetrelExc::loc(self : PetrelExc) -> @source.SourceLoc {
  self.loc
}

///|
/// 与 Java 版 `format` 一致：主标题后每条踪迹两空格缩进，位置有效时作前缀。
pub fn PetrelExc::format(self : PetrelExc) -> String {
  let buf = StringBuilder()
  buf.write_string(self.message)
  for entry in self.traces {
    let (loc, message) = entry
    buf.write_string("\n  ")
    if loc.valid() {
      buf.write_string("\{loc}: ")
    }
    buf.write_string(message)
  }
  buf.to_string()
}

///|
/// 词法分析错误。对应 Java 版 `LexicalError`。
pub(all) suberror LexicalError {
  LexicalError(PetrelExc)
}

///|
/// 语法分析错误。对应 Java 版 `ParseError`。
pub(all) suberror ParseError {
  ParseError(PetrelExc)
}

///|
/// 类型检查/繁饰错误。对应 Java 版 `TypeError`。
pub(all) suberror TypeError {
  TypeError(PetrelExc)
}

///|
/// 构造载荷：位置有效时消息前缀 `loc: `，与 Java 版 `SyntaxError`/`TypeError` 一致。
pub fn make_exc(loc : @source.SourceLoc, message : String) -> PetrelExc {
  let headline = if loc.valid() { "\{loc}: \{message}" } else { message }
  { message: headline, loc, traces: [], }
}

///|
/// 追加踪迹并原样返回 parse 错误（对应 Java 版 `ParseError.addTrace`）。
pub fn add_trace(
  self : ParseError,
  loc : @source.SourceLoc,
  message : String,
) -> ParseError {
  let ParseError(exc) = self
  exc.traces.push((loc, message))
  self
}

///|
/// 在无有效位置处追加踪迹（对应 Java 版 `PetrelException.addTrace(String)`）。
pub fn add_trace_nil(self : ParseError, message : String) -> ParseError {
  add_trace(self, @source.nil_sentinel(), message)
}

///|
/// 追加踪迹并原样返回类型错误（对应 Java 版 `TypeError.addTrace`）。
pub fn add_trace_ty(
  self : TypeError,
  loc : @source.SourceLoc,
  message : String,
) -> TypeError {
  let TypeError(exc) = self
  exc.traces.push((loc, message))
  self
}

///|
/// 在无有效位置处追加踪迹（对应 Java 版 `TypeError.addTrace(String)`）。
pub fn add_trace_nil_ty(self : TypeError, message : String) -> TypeError {
  add_trace_ty(self, @source.nil_sentinel(), message)
}

///|
/// 追加踪迹并原样返回词法错误。
pub fn add_trace_lex(
  self : LexicalError,
  loc : @source.SourceLoc,
  message : String,
) -> LexicalError {
  let LexicalError(exc) = self
  exc.traces.push((loc, message))
  self
}

///|
/// 以任意 Located 的位置构造 ParseError。
pub fn[A : @source.ILocated] parse_error(
  located : A,
  message : String,
) -> ParseError {
  ParseError(make_exc(located.loc(), message))
}

///|
/// 以任意 Located 的位置构造 TypeError。
pub fn[A : @source.ILocated] type_error(
  located : A,
  message : String,
) -> TypeError {
  TypeError(make_exc(located.loc(), message))
}

///|
/// 以任意 Located 的位置构造 LexicalError。
pub fn[A : @source.ILocated] lexical_error(
  located : A,
  message : String,
) -> LexicalError {
  LexicalError(make_exc(located.loc(), message))
}

///|
/// 以哨兵位置构造 ParseError（对应 `ParseError.make(SourceLoc.NIL, …)` 一类入口）。
pub fn parse_error_at_nil(message : String) -> ParseError {
  ParseError(make_exc(@source.nil_sentinel(), message))
}

///|
/// 提取格式化消息，供 `ParseError` 与 `LexicalError` 之外的统一分支使用。
pub fn format_parse(self : ParseError) -> String {
  let ParseError(exc) = self
  exc.format()
}

///|
pub fn format_lexical(self : LexicalError) -> String {
  let LexicalError(exc) = self
  exc.format()
}

///|
pub fn format_type(self : TypeError) -> String {
  let TypeError(exc) = self
  exc.format()
}
