///|
/// 命令行入口与交互式最小繁饰器 REPL 的驱动逻辑。对应 Java 版 `CLIMain`。
///
/// 核心全同步：输出与文件读取走 `CliIo`，标准输入由调用方逐行喂入 `Repl`，
/// 因此同一套逻辑既能被内存 IO 驱动（测试、Playground），也能被进程入口异步驱动。

///|
/// 顶层提示符。
const PROMPT : String = "petrel> "

///|
/// 多行续写提示符。
const CONT_PROMPT : String = "......> "

///|
/// 结果与报错的前缀缩进。
const INDENT : String = "  "

///|
/// 报错用的 ANSI 红色。
const ANSI_RED : String = "\u{1B}[31m"

///|
/// 结果用的 ANSI 绿色。
const ANSI_GREEN : String = "\u{1B}[32m"

///|
/// ANSI 复位。
const ANSI_RESET : String = "\u{1B}[0m"

///|
/// REPL 输入缓冲的完备性判定结果。对应 Java 版 `CLIMain.BufferState`。
enum BufferState {
  Empty
  Incomplete
  Ready
}

///|
/// 输出通道：结果（缩进，可绿）、REPL 报错（缩进，可红，仍写标准输出）、
/// 批处理报错（裸行，写标准错误）。
enum Sink {
  Result
  ReplErr
  BatchErr
}

///|
/// 一次 CLI 运行期间的全局语境与繁饰器。对应 Java 版 `CLIMain.Session`。
pub struct Session {
  mut ctx : @core.Context
  mut elaborator : @elab.MCElaborator
}

///|
/// 以空的全局语境与默认繁饰器（朴素内核）构造会话。
pub fn Session::new() -> Session {
  {
    ctx: @core.make_context_default(),
    elaborator: @elab.make_mc_elaborator_default(),
  }
}

///|
/// 清空全局语境与繁饰器状态。对应 Java 版 `Session.reset()`。
pub fn Session::reset(self : Session) -> Unit {
  self.ctx = @core.make_context_default()
  self.elaborator = @elab.make_mc_elaborator_default()
}

///|
/// 命令行参数解析结果。
pub enum CliArgs {
  /// `-h` / `--help`
  Help
  /// `--gui`（lepus 不支持）
  Gui
  /// 未知选项
  BadOption(String)
  /// 待执行的文件与是否进入 REPL
  Run(Array[String], Bool)
}

///|
/// 解析命令行参数。对应 Java 版 `run` 的参数循环。
pub fn parse_args(args : Array[String]) -> CliArgs {
  let mut interactive = false
  let files : Array[String] = []
  for arg in args {
    if arg == "-h" || arg == "--help" {
      return CliArgs::Help
    } else if arg == "--gui" {
      return CliArgs::Gui
    } else if arg == "-i" || arg == "--interactive" {
      interactive = true
    } else if arg.has_prefix("-") {
      return CliArgs::BadOption(arg)
    } else {
      files.push(arg)
    }
  }
  CliArgs::Run(files, interactive)
}

///|
/// 交互式 REPL 的状态机：会话 + 多行输入缓冲 + 是否着色。
pub struct Repl {
  session : Session
  mut buffer : String
  ansi : Bool
}

///|
/// 以空会话构造 REPL。
pub fn Repl::new(ansi : Bool) -> Repl {
  { session: Session::new(), buffer: "", ansi, }
}

///|
/// REPL 的会话。
pub fn Repl::session(self : Repl) -> Session {
  self.session
}

///|
/// 打印欢迎横幅。对应 Java 版 `runRepl` 的首行输出。
pub fn[I : CliIo] Repl::banner(self : Repl, io : I) -> Unit {
  ignore(self)
  io.write_out_line(
    "Petrel 最小繁饰器 REPL (输入 :help 查看帮助，:quit 退出)",
  )
}

