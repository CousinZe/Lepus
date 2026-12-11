///|
/// 解析模式：`IDLE`（命令间）/ `BVR`（记号级语法）/ `WVR`（预留）。
/// 对应 Java 版 `ParseContext.Mode`。
#derive(Eq, @debug.Debug)
pub enum Mode {
  Idle
  Wvr
  Bvr
}

///|
/// 解析上下文：缓冲、游标、行列计数、当前模式与已登记的中缀运算符。
/// 对应 Java 版 `ParseContext`（记录语义，全部字段只读）。
#derive(@debug.Debug)
pub(all) struct ParseContext {
  buf : String
  pos : Int32
  file : String
  line : Int32
  col : Int32
  mode : Mode
  infix_ops : Map[String, Operator]
}

///|
pub fn ParseContext::pos(self : ParseContext) -> Int32 {
  self.pos
}

///|
pub fn ParseContext::file(self : ParseContext) -> String {
  self.file
}

///|
pub fn ParseContext::line(self : ParseContext) -> Int32 {
  self.line
}

///|
pub fn ParseContext::col(self : ParseContext) -> Int32 {
  self.col
}

///|
pub fn ParseContext::mode(self : ParseContext) -> Mode {
  self.mode
}

///|
pub fn ParseContext::infix_ops(self : ParseContext) -> Map[String, Operator] {
  self.infix_ops
}

///|
/// 构造初始上下文。对应 Java 版 `ParseContext.of`。中缀表按需共享传入。
pub fn parse_context(
  content : String,
  file : String,
  infix_ops : Map[String, Operator],
) -> ParseContext {
  { buf: content, pos: 0, file, line: 1, col: 1, mode: Idle, infix_ops, }
}

