# AGENTS.md — lepus (petrel 的 MoonBit re-vibe)

lepus 是 [petrel](../petrel)（试验性依值类型 Lambda 演算，Java 实现）的 MoonBit 重写。
首要目标：**行为与 Java 版对齐**，其次才是惯用化改写。所有公开语义（打印格式、错误信息文本、
规约与判等结果）以 Java 版为预言（golden）。

## 阶段纪律（Vibe Coding 计划）

以下每一阶段 = 一次可独立验收的会话，按序进行（syntax 与 core 可并行，CLI 与 playground 可并行）：

1. **util** — `SnocList`、`TextUtil`（`ConsList` 为死代码不移植）
2. **syntax** — `SourceLoc`、词法、`ParseContext`、`Operator`、`Parser`（语法见 `testdata/syntax.bnf`）
3. **core** — `Name`、`CoreTerm`、`Subst`/`NaiveSubst`、`Context`/`LocalContext`、`NaiveChecker`、`InferCheck`
4. **elab** — `Scope`、`MetaSource`、`MetaSolve`、`MetaContext`、`MCElaborator`
5. **cmd/petrel** — CLI + REPL；此后运行 `tools/golden.ps1` 做金标差分
6. **playground** — Web 前端（wasm-gc）

每阶段的提交门槛：`moon fmt && moon check --target wasm-gc && moon test --target wasm-gc` 全绿，
移植的 JUnit 测试全部落地，且不破坏前一阶段的测试。

## 移植映射约定

- Java `sealed interface` + `record` → MoonBit `enum`（构造子字段具名）。
- Java 记录里缓存的 `looseBound`/`hasMeta` 等字段落为构造子字段；此类节点只能经智能构造器
  （`lam`/`app`/`pi`…）创建，禁止手工拼接。
- `@ObjectIdentity`（Java `Name.Free`、`CoreTerm.Meta` 的对象身份）→ `struct` 携带全局单调
  `id : Ref[Int]` 计数器分配的身份字段，`Eq`/`Hash` 按 `id`。
- `ImmutableSeq` → `Array`（约定为不可变，不得原地修改）；`ImmutableChampMap` →
  `@immut/hashmap.HashMap`；`IdentityHashMap` → `HashMap[Int, _]`（按 id 键）。
- `Pair<T1, T2>` → 元组 `(T1, T2)`；`FP.Func2` → 闭包。
- 受检异常族（`PetrelException` 及其子类）→ `suberror`（各自定义 `format() -> String`），
  函数签名用 `raise`；Java `assert` → `assert_true`/`guard`（发布构建下编译期消除）。
- 深递归沿用 Java 版的 fuel + 显式栈回退（wasm-gc 调用栈较浅）；天然迭代的算法保持迭代。
- 打印（`toString`）：实现 `Show::to_string`，输出与 Java 版逐字节一致（含 `𝔻`、上下标等字体字符）。
- 注释与文档一律简体中文；`///|` 分块；行宽 100。

## 命名与依赖方向

```
src/util   （无依赖）
src/exc    （无依赖） LexicalError / ParseError / SyntaxError / PetrelError / TypeError
src/syntax （util, exc）
src/core   （util, syntax  —— 仅使用 SourceLoc）
src/elab   （core, syntax, util, exc）
src/cmd/petrel   （elab…）pkgtype=executable
src/playground   （elab…）wasm-gc link 导出，供 web/ 加载
```

禁止反向依赖与跨层引用。

## 测试与金标

- `_test.mbt` 黑盒 / `_wbtest.mbt` 白盒；优先 `assert_eq`，结构化输出用 `inspect`。
- Java 版 JUnit 测试逐一移植；共性行为（`Subst` vs `NaiveSubst`）共用同一用例函数。
- `tools/golden.ps1`：
  - `-Mode java`：用 petrel 的 `CLIMain`（需 petrel 已 `mvn compile`）为 `testdata/example/*.pl12`
    生成 `testdata/golden/*.out`（`NO_COLOR=1`）；
  - `-Mode moon`：`moon run` MoonBit CLI 与金标逐文件 diff。