///|
/// 打印当前提示符（缓冲为空用顶层提示符，否则用续写提示符）。
pub fn[I : CliIo] Repl::prompt(self : Repl, io : I) -> Unit {
  io.write_out(if self.buffer.is_empty() { PROMPT } else { CONT_PROMPT })
}

///|
/// 喂入一行输入；返回 `false` 表示请求退出 REPL。
pub fn[I : CliIo] Repl::feed(self : Repl, line : String, io : I) -> Bool {
  let stripped = strip(line)
  if !self.buffer.is_empty() && (stripped == ":cancel" || stripped == ":c") {
    self.buffer = ""
    emit(io, Sink::Result, self.ansi, "(已取消当前输入)")
    return true
  }
  if self.buffer.is_empty() && stripped.has_prefix(":") {
    return handle_meta_command(self.session, stripped, io, self.ansi)
  }
  self.buffer = if self.buffer.is_empty() {
    line
  } else {
    self.buffer + "\n" + line
  }
  match check_buffer_state(self.buffer) {
    BufferState::Empty => self.buffer = ""
    BufferState::Incomplete => ()
    BufferState::Ready => {
      let source = self.buffer
      self.buffer = ""
      ignore(
        execute_buffer(
          self.session,
          source,
          "<repl>",
          io,
          self.ansi,
          Sink::ReplErr,
        ),
      )
    }
  }
  true
}

///|
/// 标准输入结束时收尾：补一个空行，并执行缓冲中残留的命令。
pub fn[I : CliIo] Repl::finish(self : Repl, io : I) -> Unit {
  io.write_out_line("")
  if !self.buffer.is_empty() {
    let source = self.buffer
    self.buffer = ""
    ignore(
      execute_buffer(
        self.session,
        source,
        "<repl>",
        io,
        self.ansi,
        Sink::ReplErr,
      ),
    )
  }
}

///|
/// 批处理阶段的结果：会话、是否需要进入 REPL，以及需要直接返回的退出码。
pub struct Prepared {
  repl : Repl
  enter_repl : Bool
  exit_code : Int32
}

///|
pub fn Prepared::repl(self : Prepared) -> Repl {
  self.repl
}

///|
pub fn Prepared::enter_repl(self : Prepared) -> Bool {
  self.enter_repl
}

///|
pub fn Prepared::exit_code(self : Prepared) -> Int32 {
  self.exit_code
}

///|
/// 解析参数并执行给定文件；`exit_code` 非 0 时调用方应直接以它退出。
/// REPL 的逐行驱动留给调用方（同步版见 `run`，流式版见 `src/cmd/petrel`）。
pub fn[I : CliIo] prepare(
  args : Array[String],
  io : I,
  ansi : Bool,
) -> Prepared {
  match parse_args(args) {
    CliArgs::Help => {
      print_cli_usage(io, false)
      { repl: Repl::new(ansi), enter_repl: false, exit_code: 0, }
    }
    CliArgs::Gui => {
      io.write_err_line("图形界面 (--gui) 在 lepus 中不受支持")
      { repl: Repl::new(ansi), enter_repl: false, exit_code: 0, }
    }
    CliArgs::BadOption(arg) => {
      io.write_err_line("未知命令行选项: " + arg)
      print_cli_usage(io, true)
      { repl: Repl::new(ansi), enter_repl: false, exit_code: 2, }
    }
    CliArgs::Run(files, interactive) => {
      let repl = Repl::new(ansi)
      let mut code = 0
      for file in files {
        let ok = execute_file(repl.session, file, io, ansi, Sink::BatchErr)
        if !ok && !interactive {
          code = 1
          break
        }
      }
      {
        repl,
        enter_repl: code == 0 && (files.is_empty() || interactive),
        exit_code: code,
      }
    }
  }
}

