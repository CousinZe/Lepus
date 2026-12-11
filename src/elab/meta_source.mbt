///|
/// 元变量的语法来源。对应 Java 版 `MetaSource`（sealed interface + record）。
///
/// Java 版各 record 只持有对应的 AST 变体（`Command.Definition`、`Expr.Fun` 等）；
/// MoonBit 没有“枚举变体类型”，故此处持有整个 `Command`/`Expr`，在访问器中
/// 重新匹配（形状不符视为编程错误，对应 Java 版的 `ClassCastException`）。
#derive(@debug.Debug)
pub enum MetaSource {
  /// (def, paramIdx) — 定义参数的类型
  DefParamType(@syntax.Command, Int32)
  /// (fun, paramIdx) — 匿名函数参数的类型
  FunParamType(@syntax.Expr, Int32)
  /// (pi, paramIdx) — Pi 类型参数的类型
  PiParamType(@syntax.Expr, Int32)
  /// (hole) — Hole 表达式的值
  Hole(@syntax.Expr)
  /// (hole) — Hole 表达式的类型
  HoleType(@syntax.Expr)
  /// (app, argIdx) — 函数应用对第 argIdx 个实参的期望类型
  AppDom(@syntax.Expr, Int32)
  /// (app, argIdx) — 函数应用接受第 argIdx 个实参后的结果类型
  AppCod(@syntax.Expr, Int32)
}

///|
/// 跨多个参数组展平地取出第 `param_idx` 个参数记号。
fn find_param_token(
  groups : Array[@syntax.ParamGroup],
  param_idx : Int32,
  kind : String,
) -> @syntax.Token {
  if param_idx >= 0 {
    let mut i = 0
    for group in groups {
      for token in group.names() {
        if i == param_idx {
          return token
        }
        i = i + 1
      }
    }
  }
  abort("无效的 \{kind}")
}

///|
/// 匿名占位参数 `_` 归一化为空串。
fn normalize_param_name(token : @syntax.Token) -> String {
  let lexeme = token.lexeme()
  if lexeme == "_" {
    ""
  } else {
    lexeme
  }
}

///|
fn def_param_token(def : @syntax.Command, param_idx : Int32) -> @syntax.Token {
  match def {
    @syntax.Command::Definition(_, param_groups, _, _, _, _, _, _) =>
      find_param_token(param_groups, param_idx, "MetaSource.DefParamType")
    _ => abort("MetaSource.DefParamType: 期望 Command.Definition")
  }
}

///|
fn fun_param_token(fun : @syntax.Expr, param_idx : Int32) -> @syntax.Token {
  match fun {
    @syntax.Expr::Fun(param_groups, _, _, _) =>
      find_param_token(param_groups, param_idx, "MetaSource.FunParamType")
    _ => abort("MetaSource.FunParamType: 期望 Expr.Fun")
  }
}

///|
fn pi_param_token(pi : @syntax.Expr, param_idx : Int32) -> @syntax.Token {
  match pi {
    @syntax.Expr::Pi(param_group, _, _, _) => {
      let names = param_group.names()
      if param_idx < 0 || param_idx >= names.length() {
        abort("无效的 MetaSource.PiParamType")
      }
      names[param_idx]
    }
    _ => abort("MetaSource.PiParamType: 期望 Expr.Pi")
  }
}

///|
fn app_arg(app : @syntax.Expr, arg_idx : Int32) -> @syntax.Argument {
  match app {
    @syntax.Expr::App(_, args, _) => {
      if arg_idx < 0 || arg_idx >= args.length() {
        abort("无效的 MetaSource.AppDom/AppCod")
      }
      args[arg_idx]
    }
    _ => abort("MetaSource.AppDom/AppCod: 期望 Expr.App")
  }
}

///|
/// 元变量在源码中的位置（参数类来源精确到具体参数记号）。
pub fn MetaSource::loc(self : MetaSource) -> @source.SourceLoc {
  match self {
    DefParamType(def, idx) => def_param_token(def, idx).loc()
    FunParamType(fun, idx) => fun_param_token(fun, idx).loc()
    PiParamType(pi, idx) => pi_param_token(pi, idx).loc()
    Hole(hole) => hole.loc()
    HoleType(hole) => hole.loc()
    AppDom(app, idx) => app_arg(app, idx).loc()
    AppCod(app, idx) => app_arg(app, idx).loc()
  }
}

