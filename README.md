# lepus（天兔座）

*试验性依值类型 Lambda 演算 —— 一个教学实现*

---

**lepus** 是一门试验性依值类型 Lambda 演算（dependent type theory）的 **教学实现**
（pedagogical implementation）：它的首要目标是**把一个依赖类型检查器的骨架讲清楚**，
而不是做一个完备的证明助手或高性能内核。

代码按"读得懂"来组织：每个包对应一个清晰的概念，核心数据结构与算法都保留了展开的、
便于逐步推演的写法，注释用简体中文说明**为什么**这样设计，而不只是复述代码在做什么。
它适合作为学习以下主题的参考读物：

- 局部无名（Locally Nameless）表示法与非德布鲁因层级（de Bruijn Level, DBL）
- 基于语法弱首范式（Syntactical WHNF）的定义相等性检查
- 双向类型检查（bidirectional type checking）的推断 / 检查两种模式
- 元变量（metavariable）的分配、命名、来源追溯与约束收集
- 从具体语法到核心项的繁饰（elaboration），以及"只收集约束、不求解"的繁饰器分工
- 显式栈 + fuel 预算替代深递归（对 wasm 等浅栈后端友好）
- 把对象身份（object identity）显式化为可比较、可哈希的 id 字段

---

目录结构（MoonBit module，根目录即 `moon.mod`）：

- `src/util` 小工具：`SnocList`（持久尾插表）、`TextUtil`（含 `𝔻` 与下标字符打印）
- `src/source` `SourceLoc` 与 `ILocated`
- `src/exc` 错误族：公共载荷 `PetrelExc`（消息 / 位置 / 事后追加的踪迹）+
  `LexicalError` / `ParseError` / `TypeError` 三个 `suberror`
- `src/syntax` 词法、记号、运算符优先级、AST、`Parser`（文法见 `testdata/syntax.bnf`）
- `src/core` 核心：`Name`、`CoreTerm`、`Subst` / `NaiveSubst`、`Context` / `LocalContext`、
  `NaiveChecker`、`InferCheck`
- `src/elab` 繁饰：`Scope`、`MetaSource`、`MetaSolve`、`MetaContext`、`IElaborator`、`MCElaborator`
- `src/cli` 命令行与 REPL 的库实现（IO 经 `CliIo` 抽象，核心全同步）
- `src/cmd/petrel` 可执行入口（native）
- `testdata` 示例程序（`.pl12`）、文法 `syntax.bnf`、行为金标 `golden/`
- `tools/golden.ps1` 金标生成与差分脚本
- `plan.md` 分阶段实现计划与进度跟踪

依赖方向严格自底向上，不允许反向引用：`util`（无内部依赖）→ `source` → `exc` / `syntax`
→ `core` → `elab` → `cli` → `cmd/petrel`；其中 `core` / `elab` / `cli` 也各自直接依赖
`source`、`exc`、`util`。

---

## 上手

```bash
# 跑全部测试
moon test --target wasm-gc

# 构建命令行程序
moon build --target native src/cmd/petrel

# 批处理一个示例文件
moon run --target native src/cmd/petrel -- testdata/example/church.pl12

# 进入交互式 REPL（不指定文件即进入）
moon run --target native src/cmd/petrel
```

REPL 支持的命令：

```
Axiom <id>+ : <type>.                    声明公理（亦可用 Postulate / Assumption）
Definition <id> <params> : <T> := <e>.   定义常量或定理（亦可用 Theorem / Lemma 等）
Check <expr>.                            繁饰并推断表达式的类型

:type <expr>   (:t)     直接推断表达式的类型
:whnf <expr>   (:eval)  归约至弱首范式并显示类型
:env           (:ctx)   查看当前全局语境中的所有声明
:load <file>   (:l)     加载并执行指定源文件
:reset                  清空当前全局语境
:cancel        (:c)     放弃正在输入的多行命令
:help          (:h)     显示帮助
:quit          (:q)     退出
```

命令以 `.` 结束，支持跨行输入与 `(* ... *)` 注释；设置 `NO_COLOR=1` 可关闭 ANSI 着色。

金标差分（把输出与 `testdata/golden/` 逐字节比较）：

```powershell
powershell -NoProfile -File tools/golden.ps1 -Mode moon
```

---

## 设计要点（教学取向）

- **局部无名 + 自由名身份。** 绑定变量用德布鲁因索引，局部无名避免了在开放项上做捕获避免
  替换的麻烦；自由名（`Name.Free`）与元变量（`CoreTerm.Meta`）需要"同一个对象"的语义，
  这里显式建模为携带全局单调计数器的 `id` 字段，`Eq` / `Hash` 一律按 `id` 判定。
- **两套替换互相校验。** `NaiveSubst` 是直白的参照实现，`Subst` 是带 fuel 预算、显式栈
  与结构共享的版本。测试用**同一组用例**跑两套实现并要求结果一致——既讲清了"优化版为什么
  是对的"，也把两处真实 bug（实参逆序、破坏结构共享）钉在了回归测试里。
- **两套类型检查器互相校验。** `NaiveChecker` 逐条规则直译，`InferCheck` 用多 λ 一次性
  `instN`、显式栈 `defEq` 等技巧提速；同样共用用例集。
- **`MCElaborator` 只收集、不求解。** 它为缺失的类型生成元变量、把等式约束记入
  `MetaContext`，不负责合一。这样"繁饰器"与"合一器"两个关注点被干净地拆开，便于后续接入
  Miller 模式合一或高阶合一。
- **元变量来源可追溯。** 每个元变量都带一个 `MetaSource`（来自定义参数类型、函数参数类型、
  Pi 参数类型、洞、洞的类型、应用的定义域 / 上域……），错误信息因此能指出"这个未解元变量
  是在哪条语法里冒出来的"，而不是只报一个匿名占位符。
- **深递归显式化。** 替换与判等沿用"fuel 预算 + 显式栈回退"的结构，天然迭代的算法保持
  迭代——这既是教学上值得一看的写法，也让实现能在 wasm 等调用栈较浅的后端上跑通。

---

## 已实现

- [x] 非德布鲁因层级（de Bruijn Level, DBL）的局部无名表示法
- [x] 基于语法弱首范式（Syntactical WHNF）的定义相等性检查
- [x] 元变量管理（分配、命名、来源追溯、约束收集）
- [x] 基本繁饰器 `MCElaborator`（推断 / 检查双模式，Pi 望远镜提升）
- [x] 命令行批处理与交互式 REPL
- [x] 配套测试：各包黑盒 / 白盒测试 + 示例程序金标差分

## 进一步试验目标

- [ ] 基于 Miller 模式的可判定合一算法
- [ ] 归纳类型（Inductive Type）、正性检查与消去子（Eliminator）生成
- [ ] 基于 Huet 高阶合一算法的消去子编程实用化
- [ ] 递归与停机检查
- [ ] 依值类型模式匹配
- [ ] 宇宙层级与宇宙多态
- [ ] Web Playground（wasm-gc 前端）

---

## 工具链

- [MoonBit](https://docs.moonbitlang.com)（module `doki7/lepus`，`preferred_target = "wasm-gc"`）
- 库包在 `wasm-gc` 与 `native` 下均可编译；可执行入口 `src/cmd/petrel` 仅 `native`
- 开发循环：`moon fmt` → `moon check --target wasm-gc` → `moon test --target wasm-gc`
- 编码约定与工具说明见 [AGENTS.md](AGENTS.md)，分阶段计划见 [plan.md](plan.md)