///|
/// CLI 主流程（同步版）：解析参数、批处理文件、按需进入 REPL，返回进程退出码。
/// `lines` 为预先读入的标准输入行；进程入口的流式版本见 `src/cmd/petrel`。
/// 对应 Java 版 `CLIMain.run(args, in, out, err, ansiColor)`。
pub fn[I : CliIo] run(
  args : Array[String],
  io : I,
  ansi_color : Bool,
  lines : Array[String],
) -> Int32 {
  let prepared = prepare(args, io, ansi_color)
  if prepared.exit_code != 0 {
    return prepared.exit_code
  }
  if prepared.enter_repl {
    let repl = prepared.repl
    repl.banner(io)
    let mut quit = false
    for line in lines {
      repl.prompt(io)
      if !repl.feed(line, io) {
        quit = true
        break
      }
    }
    if !quit {
      repl.prompt(io)
      repl.finish(io)
    }
  }
  prepared.exit_code
}

///|
/// 按通道输出一条消息。
fn[I : CliIo] emit(io : I, sink : Sink, ansi : Bool, msg : String) -> Unit {
  match sink {
    Sink::Result =>
      print_indented(io, msg, if ansi { Some(ANSI_GREEN) } else { None })
    Sink::ReplErr =>
      print_indented(io, msg, if ansi { Some(ANSI_RED) } else { None })
    Sink::BatchErr => io.write_err_line(msg)
  }
}

///|
/// 缩进输出：每行前置 `INDENT`，可选整体着色。对应 Java 版 `printIndented`。
fn[I : CliIo] print_indented(io : I, text : String, color : String?) -> Unit {
  let indented = INDENT + text.replace_all(old="\n", new="\n" + INDENT)
  match color {
    Some(c) => io.write_out_line(c + indented + ANSI_RESET)
    None => io.write_out_line(indented)
  }
}

///|
/// 处理以 `:` 开头的 REPL 元指令；返回 `false` 表示请求退出 REPL。
/// 对应 Java 版 `handleMetaCommand`。
fn[I : CliIo] handle_meta_command(
  session : Session,
  raw : String,
  io : I,
  ansi : Bool,
) -> Bool {
  let chars = raw.to_array()
  let idx = find_first_whitespace(raw)
  let cmd = if idx < 0 { raw } else { join_chars(chars, 0, idx) }
  let rest = if idx < 0 {
    ""
  } else {
    strip(join_chars(chars, idx, chars.length()))
  }
  if cmd == ":quit" || cmd == ":exit" || cmd == ":q" {
    return false
  } else if cmd == ":help" || cmd == ":h" || cmd == ":?" {
    print_repl_help(io)
  } else if cmd == ":cancel" || cmd == ":c" {
    emit(io, Sink::Result, ansi, "(当前无待取消的多行输入)")
  } else if cmd == ":reset" {
    session.reset()
    emit(io, Sink::Result, ansi, "(已重置全局语境)")
  } else if cmd == ":env" || cmd == ":ctx" {
    print_environment(session, io, ansi)
  } else if cmd == ":type" || cmd == ":t" {
    if rest.is_empty() {
      emit(io, Sink::ReplErr, ansi, "用法: :type <expr>")
    } else {
      evaluate_expr_command(session, rest, false, io, ansi, Sink::ReplErr)
    }
  } else if cmd == ":whnf" || cmd == ":eval" {
    if rest.is_empty() {
      emit(io, Sink::ReplErr, ansi, "用法: :whnf <expr>")
    } else {
      evaluate_expr_command(session, rest, true, io, ansi, Sink::ReplErr)
    }
  } else if cmd == ":load" || cmd == ":l" {
    if rest.is_empty() {
      emit(io, Sink::ReplErr, ansi, "用法: :load <file>")
    } else {
      ignore(execute_file(session, rest, io, ansi, Sink::ReplErr))
    }
  } else {
    emit(
      io,
      Sink::ReplErr,
      ansi,
      "未知 REPL 指令: " + cmd + " (输入 :help 查看帮助)",
    )
  }
  true
}

