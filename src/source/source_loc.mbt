///|
/// 位置证据的来源类别。对应 Java 版 `SourceLoc.IsnadKind`。
#derive(@debug.Debug)
pub enum IsnadKind {
  NotationExpansion
  MacroExpansion
  CoreReduction
}

///|
/// 位置证据：表面项/核心项经由记号、宏展开或核心规约而来时，指回原始位置。
#derive(@debug.Debug)
pub struct Isnad {
  kind : IsnadKind
  loc : SourceLoc
}

///|
pub fn Isnad::kind(self : Isnad) -> IsnadKind {
  self.kind
}

///|
pub fn Isnad::loc(self : Isnad) -> SourceLoc {
  self.loc
}

///|
pub impl Show for Isnad with fn to_string(self) -> String {
  let kindText = match self.kind {
    NotationExpansion => "NOTATION_EXPANSION"
    MacroExpansion => "MACRO_EXPANSION"
    CoreReduction => "CORE_REDUCTION"
  }
  kindText + "@" + self.loc.to_string()
}

///|
/// 源码位置。对应 Java 版 `SourceLoc`：`Point` 单点、`Range` 跨度、`Nil` 无实义。
#derive(@debug.Debug)
pub enum SourceLoc {
  /// (file, pos, line, column, isnad?)
  Point(String, Int32, Int32, Int32, Isnad?)
  /// (file, pos, line, column, endPos, endLine, endColumn, isnad?)
  Range(String, Int32, Int32, Int32, Int32, Int32, Int32, Isnad?)
  /// (reason?, isnad?)
  Nil(String?, Isnad?)
}

///|
pub fn SourceLoc::valid(self : SourceLoc) -> Bool {
  match self {
    Nil(_, _) => false
    _ => true
  }
}

///|
pub fn SourceLoc::file(self : SourceLoc) -> String {
  match self {
    Point(file, _, _, _, _) => file
    Range(file, _, _, _, _, _, _, _) => file
    Nil(reason, _) =>
      match reason {
        Some(r) => "<gen:" + r + ">"
        None => "<nil>"
      }
  }
}

///|
pub fn SourceLoc::pos(self : SourceLoc) -> Int32 {
  match self {
    Point(_, pos, _, _, _) => pos
    Range(_, pos, _, _, _, _, _, _) => pos
    Nil(_, _) => 0
  }
}

///|
pub fn SourceLoc::line(self : SourceLoc) -> Int32 {
  match self {
    Point(_, _, line, _, _) => line
    Range(_, _, line, _, _, _, _, _) => line
    Nil(_, _) => 0
  }
}

///|
pub fn SourceLoc::column(self : SourceLoc) -> Int32 {
  match self {
    Point(_, _, _, column, _) => column
    Range(_, _, _, column, _, _, _, _) => column
    Nil(_, _) => 0
  }
}

///|
pub fn SourceLoc::isnad(self : SourceLoc) -> Isnad? {
  match self {
    Point(_, _, _, _, isnad) => isnad
    Range(_, _, _, _, _, _, _, isnad) => isnad
    Nil(_, isnad) => isnad
  }
}

///|
pub impl ILocated for SourceLoc with fn loc(self) -> SourceLoc {
  self
}

///|
pub impl Show for SourceLoc with fn to_string(self) -> String {
  match self {
    Point(file, _, line, column, _) =>
      file + ":" + line.to_string() + ":" + column.to_string()
    Range(file, _, line, column, _, endLine, endColumn, _) =>
      file +
      ":" +
      line.to_string() +
      ":" +
      column.to_string() +
      "-" +
      endLine.to_string() +
      ":" +
      endColumn.to_string()
    Nil(reason, _) =>
      match reason {
        Some(r) => "<gen:" + r + ">"
        None => "<nil>"
      }
  }
}

///|
/// 与 Java 版一致的怪癖：任何两个 `SourceLoc` 皆相等。
pub impl Eq for SourceLoc with fn equal(_, _) -> Bool {
  true
}

///|
pub extend SourceLoc with Show::{to_string}

///|
/// 单点位置。对应 `SourceLoc.of`。
pub fn point(
  file : String,
  pos : Int32,
  line : Int32,
  column : Int32,
  isnad~ : Isnad? = None,
) -> SourceLoc {
  Point(file, pos, line, column, isnad)
}

///|
/// 跨度位置。对应 `SourceLoc.range`。
pub fn range_loc(
  file : String,
  pos : Int32,
  line : Int32,
  column : Int32,
  endPos : Int32,
  endLine : Int32,
  endColumn : Int32,
) -> SourceLoc {
  Range(file, pos, line, column, endPos, endLine, endColumn, None)
}

///|
/// 合并两个位置为跨度。对应 `SourceLoc.span`。
pub fn span(start : SourceLoc, end : SourceLoc) -> SourceLoc {
  if !start.valid() {
    return end
  }
  if !end.valid() || start.file() != end.file() {
    return start
  }
  let (endPos, endLine, endColumn) = match end {
    Range(_, _, _, _, p, l, c, _) => (p, l, c)
    other => (other.pos(), other.line(), other.column())
  }
  Range(
    start.file(),
    start.pos(),
    start.line(),
    start.column(),
    endPos,
    endLine,
    endColumn,
    start.isnad(),
  )
}

///|
pub fn[A : ILocated, B : ILocated] span_located(
  start : A,
  end : B,
) -> SourceLoc {
  span(start.loc(), end.loc())
}

///|
/// 无实义位置。对应 `SourceLoc.nil(reason)`。
pub fn nil(reason~ : String? = None, isnad~ : Isnad? = None) -> SourceLoc {
  Nil(reason, isnad)
}

///|
/// 全局哨兵：对应 Java 版 `SourceLoc.NIL`（MoonBit 非原始类型不能为常量，故为工厂）。
pub fn nil_sentinel() -> SourceLoc {
  Nil(Some("<nil>"), None)
}
