## Plan: Petrel → MoonBit re-vibe（lepus）

TL;DR：lepus 根目录直接作为 MoonBit module（moon CLI 管理，preferred-target = wasm-gc）。自底向上分 7 个阶段（脚手架 → util → syntax → core → elab → CLI/REPL → Web Playground），每阶段 = 一次可独立验收的 vibe 会话。架构与 Java 版对齐（局部无名 + 自由名身份 + MCElaborator 只收集不求解），实现按 MoonBit 惯用法改写。行为一致性：移植 JUnit 测试为 MoonBit test/inspect 快照 + Java CLI 跑 example 生成金标做差分。

### 用户决策
- 范围：util / syntax / core / elab / CLI+REPL / Web Playground；不含 Swing GUI（GUIMain 目前只是主题展示）、不含 petrel-inspect、tools/。
- 后端：wasm-gc 为主。
- 策略：架构对齐，局部按 MoonBit 习惯改写。
- 布局：lepus 根即 module。
- 测试预言：移植 JUnit + Java 金标差分。

### 映射约定（贯穿全阶段）
- sealed interface + record → enum（带标签字段）；Java 记录里缓存的 looseBound/hasMeta 作为构造子字段，只能经智能构造器创建。
- @ObjectIdentity（Name.Free、CoreTerm.Meta）→ struct 带全局单调计数器 id，Eq/Hash 按 id；不用 physical_equal（wasm-gc 下可用但哈希不便）。
- ImmutableSeq → Array（约定不可变）或 @immut/array；ImmutableChampMap → @immut/hashmap；IdentityHashMap → HashMap[Int, _]（按 id）。
- 受检异常 → suberror（LexicalError / ParseError / TypeError，共同 format() 方法）+ raise。
- Pair<T, ParseContext> 返回 → 元组；ParseContext 保持值语义（struct + 复制）。
- 显式栈：Subst 保留 fuel + 显式栈回退（wasm-gc 栈较浅），defEq/whnf 本就是循环，照搬。
- 注释/文档：简体中文，/// 文档注释；100 列、4 空格（moon fmt 为准）。