///|
/// 推断（必要时归约到弱首范式）一条顶层表达式并打印 `项 : 类型`。
/// 对应 Java 版 `evaluateExprCommand`。
fn[I : CliIo] evaluate_expr_command(
  session : Session,
  expr_src : String,
  reduce_whnf : Bool,
  io : I,
  ansi : Bool,
  err_sink : Sink,
) -> Unit {
  try {
    let pctx = @syntax.parse_context(expr_src, "<repl>", Map::new())
    let (expr, ctx1) = @syntax.parse_expr(pctx)
    let (tok1, ctx2) = @syntax.next_token(ctx1)
    let (tok, _) = if is_dot(tok1) {
      @syntax.next_token(ctx2)
    } else {
      (tok1, ctx2)
    }
    if !is_eoi(tok) {
      raise @exc.parse_error(
        tok,
        "表达式结束后存在多余记号: " + tok.to_string(),
      )
    }
    let inferred = session.elaborator.elaborate_expr(session.ctx, expr)
    let shown = if reduce_whnf {
      session.elaborator
      .checker()
      .whnf(
        session.ctx.enter("whnf"),
        @elab.make_meta_context(),
        inferred.term(),
      )
    } else {
      inferred.term()
    }
    emit(
      io,
      Sink::Result,
      ansi,
      @core.to_string(shown) + " : " + @core.to_string(inferred.ty()),
    )
  } catch {
    e => emit(io, err_sink, ansi, "错误: " + format_error(e))
  }
}

///|
/// 打印全局语境中的所有声明。对应 Java 版 `printEnvironment`。
fn[I : CliIo] print_environment(session : Session, io : I, ansi : Bool) -> Unit {
  let entries = session.elaborator.global_scope().entries()
  if entries.is_empty() {
    emit(io, Sink::Result, ansi, "(全局语境为空)")
    return
  }
  for kv in entries.iter() {
    let (_, scope_entry) = kv
    let free = scope_entry.free()
    match session.ctx.lookup(free) {
      Some(entry) =>
        match entry.value() {
          None =>
            emit(
              io,
              Sink::Result,
              ansi,
              "Axiom " + free.name() + " : " + @core.to_string(entry.ty()) + ".",
            )
          Some(value) =>
            emit(
              io,
              Sink::Result,
              ansi,
              format_definition(free.name(), entry.ty(), value),
            )
        }
      None => ()
    }
  }
}

///|
/// 读取并执行一个源文件。对应 Java 版 `executeFile`。
fn[I : CliIo] execute_file(
  session : Session,
  file : String,
  io : I,
  ansi : Bool,
  err_sink : Sink,
) -> Bool {
  match io.read_file(file) {
    Ok(content) => execute_buffer(session, content, file, io, ansi, err_sink)
    Err(reason) => {
      emit(io, err_sink, ansi, "无法读取文件 " + file + ": " + reason)
      false
    }
  }
}

///|
/// 逐条解析并繁饰缓冲中的命令；遇到错误则打印并返回 `false`。
/// 对应 Java 版 `executeBuffer`。
fn[I : CliIo] execute_buffer(
  session : Session,
  source : String,
  file_label : String,
  io : I,
  ansi : Bool,
  err_sink : Sink,
) -> Bool {
  let mut pctx = @syntax.parse_context(source, file_label, Map::new())
  while true {
    try {
      let (command, next) = @syntax.parse_command(pctx)
      pctx = next
      match command {
        None => return true
        Some(cmd) => {
          let result = @elab.elaborate_command(
            session.elaborator,
            session.ctx,
            cmd,
          )
          print_command_result(result, io, ansi)
        }
      }
    } catch {
      e => {
        emit(io, err_sink, ansi, "错误: " + format_error(e))
        return false
      }
    }
  }
  abort("unreachable")
}

