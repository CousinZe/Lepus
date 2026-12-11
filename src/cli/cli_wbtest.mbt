///|
/// 移植 Java 版 `CLIMainTest`：交互式 REPL 的多行输入、求值、错误恢复、重置与
/// ANSI 着色，以及批处理文件、`-i` 与失败退出码。

///|
struct RunOutput {
  code : Int32
  out : String
  err : String
}

///|
/// 按行切分脚本（与 Java `BufferedReader.readLine` 一致：`\n`、`\r`、`\r\n` 都是行尾）。
fn split_lines(s : String) -> Array[String] {
  let chars = s.to_array()
  let lines : Array[String] = []
  let buf = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '\n' {
      lines.push(buf.to_string())
      buf.reset()
      i = i + 1
    } else if c == '\r' {
      lines.push(buf.to_string())
      buf.reset()
      i = if i + 1 < chars.length() && chars[i + 1] == '\n' {
        i + 2
      } else {
        i + 1
      }
    } else {
      buf.write_char(c)
      i = i + 1
    }
  }
  if !buf.is_empty() {
    lines.push(buf.to_string())
  }
  lines
}

///|
/// 用 `\n` 连接各行。
fn join_lines(lines : Array[String]) -> String {
  let buf = StringBuilder()
  for line in lines {
    buf.write_string(line)
    buf.write_char('\n')
  }
  buf.to_string()
}

///|
fn run_cli(
  args : Array[String],
  stdin : String,
  ansi_color : Bool,
  files : Map[String, String],
) -> RunOutput {
  let io = ScriptIo::with_files(files)
  let code = run(args, io, ansi_color, split_lines(stdin))
  { code, out: io.out(), err: io.err(), }
}

///|
test "interactiveReplMultilineEvalRecoveryAndResetTest" {
  let script = join_lines([
    "(* 跨行块注释，内部含句点 . 不应触发解析", "   仍然在注释中. *)",
    "Axiom Nat : Type.", "Axiom zero : Nat.  Axiom succ : Nat -> Nat.", "Definition id",
    "    (A : Type)", "    (x : A) : A :=", "    x.", ":type id Nat (succ zero)",
    ":whnf id Nat (succ zero)", ":env", "Definition aborted (A : Type)", ":cancel",
    "Check unknownVar.", "Check (zero : _).", ":reset", ":env", ":quit",
  ])
  let res = run_cli([], script, false, Map::new())
  assert_eq(res.code, 0)
  assert_true(res.out.contains("  Axiom Nat : Type."))
  assert_true(
    res.out.contains(
      "  Definition id : (A : Type) → (x : A) → A\n    := λA. λx. x.",
    ),
  )
  assert_true(res.out.contains("  id Nat (succ zero) : Nat"))
  assert_true(res.out.contains("  succ zero : Nat"))
  assert_true(res.out.contains("  (已取消当前输入)"))
  assert_true(res.out.contains("  (已重置全局语境)"))
  assert_true(res.out.contains("  (全局语境为空)"))

  // 交互式 REPL 下报错与提示符均通过同一输出流严格保序输出
  assert_eq(res.err, "")
  assert_true(
    res.out.contains(
      "  错误: <repl>:1:7-1:17: 变量 unknownVar 在作用域“Expr”中未定义\npetrel> ",
    ),
  )
  assert_true(res.out.contains("存在未解决的元变量"))

  // 开启 ANSI 着色时正常输出使用绿色（\u001B[32m），错误输出使用红色（\u001B[31m）
  let ansi_res = run_cli(
    [],
    "Definition prop : Type := Type.\nCheck bad.\n:q\n",
    true,
    Map::new(),
  )
  assert_true(
    ansi_res.out.contains(
      "\u{1B}[32m  Definition prop : Type\n    := Type.\u{1B}[0m",
    ),
  )
  assert_true(ansi_res.out.contains("\u{1B}[31m  错误:"))
}

///|
test "batchFileAndLoadCommandTest" {
  let ok_files : Map[String, String] = Map::new()
  ok_files["ok.pl12"] = join_lines([
    "Axiom A : Type.", "Axiom a : A.", "Definition idA : A -> A := fun x => x.",
    "Check idA a.",
  ])
  let batch_ok = run_cli(["ok.pl12"], "", false, ok_files)
  assert_eq(batch_ok.code, 0)
  assert_eq(batch_ok.err, "")
  assert_true(batch_ok.out.contains("idA a : A"))

  // 通过 -i 在加载文件后继续进入 REPL 并使用文件中的定义
  let interactive_after_load = run_cli(
    ["-i", "ok.pl12"],
    ":whnf idA a\n:q\n",
    false,
    ok_files,
  )
  assert_eq(interactive_after_load.code, 0)
  assert_true(interactive_after_load.out.contains("a : A"))

  let bad_files : Map[String, String] = Map::new()
  bad_files["bad.pl12"] = "Check missing.\n"
  let batch_bad = run_cli(["bad.pl12"], "", false, bad_files)
  assert_eq(batch_bad.code, 1)
  assert_true(batch_bad.err.contains("missing"))
}