### Phase 0 脚手架（阻塞后续一切）
1. 在 lepus 根运行 moon new / 手写 moon.mod.json（name doki7/lepus，preferred-target wasm-gc，依赖 moonbitlang/x 用于 fs/sys）。
2. 建包骨架：src/util、src/syntax、src/core、src/elab、src/cmd/petrel（is-main）、src/playground（link wasm-gc exports）、各 moon.pkg.json 的 import 依赖链 util ← syntax ← core ← elab ← cmd/playground。
3. 拷贝 petrel-core/src/main/resources/resources/example/*.pl12 与 syntax.bnf 到 lepus/testdata/。
4. tools/golden 脚本（PowerShell）：用 petrel 的 Maven 构建产物跑 Java CLIMain 对每个 example 产出 testdata/golden/*.out。
5. AGENTS.md：写入上述映射约定、"一阶段一会话、先测后码、moon check/test 全绿再提交"规则。
6. Spike：验证 wasm-gc 下 moon run 能否读文件与 stdin（moonbitlang/x/fs、@sys）；若不可行，CLI 包额外允许 native/js 目标，库包保持全目标可编译。
验收：moon check、moon test（空）通过；golden 文件生成。

### Phase 1 util（依赖 0）
- SnocList（含 fork 所需的持久结构）、ConsList（或直接用 @immut/list 并写薄封装）、TextUtil.subscriptNum（含 𝔻 代理对字符）。
- 移植 SnocListTest、ConsListTest、IdentityMapTest（后者改测 id 映射）。
验收：moon test -p util 全绿。

### Phase 2 syntax（依赖 1；可与 Phase 3 前半并行）
- SourceLoc（含 NIL）、Token + Kind + KEYWORDS_MAP/BVR_KEYWORDS_MAP、ParseContext（IDLE/BVR/WVR 模式、nextToken、注释 (* *)、字符串、自然数用 BigInt）、Operator（Notation 优先级/结合性）、Expr/Command/ParamGroup/Argument/Program、Parser（按 syntax.bnf：axiom/check/definition/notation/macro、fun/forall/arrow/ann/app/binary-tail/隐式与具名实参）。
- 移植 LexerTest、ParserTest、AuditRegressionTest。
验收：moon test -p syntax 全绿；对 testdata 两个 example 解析不报错。

### Phase 3 core（依赖 1，syntax 仅用 SourceLoc）
- Name（Free{id,name} / Bound(dbi)，打印格式一致）、CoreTerm（Ann/Var/Meta/Lam/App 扁平 spine/Pi/Univ，智能构造器 ann/var/lam/app/pi/univ，is_locally_closed、equals 语义、toString 打印与 Java 字节级一致）。
- ISubst trait + Subst（inst/instN/open/close/closeN/subst，fuel 剪枝）与 NaiveSubst 参照实现。
- IContext trait、Context（全局）、LocalContext（@immut/hashmap + SnocList localNames，bind/unbind LIFO 断言，fork、isLocal/isGlobal）。
- MetaEntry、IMetaContextRead trait（RejectMeta/NoMeta 哨兵）。
- ITypeChecker trait、NaiveChecker、InferCheck（whnf 多 λ 一次 instN、defEq 显式栈、congruentByIdentity；infer/check 若 Java 版仍 Unsupported 则保持一致）。
- 移植 CoreTermTest、SubstTestBase→共享测试函数跑 Subst 与 NaiveSubst、ContextTest、InferCheckTestBase/InferCheckTest、NaiveCheckerTest。
验收：moon test -p core 全绿；Subst 与 NaiveSubst 在同一用例集上结果相等。

### Phase 4 elab（依赖 2、3）
- Scope（父链、lookupLocalEntry、alreadyDefined 报错）、MetaSource（defaultName）、MetaSolve、MetaContext（freshMeta 命名计数、solve、TermEq 约束收集、保序）、IElaborator（Result.Axiom/Definition/Check、checkUnsolvedMetas）、MCElaborator（elaborateAxiom/Definition/Check、表达式 infer/check、piOver 望远镜提升与带值局部变量内联、freshMetaTerm、Double Check 用 RejectMeta 调核心检查器并 addTrace）。
- Elaborator.java 若为空壳则不移植。
- 移植 MetaContextTest、MCElaboratorTest、MCElaboratorAuditTest、ZzProbeTest。
- 参考 doc/petrel/metavariable-implementation-plan.md 与 mc-elaborator-audit.md。
验收：moon test -p elab 全绿；错误信息文本与 Java 一致。

### Phase 5 CLI + REPL（依赖 4、Phase 0 spike）
- src/cmd/petrel：参数 -h/--help、-i/--interactive、文件列表（--gui 输出"不支持"）；executeFile/executeBuffer 逐命令繁饰；打印 Axiom/Definition/Check 格式与 Java 一致；ANSI 色（NO_COLOR、TERM=dumb）。
- REPL：:quit/:help/:cancel/:reset/:env/:type/:whnf/:load，多行缓冲 checkBufferState + hasUnclosedComment。
- 移植 CLIMainTest（抽出纯函数 run(args, input) -> (code, out, err) 以便测试）。
- 金标差分：tools/golden 再跑 moon run src/cmd/petrel -- testdata/example/x.pl12，与 golden/*.out 比较（NO_COLOR=1）。
验收：差分零差异；CLIMainTest 移植通过。

### Phase 6 Web Playground（依赖 4；与 5 并行）
- src/playground：导出 pub fn（如 run_source(String) -> String、reset()、type_of(String)），moon.pkg.json link.wasm-gc.exports，启用 js-string builtins 以便字符串跨边界。
- web/index.html + main.js：加载 target/wasm-gc/release/build/playground/playground.wasm，左侧编辑器（textarea 即可）、右侧输出，预置 church.pl12 示例。
- 安全：输出用 textContent 渲染，不用 innerHTML。
验收：本地 http 静态服务打开页面，church.pl12 输出与 golden 一致。

### 并行性
- Phase 2 与 Phase 3 可并行（core 只依赖 syntax 的 SourceLoc，可先在 Phase 2 首步完成）。
- Phase 5 与 Phase 6 可并行。

### 验证总表
- 每阶段：moon fmt、moon check --target wasm-gc、moon test --target wasm-gc。
- 结束：moon test --target all（库包）；tools/golden 差分零差异；浏览器手测 playground。

### 不在范围内
- Swing GUI、petrel-inspect 插件、tools/deepseek-search & forwarder。
- README 中未完成的目标（Miller 合一、归纳类型等）——只移植现状，新功能放后续计划。

### 进度跟踪
- [x] Phase 0 脚手架（moon.mod、gold 脚本、AGENTS.md）— commit 408cdb3
- [x] Phase 1 util（SnocList、TextUtil；ConsList/IdentityMap 按 MoonBit 惯例并入核心
      集合 @immut/list 与 Map，未单独建薄封装）
- [x] Phase 2 syntax：
      - src/source：SourceLoc（Point/Range/Nil、Isnad、span/point/range_loc/nil）
      - src/exc：PetrelExc + LexicalError/ParseError/TypeError（suberror）+ make_exc/
        add_trace*/format* 工厂（对应 Java SyntaxError/TypeError/ParseError 族）
      - src/syntax：Kind/Token（Java 语义 Eq、Show=lexeme）、ParseContext（值语义 +
        nextToken 词法核心）、Operator/Assoc、Expr/Command/ParamGroup/Argument/Program、
        parser.mbt（parse_program/command/axiom/check/definition/notation/macro/
        expr_impl/fun/pi/ann/arrow/term(Pratt)/app/implicit-arg/atom/param-group*/
        ident-list/expect-consume/expected-any-of-got/match-token/assoc、
        check_name_shadowing）
      - 测试：lexer_wbtest.mbt（LexerTest 全量 18 断言组）、parser_wbtest.mbt
        （ParserTest 全量 44 断言组）；AuditRegressionTest 在 Java 侧已注释 @Test 不移植
      - 验收：moon test --target wasm-gc 83/83 全绿；moon check 0 errors
      - 备注：parser 统一 `raise Error` 覆盖 Lexical+Parse 两类 suberror（对应 Java
        `throws SyntaxError`）；BigInt 优先级边界用 compare_int(±2^31) 替代
        intValueExact；`while true` 函数尾部配 abort 兜底（MoonBit loop 系迭代结构）
