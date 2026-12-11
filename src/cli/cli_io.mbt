///|
/// CLI 的输出与文件读取抽象。
///
/// 对应 Java 版 `CLIMain.run(args, in, out, err, ansiColor)` 的流参数：把输出与
/// 文件读取抽成 trait 后，整条驱动流程可以在内存中运行（测试与 Web Playground 复用）。
/// 标准输入的逐行读取由调用方驱动（`Repl` 是一步一行的状态机），
/// 进程入口因此可以异步读 stdin，而核心保持全同步、任意目标可编译。

///|
pub(open) trait CliIo {
  ///| 原样写入标准输出（不补换行），用于 REPL 提示符。
  fn write_out(Self, String) -> Unit

  ///| 写入标准输出并补一个换行。
  fn write_out_line(Self, String) -> Unit

  ///| 写入标准错误并补一个换行。
  fn write_err_line(Self, String) -> Unit

  ///| 读取整个源文件；失败时返回错误原因。
  fn read_file(Self, String) -> Result[String, String]
}

///|
/// 内存 IO：缓冲输出与虚拟文件系统。
pub struct ScriptIo {
  files : Map[String, String]
  out : StringBuilder
  err : StringBuilder
}

///|
/// 构造没有虚拟文件的内存 IO。
pub fn ScriptIo::new() -> ScriptIo {
  ScriptIo::with_files(Map::new())
}

///|
/// 以给定虚拟文件系统构造内存 IO。
pub fn ScriptIo::with_files(files : Map[String, String]) -> ScriptIo {
  { files, out: StringBuilder(), err: StringBuilder(), }
}

///|
/// 迄今写入标准输出的全部内容。
pub fn ScriptIo::out(self : ScriptIo) -> String {
  self.out.to_string()
}

///|
/// 迄今写入标准错误的全部内容。
pub fn ScriptIo::err(self : ScriptIo) -> String {
  self.err.to_string()
}

///|
pub impl CliIo for ScriptIo with fn write_out(self : ScriptIo, s : String) -> Unit {
  self.out.write_string(s)
}

///|
pub impl CliIo for ScriptIo with fn write_out_line(self : ScriptIo, s : String) -> Unit {
  self.out.write_string(s)
  self.out.write_char('\n')
}

///|
pub impl CliIo for ScriptIo with fn write_err_line(self : ScriptIo, s : String) -> Unit {
  self.err.write_string(s)
  self.err.write_char('\n')
}

///|
pub impl CliIo for ScriptIo with fn read_file(self : ScriptIo, path : String) -> Result[
  String,
  String,
] {
  match self.files.get(path) {
    Some(content) => Ok(content)
    None => Err("没有那个文件或目录")
  }
}
