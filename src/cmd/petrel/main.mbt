///|
/// lepus 命令行入口：把进程 IO 接到 `src/cli` 的驱动逻辑上。
///
/// `src/cli` 的核心是同步的（REPL 一步一行），这里异步读取 stdin，
/// 并在每次读入前把缓冲的输出刷出去，因此交互式提示符能即时显示。

///|
/// 缓冲输出的进程 IO：写操作同步地追加到缓冲，由 `flush` 异步刷出。
struct StdioIo {
  out : StringBuilder
  err : StringBuilder
}

///|
fn StdioIo::new() -> StdioIo {
  { out: StringBuilder(), err: StringBuilder(), }
}

///|
/// 把缓冲的标准输出与标准错误刷到进程（先标准输出，后标准错误）。
async fn StdioIo::flush(self : StdioIo) -> Unit {
  let out = self.out.to_string()
  if !out.is_empty() {
    self.out.reset()
    @stdio.stdout.text.write_string(out) catch {
      _ => ()
    }
  }
  let err = self.err.to_string()
  if !err.is_empty() {
    self.err.reset()
    @stdio.stderr.text.write_string(err) catch {
      _ => ()
    }
  }
}

///|
impl @cli.CliIo for StdioIo with fn write_out(self : StdioIo, s : String) -> Unit {
  self.out.write_string(s)
}

///|
impl @cli.CliIo for StdioIo with fn write_out_line(self : StdioIo, s : String) -> Unit {
  self.out.write_string(s)
  self.out.write_char('\n')
}

///|
impl @cli.CliIo for StdioIo with fn write_err_line(self : StdioIo, s : String) -> Unit {
  self.err.write_string(s)
  self.err.write_char('\n')
}

///|
impl @cli.CliIo for StdioIo with fn read_file(_self : StdioIo, path : String) -> Result[
  String,
  String,
] {
  Ok(@fs.read_file_to_string(path)) catch {
    @fs.IOError(msg) => Err(msg)
  }
}

///|
/// 是否启用 ANSI 着色：`NO_COLOR` 未设置且 `TERM` 不是 `dumb`。
fn ansi_enabled() -> Bool {
  let no_color = @env.get_env_var("NO_COLOR")
  let term = @env.get_env_var("TERM")
  no_color is None && !(term is Some("dumb"))
}

///|
/// 读入一行标准输入；EOF 或读取失败时返回 `None`。
async fn read_stdin_line() -> String? {
  @stdio.stdin.text.read_line() catch {
    _ => None
  }
}

///|
async fn main {
  let argv = @env.args()
  let args : Array[String] = []
  for i in 1..<argv.length() {
    args.push(argv[i])
  }
  let io = StdioIo::new()
  let prepared = @cli.prepare(args, io, ansi_enabled())
  if prepared.exit_code() != 0 {
    io.flush()
    @env.exit(prepared.exit_code())
  }
  if prepared.enter_repl() {
    let repl = prepared.repl()
    repl.banner(io)
    while true {
      repl.prompt(io)
      io.flush()
      match read_stdin_line() {
        None => {
          repl.finish(io)
          break
        }
        Some(line) => if !repl.feed(line, io) { break }
      }
    }
  }
  io.flush()
}