- [x] Phase 3 core：
      - src/core：Name/FreeName（全局单调 id 替身 @ObjectIdentity）、CoreTerm（缓存
        looseBound/hasMeta 的构造子字段 + 智能构造器 ann/var_of/var_dbi/meta/lam/app/
        app_spine/pi/univ，显式栈版 is_locally_closed/Eq/to_string_with_fuel）、
        ISubst（默认方法改写为带约束的泛型函数 isubst_*）、Subst（fuel 递归 + 显式栈
        回退，inst/inst_n/open/close/subst_free/subst 与参数化 subst_* 变体）、
        NaiveSubst、IContext/Context/LocalContext（@immut/hashmap + SnocList，fork O(1)）、
        MetaEntry、IMetaContextRead（NoMeta/RejectMeta）、ITypeChecker、NaiveChecker、
        InferCheck（whnf 循环 + defEq 显式栈）、term_util
      - 测试：core_term_wbtest.mbt（CoreTermTest 8 组）、subst_wbtest.mbt
        （SubstTestBase 6 组 × 燃料 0/1/2/3/128 + NaiveSubst，含结构共享与
        10000 层递归切栈）、context_wbtest.mbt（ContextTest 2 组）、
        infer_check_wbtest.mbt（InferCheckTestBase 的 WHNF/defEq 15 组 × 两实现 +
        InferCheck 专有 2 组）、naive_checker_wbtest.mbt（双向检查 5 组）；
        共享辅助抽到 core_test_util_wbtest.mbt
      - 验收：moon test --target wasm-gc 122/122 全绿；moon check 0 errors
      - 备注：依赖 elab.MetaContext 的用例（元变量解引用/求解/同余）待 Phase 4；
        Java `assertThrows(AssertionError)` 的断言路径在 MoonBit 为 abort 不可捕获，
        只移植合法流程与隔离性断言