///|
/// 根据元变量语法来源推导默认提示名（不含前导 `?` 与下标）。
pub fn MetaSource::default_name(self : MetaSource) -> String {
  match self {
    DefParamType(def, idx) => normalize_param_name(def_param_token(def, idx))
    FunParamType(fun, idx) => normalize_param_name(fun_param_token(fun, idx))
    PiParamType(pi, idx) => normalize_param_name(pi_param_token(pi, idx))
    Hole(_) => ""
    HoleType(_) => "t_hole"
    AppDom(_, _) => "t_dom"
    AppCod(_, _) => "t_cod"
  }
}

///|
/// 面向诊断的来源说明。
pub fn MetaSource::explain(self : MetaSource) -> String {
  match self {
    DefParamType(def, idx) => {
      let def_name = match def {
        @syntax.Command::Definition(name, _, _, _, _, _, _, _) => name.lexeme()
        _ => abort("MetaSource.DefParamType: 期望 Command.Definition")
      }
      @util.weld([
        "定义",
        def_name,
        "的第",
        (idx + 1).to_string(),
        "个参数",
        def_param_token(def, idx).lexeme(),
      ])
    }
    FunParamType(fun, idx) =>
      @util.weld([
        "匿名函数的第",
        (idx + 1).to_string(),
        "个参数",
        fun_param_token(fun, idx).lexeme(),
      ])
    PiParamType(pi, idx) =>
      @util.weld([
        "Pi 类型的第",
        (idx + 1).to_string(),
        "个参数",
        pi_param_token(pi, idx).lexeme(),
      ])
    Hole(_) => "Hole 表达式"
    HoleType(_) => "Hole 表达式的类型"
    AppDom(_, idx) =>
      @util.weld([
        "函数应用对第",
        (idx + 1).to_string(),
        "个实参的期望类型",
      ])
    AppCod(_, idx) =>
      @util.weld([
        "函数应用接受第",
        (idx + 1).to_string(),
        "个实参后的结果类型",
      ])
  }
}

///|
pub impl @source.ILocated for MetaSource with fn loc(self : MetaSource) -> @source.SourceLoc {
  MetaSource::loc(self)
}

///|
/// 定义参数的类型。对应 Java 版 `MetaSource.defParam`。
pub fn def_param(def : @syntax.Command, param_idx : Int32) -> MetaSource {
  DefParamType(def, param_idx)
}

///|
/// 匿名函数参数的类型。对应 Java 版 `MetaSource.funParam`。
pub fn fun_param(fun : @syntax.Expr, param_idx : Int32) -> MetaSource {
  FunParamType(fun, param_idx)
}

///|
/// Pi 类型参数的类型。对应 Java 版 `MetaSource.piParam`。
pub fn pi_param(pi : @syntax.Expr, param_idx : Int32) -> MetaSource {
  PiParamType(pi, param_idx)
}

///|
/// Hole 表达式的值。对应 Java 版 `MetaSource.hole`。
pub fn hole_source(hole : @syntax.Expr) -> MetaSource {
  Hole(hole)
}

///|
/// Hole 表达式的类型。对应 Java 版 `MetaSource.holeType`。
pub fn hole_type_source(hole : @syntax.Expr) -> MetaSource {
  HoleType(hole)
}

///|
/// 函数应用对第 `arg_idx` 个实参的期望类型。对应 Java 版 `MetaSource.appDom`。
pub fn app_dom(app : @syntax.Expr, arg_idx : Int32) -> MetaSource {
  AppDom(app, arg_idx)
}

///|
/// 函数应用接受第 `arg_idx` 个实参后的结果类型。对应 Java 版 `MetaSource.appCod`。
pub fn app_cod(app : @syntax.Expr, arg_idx : Int32) -> MetaSource {
  AppCod(app, arg_idx)
}

///|
/// 无实义位置处的 Hole 表达式（对应 Java 版 `@TestOnly new Expr.Hole()`）。
pub fn synthetic_hole() -> @syntax.Expr {
  @syntax.make_expr_hole(@syntax.underscore_token())
}