///|
/// 克隆并前进游标。对应 Java 版 `ParseContext.clone(pos, line, col)`。
fn clone_at(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> ParseContext {
  {
    buf: self.buf,
    pos,
    file: self.file,
    line,
    col,
    mode: self.mode,
    infix_ops: self.infix_ops,
  }
}

///|
/// 换模式。对应 Java 版 `ParseContext.setMode`。
pub fn set_mode(self : ParseContext, mode : Mode) -> ParseContext {
  {
    buf: self.buf,
    pos: self.pos,
    file: self.file,
    line: self.line,
    col: self.col,
    mode,
    infix_ops: self.infix_ops,
  }
}

///|
fn ParseContext::buf_char(self : ParseContext, i : Int32) -> Char {
  self.buf.unsafe_char_at(i)
}

///|
fn ParseContext::buf_length(self : ParseContext) -> Int32 {
  self.buf.length()
}

///|
/// 标识符字符谓词。对应 Java 版 `ParseContext.isIdentChar`。
/// 与 Java 全 Unicode 的 `Character.isLetterOrDigit` 不同，非 ASCII 一律视作标识符字符。
pub fn is_ident_char(c : Char) -> Bool {
  match c {
    '-'
    | '+'
    | '*'
    | '%'
    | '<'
    | '>'
    | '!'
    | '?'
    | '_'
    | '\''
    | '#'
    | '@'
    | '$'
    | ';'
    | '^'
    | '/'
    | '\\'
    | '|'
    | '~'
    | '=' => true
    _ => is_letter_or_digit(c)
  }
}

///|
/// 近似 Java 的 `Character.isWhitespace`。
fn is_java_whitespace(c : Char) -> Bool {
  match c {
    ' ' | '\t' | '\n' | '\f' | '\r' | '\u{000B}' => true
    _ => false
  }
}

///|
/// 近似 Java 的 `Character.isLetterOrDigit`：ASCII 字母数字，其余非 ASCII 视作字母。
fn is_letter_or_digit(c : Char) -> Bool {
  let n = c.to_int()
  if n >= '0'.to_int() && n <= '9'.to_int() {
    return true
  }
  if n >= 'A'.to_int() && n <= 'Z'.to_int() {
    return true
  }
  if n >= 'a'.to_int() && n <= 'z'.to_int() {
    return true
  }
  n >= 128
}

///|
/// 近似 Java 的 `Character.isDigit`：仅 ASCII 十进制数字。
fn is_digit(c : Char) -> Bool {
  let n = c.to_int()
  n >= '0'.to_int() && n <= '9'.to_int()
}

///|
/// 语境异常工厂：统一走 `@exc`。
fn lexical_error(
  loc : @source.SourceLoc,
  message : String,
) -> @exc.LexicalError {
  @exc.LexicalError(@exc.make_exc(loc, message))
}

///|
/// 跳过前导空白并取下一记号。对应 Java 版 `ParseContext.nextToken`。
///
/// 返回 `(token, 前进后的上下文)`；缓冲耗尽时返回 `<EOI>`。
pub fn next_token(
  self : ParseContext,
) -> (Token, ParseContext) raise @exc.LexicalError {
  if self.pos >= self.buf_length() {
    return (
      Token::eoi(@source.point(self.file, self.pos + 1, self.line, self.col)),
      self,
    )
  }
  next_token_impl(self, self.pos, self.line, self.col)
}

///|
/// 对应 Java 版 `nextTokenImpl`。
fn next_token_impl(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) raise @exc.LexicalError {
  let len = self.buf_length()
  let mut pos = pos
  let mut line = line
  let mut col = col
  // 略过前导空白，并维护行/列
  while pos < len && is_java_whitespace(self.buf_char(pos)) {
    if self.buf_char(pos) == '\n' {
      line = line + 1
      col = 1
    } else {
      col = col + 1
    }
    pos = pos + 1
  }

  if pos >= len {
    return (
      Token::eoi(@source.point(self.file, pos + 1, line, col)),
      clone_at(self, pos, line, col),
    )
  }

  match self.buf_char(pos) {
    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' =>
      next_nat(self, pos, line, col)
    '"' => next_string(self, pos, line, col)
    ')' | '[' | ']' | '{' | '}' | '.' | ',' =>
      next_single_char(self, pos, line, col)
    ':' =>
      if pos + 1 < len && self.buf_char(pos + 1) == '=' {
        (
          Token::sym(
            ColonEq,
            ":=",
            @source.range_loc(
              self.file,
              pos + 1,
              line,
              col,
              pos + 3,
              line,
              col + 2,
            ),
          ),
          clone_at(self, pos + 2, line, col + 2),
        )
      } else {
        (
          Token::sym(Colon, ":", @source.point(self.file, pos + 1, line, col)),
          clone_at(self, pos + 1, line, col + 1),
        )
      }
    '-' =>
      if pos + 1 < len && self.buf_char(pos + 1) == '>' {
        (
          Token::sym(
            Arrow,
            "->",
            @source.range_loc(
              self.file,
              pos + 1,
              line,
              col,
              pos + 3,
              line,
              col + 2,
            ),
          ),
          clone_at(self, pos + 2, line, col + 2),
        )
      } else {
        next_ident(self, pos, line, col)
      }
    '(' =>
      if pos + 1 < len && self.buf_char(pos + 1) == '*' {
        skip_comment(self, pos, line, col)
      } else {
        (
          Token::sym(LParen, "(", @source.point(self.file, pos + 1, line, col)),
          clone_at(self, pos + 1, line, col + 1),
        )
      }
    '=' =>
      if pos + 1 < len && self.buf_char(pos + 1) == '>' {
        (
          Token::sym(
            DArrow,
            "=>",
            @source.range_loc(
              self.file,
              pos + 1,
              line,
              col,
              pos + 3,
              line,
              col + 2,
            ),
          ),
          clone_at(self, pos + 2, line, col + 2),
        )
      } else {
        next_ident(self, pos, line, col)
      }
    '?' =>
      if pos + 1 < len && self.buf_char(pos + 1) == '?' {
        (
          Token::sym(
            DQues,
            "??",
            @source.range_loc(
              self.file,
              pos + 1,
              line,
              col,
              pos + 3,
              line,
              col + 2,
            ),
          ),
          clone_at(self, pos + 2, line, col + 2),
        )
      } else {
        raise lexical_error(
          @source.point(self.file, pos + 1, line, col),
          "变量名不能以问号 '?' 开头",
        )
      }
    _ => next_ident(self, pos, line, col)
  }
}

///|
/// 对应 Java 版 `nextIdent`。
fn next_ident(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) raise @exc.LexicalError {
  let len = self.buf_length()
  let startPos = pos
  let startCol = col
  let sb = StringBuilder()
  let mut pos = pos
  let mut col = col
  while pos < len && is_ident_char(self.buf_char(pos)) {
    sb.write_char(self.buf_char(pos))
    pos = pos + 1
    col = col + 1
  }

  let lexeme = sb.to_string()
  if lexeme.is_empty() {
    raise lexical_error(
      @source.point(self.file, startPos + 1, line, startCol),
      "无效的字符：'\{self.buf_char(startPos)}'",
    )
  }

  let loc = @source.range_loc(
    self.file,
    startPos + 1,
    line,
    startCol,
    pos + 1,
    line,
    col,
  )
  let ctx1 = clone_at(self, pos, line, col)

  if lexeme == "_" {
    return (Token::sym(Underscore, lexeme, loc), ctx1)
  }

  match idle_keyword(lexeme) {
    Some(kind) => return (Token::sym(kind, lexeme, loc), ctx1)
    None => ()
  }

  if self.mode == Bvr {
    match bvr_keyword(lexeme) {
      Some(kind) => return (Token::sym(kind, lexeme, loc), ctx1)
      None => ()
    }
  }

  match self.infix_ops.get(lexeme) {
    Some(op) => return (Token::infix_token(op, loc), ctx1)
    None => ()
  }

  (Token::ident(lexeme, loc), ctx1)
}

///|
/// 对应 Java 版 `nextNat`。
fn next_nat(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) {
  let len = self.buf_length()
  let startPos = pos
  let startCol = col
  let sb = StringBuilder()
  let mut pos = pos
  let mut col = col
  while pos < len && is_digit(self.buf_char(pos)) {
    sb.write_char(self.buf_char(pos))
    pos = pos + 1
    col = col + 1
  }

  let lexeme = sb.to_string()
  let loc = @source.range_loc(
    self.file,
    startPos + 1,
    line,
    startCol,
    pos + 1,
    line,
    col,
  )
  // 全部由 ASCII 数字组成，按理不会失败
  let value = @string.parse_bigint(lexeme) catch {
    _ => abort("next_nat: 解析自然数字面量失败")
  }
  (Token::nat(value, lexeme, loc), clone_at(self, pos, line, col))
}

///|
/// 对应 Java 版 `nextString`。
fn next_string(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) raise @exc.LexicalError {
  let len = self.buf_length()
  let startPos = pos
  let startCol = col
  // 消费开头引号
  let mut pos = pos + 1
  let mut col = col + 1

  let sb = StringBuilder()
  while pos < len && self.buf_char(pos) != '"' && self.buf_char(pos) != '\n' {
    if self.buf_char(pos) == '\\' {
      pos = pos + 1
      col = col + 1
      if pos >= len {
        raise lexical_error(
          @source.point(self.file, startPos + 1, line, startCol),
          "未终止的字符串字面量",
        )
      }
      match self.buf_char(pos) {
        'n' => sb.write_char('\n')
        't' => sb.write_char('\t')
        '"' => sb.write_char('"')
        '\\' => sb.write_char('\\')
        other =>
          raise lexical_error(
            @source.point(self.file, pos + 1, line, col),
            "无效的转义序列：'\\\{other}'",
          )
      }
    } else {
      sb.write_char(self.buf_char(pos))
    }
    pos = pos + 1
    col = col + 1
  }

  if pos >= len || self.buf_char(pos) != '"' {
    raise lexical_error(
      @source.point(self.file, startPos + 1, line, startCol),
      "未终止的字符串字面量",
    )
  }

  let str = sb.to_string()
  pos = pos + 1
  col = col + 1
  let lexeme = self.buf.unsafe_substring(start=startPos, end=pos)
  let loc = @source.range_loc(
    self.file,
    startPos + 1,
    line,
    startCol,
    pos + 1,
    line,
    col,
  )
  (Token::string_token(str, lexeme, loc), clone_at(self, pos, line, col))
}

///|
/// 对应 Java 版 `nextSingleChar`。
fn next_single_char(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) {
  let c = self.buf_char(pos)
  let kind = match c {
    ')' => RParen
    '(' => LParen
    '[' => LBracket
    ']' => RBracket
    '{' => LBrace
    '}' => RBrace
    '.' => Dot
    ',' => Comma
    _ => abort("next_single_char: 意外的字符 \{c}")
  }
  (
    Token::sym(
      kind,
      c.to_string(),
      @source.point(self.file, pos + 1, line, col),
    ),
    clone_at(self, pos + 1, line, col + 1),
  )
}

///|
/// 对应 Java 版 `skipComment`：略过 `(* … *)` 后回到主取号流程。
fn skip_comment(
  self : ParseContext,
  pos : Int32,
  line : Int32,
  col : Int32,
) -> (Token, ParseContext) raise @exc.LexicalError {
  let len = self.buf_length()
  let startPos = pos
  let startLine = line
  let startCol = col
  let mut pos = pos + 2
  let mut line = line
  let mut col = col + 2
  while pos + 1 < len {
    if self.buf_char(pos) == '*' && self.buf_char(pos + 1) == ')' {
      return next_token_impl(self, pos + 2, line, col + 2)
    }
    if self.buf_char(pos) == '\n' {
      line = line + 1
      col = 1
    } else {
      col = col + 1
    }
    pos = pos + 1
  }

  raise lexical_error(
    @source.point(self.file, startPos + 1, startLine, startCol),
    "未终止的注释",
  )
}
