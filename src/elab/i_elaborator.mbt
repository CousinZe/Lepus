///|
/// 繁饰器接口。对应 Java 版 `IElaborator`。
///
/// Java 版接口的默认方法（`elaborateCheck`、按命令分派的 `elaborate`）在 MoonBit
/// 中改写为带 `IElaborator` 约束的泛型函数（`elaborate_check` / `elaborate_command`）。

///|
/// 公理繁饰结果：引入的变量与它们的类型。
pub struct AxiomResult {
  vars : Array[@core.CoreTerm]
  ty : @core.CoreTerm
}

///|
pub fn AxiomResult::vars(self : AxiomResult) -> Array[@core.CoreTerm] {
  self.vars
}

///|
pub fn AxiomResult::ty(self : AxiomResult) -> @core.CoreTerm {
  self.ty
}

///|
/// 定义繁饰结果：变量、类型与值。
pub struct DefinitionResult {
  var_term : @core.CoreTerm
  ty : @core.CoreTerm
  value : @core.CoreTerm
}

///|
pub fn DefinitionResult::var_term(self : DefinitionResult) -> @core.CoreTerm {
  self.var_term
}

///|
pub fn DefinitionResult::ty(self : DefinitionResult) -> @core.CoreTerm {
  self.ty
}

///|
pub fn DefinitionResult::value(self : DefinitionResult) -> @core.CoreTerm {
  self.value
}

///|
/// 检查命令繁饰结果。
pub struct CheckResult {
  term : @core.CoreTerm
  ty : @core.CoreTerm
}

///|
pub fn CheckResult::term(self : CheckResult) -> @core.CoreTerm {
  self.term
}

///|
pub fn CheckResult::ty(self : CheckResult) -> @core.CoreTerm {
  self.ty
}

///|
/// 推断结果：核心项与其类型。对应 Java 版 `IElaborator.Inferred`。
pub struct Inferred {
  term : @core.CoreTerm
  ty : @core.CoreTerm
}

///|
pub fn Inferred::term(self : Inferred) -> @core.CoreTerm {
  self.term
}

///|
pub fn Inferred::ty(self : Inferred) -> @core.CoreTerm {
  self.ty
}

///|
/// 命令级繁饰结果。对应 Java 版 `IElaborator.Result`。
pub enum ElabResult {
  Axiom(AxiomResult)
  Definition(DefinitionResult)
  Check(CheckResult)
}

///|
pub trait IElaborator {
  ///| 繁饰公理命令。
  fn elaborate_axiom(Self, @core.Context, @syntax.Command) -> AxiomResult raise @exc.TypeError

  ///| 繁饰定义命令。
  fn elaborate_definition(Self, @core.Context, @syntax.Command) -> DefinitionResult raise @exc.TypeError

  ///| 繁饰顶层表达式。
  fn elaborate_expr(Self, @core.Context, @syntax.Expr) -> Inferred raise @exc.TypeError
}

///|
/// 繁饰检查命令。对应 Java 版 `IElaborator.elaborateCheck`。
pub fn[E : IElaborator] elaborate_check(
  e : E,
  ctx : @core.Context,
  check : @syntax.Command,
) -> CheckResult raise @exc.TypeError {
  let expr = match check {
    @syntax.Command::Check(expr, _, _) => expr
    _ => abort("elaborate_check: 期望 Command.Check")
  }
  let inferred = e.elaborate_expr(ctx, expr)
  { term: inferred.term, ty: inferred.ty, }
}

///|
/// 按命令种类分派繁饰。对应 Java 版 `IElaborator.elaborate(ctx, command)`。
pub fn[E : IElaborator] elaborate_command(
  e : E,
  ctx : @core.Context,
  command : @syntax.Command,
) -> ElabResult raise @exc.TypeError {
  match command {
    @syntax.Command::Axiom(_, _, _, _, _) =>
      Axiom(e.elaborate_axiom(ctx, command))
    @syntax.Command::Definition(_, _, _, _, _, _, _, _) =>
      Definition(e.elaborate_definition(ctx, command))
    @syntax.Command::Check(_, _, _) => Check(elaborate_check(e, ctx, command))
    _ => raise @exc.type_error(command, "尚未实现")
  }
}

///|
/// 若元变量上下文仍有未求解的元变量，则汇总来源与约束抛出 `TypeError`。
/// 对应 Java 版 `IElaborator.checkUnsolvedMetas`。
pub fn[A : @source.ILocated] check_unsolved_metas(
  mctx : MetaContext,
  mctx_loc : A,
) -> Unit raise @exc.TypeError {
  if !mctx.has_unsolved() {
    return
  }
  let mut err = @exc.type_error(mctx_loc, "存在未解决的元变量")
  for solve in mctx.solves() {
    if solve.solution() is None {
      err = @exc.add_trace_ty(
        err,
        solve.inst_loc(),
        @util.weld([
          "此处引入的元变量",
          solve.meta().to_string(),
          "未解决",
        ]),
      )
      err = @exc.add_trace_ty(
        err,
        solve.source().loc(),
        @util.weld(["此元变量源于", solve.source().explain()]),
      )
    }
  }
  if !mctx.constraints().is_empty() {
    err = @exc.add_trace_nil_ty(
      err, "在语境中，类型检查收集到了以下元变量约束:",
    )
    for constraint in mctx.constraints() {
      let lhs = constraint.lhs()
      let rhs = constraint.rhs()
      err = @exc.add_trace_ty(
        err,
        constraint.loc(),
        @core.to_string(lhs) + " = " + @core.to_string(rhs),
      )
    }
  }
  raise err
}