///|
/// 打印一条命令的繁饰结果。对应 Java 版 `printCommandResult`。
fn[I : CliIo] print_command_result(
  result : @elab.ElabResult,
  io : I,
  ansi : Bool,
) -> Unit {
  match result {
    @elab.ElabResult::Axiom(r) => {
      let vars = StringBuilder()
      for v in r.vars() {
        if !vars.is_empty() {
          vars.write_char(' ')
        }
        vars.write_string(@core.to_string(v))
      }
      emit(
        io,
        Sink::Result,
        ansi,
        "Axiom " + vars.to_string() + " : " + @core.to_string(r.ty()) + ".",
      )
    }
    @elab.ElabResult::Definition(r) =>
      emit(
        io,
        Sink::Result,
        ansi,
        format_definition(@core.to_string(r.var_term()), r.ty(), r.value()),
      )
    @elab.ElabResult::Check(r) =>
      emit(
        io,
        Sink::Result,
        ansi,
        @core.to_string(r.term()) + " : " + @core.to_string(r.ty()),
      )
  }
}

///|
/// 定义的打印格式：`Definition 名 : 类型` 换行后 `  := 值.`。
/// 对应 Java 版 `formatDefinition`。
fn format_definition(
  name : String,
  ty : @core.CoreTerm,
  value : @core.CoreTerm,
) -> String {
  "Definition " +
  name +
  " : " +
  @core.to_string(ty) +
  "\n  := " +
  @core.to_string(value) +
  "."
}

///|
/// 判定 REPL 缓冲是否已构成一条完整输入。对应 Java 版 `checkBufferState`。
fn check_buffer_state(buffer : String) -> BufferState {
  let mut pctx = @syntax.parse_context(buffer, "<repl>", Map::new())
  let mut first : @syntax.Token? = None
  let mut last : @syntax.Token? = None
  while true {
    let step = Some(@syntax.next_token(pctx)) catch {
      @exc.LexicalError(_) => None
    }
    match step {
      None =>
        return if has_unclosed_comment(buffer) {
          BufferState::Incomplete
        } else {
          BufferState::Ready
        }
      Some((tok, next)) => {
        pctx = next
        if is_eoi(tok) {
          break
        }
        if first is None {
          first = Some(tok)
        }
        last = Some(tok)
      }
    }
  }
  match first {
    None => BufferState::Empty
    Some(tok) =>
      if !is_command_start(tok) {
        BufferState::Ready
      } else {
        match last {
          Some(last_tok) =>
            if is_dot(last_tok) {
              BufferState::Ready
            } else {
              BufferState::Incomplete
            }
          None => BufferState::Incomplete
        }
      }
  }
}

///|
/// 源文本中是否存在未闭合的块注释。对应 Java 版 `hasUnclosedComment`。
fn has_unclosed_comment(s : String) -> Bool {
  let chars = s.to_array()
  let n = chars.length()
  let mut in_string = false
  let mut in_comment = false
  let mut i = 0
  while i < n {
    let c = chars[i]
    if in_comment {
      if c == '*' && i + 1 < n && chars[i + 1] == ')' {
        in_comment = false
        i = i + 2
        continue
      }
      i = i + 1
    } else if in_string {
      if c == '\\' && i + 1 < n {
        i = i + 2
        continue
      }
      if c == '"' || c == '\n' {
        in_string = false
      }
      i = i + 1
    } else if c == '"' {
      in_string = true
      i = i + 1
    } else if c == '(' && i + 1 < n && chars[i + 1] == '*' {
      in_comment = true
      i = i + 2
    } else {
      i = i + 1
    }
  }
  in_comment
}

///|
/// 记号是否可能开启一条顶层命令。对应 Java 版 `isCommandStart`。
fn is_command_start(tok : @syntax.Token) -> Bool {
  match tok.kind() {
    @syntax.Kind::KWAxiom
    | @syntax.Kind::KWPostulate
    | @syntax.Kind::KWAssumption
    | @syntax.Kind::KWCheck
    | @syntax.Kind::KWDefinition
    | @syntax.Kind::KWTheorem
    | @syntax.Kind::KWLemma
    | @syntax.Kind::KWConjecture
    | @syntax.Kind::KWCorollary
    | @syntax.Kind::KWHypothesis
    | @syntax.Kind::KWProposition
    | @syntax.Kind::KWNotation
    | @syntax.Kind::KWMacro => true
    _ => false
  }
}

