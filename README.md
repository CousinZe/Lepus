# lepus（天兔座）

[petrel](../petrel)（海燕）的 MoonBit 重写 —— 试验性依值类型 Lambda 演算。

- 局部无名（Locally Nameless）表示，基于语法 WHNF 的定义相等
- 元变量管理，MCElaborator（只收集约束、不求解）
- 命令行 REPL（`moon run src/cmd/petrel`）与 Web Playground（wasm-gc）

移植计划与规约见 [AGENTS.md](AGENTS.md)；行为金标由 Java 版 CLI 生成（`tools/golden.ps1`）。
