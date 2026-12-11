///|
/// 程序：命令序列。对应 Java 版 `Program`。
///
/// ```bnf
/// program ::= command*
/// ```
#derive(@debug.Debug)
pub struct Program {
  commands : Array[Command]
}

///|
pub fn Program::commands(self : Program) -> Array[Command] {
  self.commands
}

///|
pub fn program_of(commands : Array[Command]) -> Program {
  { commands, }
}

///|
pub impl @source.ILocated for Program with fn loc(self) -> @source.SourceLoc {
  if self.commands.is_empty() {
    return @source.nil(reason=Some("empty program"))
  }
  @source.span(
    self.commands[0].loc(),
    self.commands[self.commands.length() - 1].loc(),
  )
}

///|
pub extend Program with @source.ILocated::{loc}