///|
/// 记号是否为句点。
fn is_dot(tok : @syntax.Token) -> Bool {
  match tok.kind() {
    @syntax.Kind::Dot => true
    _ => false
  }
}

///|
/// 记号是否为输入结束。
fn is_eoi(tok : @syntax.Token) -> Bool {
  match tok.kind() {
    @syntax.Kind::EOI => true
    _ => false
  }
}

///|
/// 首个空白字符的下标；没有则返回 `-1`。对应 Java 版 `findFirstWhitespace`。
fn find_first_whitespace(s : String) -> Int32 {
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if is_whitespace(chars[i]) {
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// 空白字符谓词（与 Java `Character.isWhitespace` 的 ASCII 部分一致）。
fn is_whitespace(c : Char) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == '\u{0B}' ||
  c == '\u{0C}'
}

///|
/// 把字符数组的 `[start, end)` 区间拼成字符串。
fn join_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  let mut i = start
  while i < end {
    buf.write_char(chars[i])
    i = i + 1
  }
  buf.to_string()
}

///|
/// 剥去首尾空白。对应 Java 版 `String.strip()`。
fn strip(s : String) -> String {
  s.trim_space().to_owned()
}

///|
/// 把三类 Petrel 错误格式化成 `PetrelException.format()` 的文本。
fn format_error(e : Error) -> String {
  match e {
    @exc.LexicalError(exc) => exc.format()
    @exc.ParseError(exc) => exc.format()
    @exc.TypeError(exc) => exc.format()
    _ => @debug.to_string(e)
  }
}

///|
/// 逐行写出文本。
fn print_lines(write_line : (String) -> Unit, lines : Array[String]) -> Unit {
  for line in lines {
    write_line(line)
  }
}

///|
/// 命令行用法。对应 Java 版 `printCliUsage`。
fn[I : CliIo] print_cli_usage(io : I, to_err : Bool) -> Unit {
  let sink = fn(line : String) -> Unit {
    if to_err {
      io.write_err_line(line)
    } else {
      io.write_out_line(line)
    }
  }
  print_lines(sink, [
    "用法: petrel [选项] [文件...]", "选项:", "  -i, --interactive  加载给定文件后继续进入交互式 REPL",
    "      --gui          启动图形界面展示窗口（lepus 暂不支持）",
    "  -h, --help         显示此帮助信息", "未指定文件时默认进入交互式 REPL。",
  ])
}

///|
/// REPL 帮助。对应 Java 版 `printReplHelp`。
fn[I : CliIo] print_repl_help(io : I) -> Unit {
  let sink = fn(line : String) -> Unit { io.write_out_line(line) }
  print_lines(sink, [
    "Petrel 语言命令 (以 '.' 结束，支持跨行输入与 (* ... *) 注释):",
    "  Axiom <id>+ : <type>.                  声明公理 (亦可用 Postulate / Assumption)",
    "  Definition <id> <params> : <T> := <e>. 定义常量或定理 (亦可用 Theorem / Lemma 等)",
    "  Check <expr>.                          繁饰并推断表达式的类型",
    "REPL 指令:", "  :type <expr>   (:t)     直接推断表达式的类型", "  :whnf <expr>   (:eval)  将表达式归约至弱首范式并显示类型",
    "  :env           (:ctx)   查看当前全局语境中的所有声明", "  :load <file>   (:l)     加载并执行指定源文件",
    "  :reset                  清空当前全局语境", "  :cancel        (:c)     放弃当前正在输入的多行命令",
    "  :help          (:h)     显示此帮助信息", "  :quit          (:q)     退出 REPL",
  ])
}