- [x] Phase 4 elab：
      - src/elab：Scope（词法作用域链 + ScopeEntry，同名先到先得）、MetaSource
        （7 种来源 + 跨参数组展平取参、`_` 归一化为空串）、MetaSolve（条目缓存与
        同步写入解）、MetaContext（按创建保序的元变量表 + 约束队列，实现
        IMetaContextRead）、IElaborator（Axiom/Definition/Check 结果类型、默认方法
        改写为泛型函数 elaborate_check/elaborate_command、check_unsolved_metas
        诊断汇总）、MCElaborator（只收集不求解的繁饰器，infer/check/constraintEq/
        freshMetaTerm 望远镜提升，Double Check 用 RejectMeta 终检）
      - 测试：meta_context_wbtest.mbt（MetaContextTest 2 组）、
        mc_elaborator_wbtest.mbt（MCElaboratorTest 4 组：Leibniz 等式与依值组合子
        程序、入口点/遮蔽/下划线绑定、望远镜提升与带值局部内联、元变量首项应用与
        checkFun 分段约束、未解元变量诊断与原子性）、mc_elaborator_audit_wbtest.mbt
        （MCElaboratorAuditTest 3 组缺陷复现）；共享辅助在 elab_test_util_wbtest.mbt
      - 验收：moon test --target wasm-gc 132/132 全绿；moon check 0 errors
      - 备注：core 侧补了 `new_meta_data`/`meta_of` 跨包工厂（pub enum 构造器对包外
        只读）、`IMetaContextRead` 改为 `pub(open)` 供 elab 实现、
        `InferCheck.defEq` 补未解元变量按身份判等（原实现落到 default 分支直接
        返回 false，导致同一元变量应用两侧也不相等）；syntax 侧新增 ast_factory.mbt
        供手工拼装 AST
- [x] Phase 5 CLI + REPL：
      - src/cli（库包，全目标可编译）：CliIo 抽象（输出 + 文件读取）+ ScriptIo
        内存实现、Session、parse_args/CliArgs、Prepared/prepare 批处理阶段、
        Repl 一步一行的状态机（banner/prompt/feed/finish）、run 同步主流程
        （批处理文件 + 预读行驱动的 REPL）、checkBufferState/hasUnclosedComment/
        isCommandStart、多行缓冲与 `:type/:whnf/:env/:load/:reset/:cancel/:help/:quit`
        元指令、ANSI 着色与 printIndented 缩进、错误统一走 PetrelExc::format
      - src/cmd/petrel（native 可执行入口）：StdioIo 缓冲输出 + 异步刷出、异步读
        stdin 驱动同一套 Repl step API，交互式提示符即时显示；`NO_COLOR`/`TERM=dumb`
        判定着色；退出码透传
      - elab 侧补 `Scope::entries()` 与 `MCElaborator::checker()` 访问器
      - 测试：cli_wbtest.mbt 移植 CLIMainTest 2 组（交互式多行输入/求值/错误恢复/
        重置/ANSI、批处理文件 + `-i` + 失败退出码）
      - 验收：moon test --target wasm-gc 134/134 全绿；moon check（wasm-gc 与
        native）0 errors；`tools/golden.ps1 -Mode moon` 对 church.pl12 /
        import-this.pl12 差分零差异（退出码 0 / 1 一致）
      - 备注：core 的 `@stdio` 在 wasm-gc/js 下是 polyfill（直接 raise），故 CLI
        核心保持全同步，进程入口才用异步 IO；golden 脚本改用「先 `moon build
        --target native` 再直接跑可执行文件 + 文件重定向按 UTF-8 读取」，避免
        `moon run` 的编译告警与 PowerShell 5.1 的 ANSI 解码混进差分
- [ ] Phase 6 Web Playground
