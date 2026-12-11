///|
/// elab 包白盒测试的共享辅助（对应 Java 版各测试类的私有解析辅助与
/// `CoreTerm` 便捷构造器）。

///|
fn tloc() -> @source.SourceLoc {
  @source.nil_sentinel()
}

///|
fn vf(f : @core.FreeName) -> @core.CoreTerm {
  @core.var_of(@core.name_free(f), tloc())
}

///|
fn tvd(dbi : Int32) -> @core.CoreTerm {
  @core.var_dbi(dbi, tloc())
}

///|
fn tl(v : String, body : @core.CoreTerm) -> @core.CoreTerm {
  @core.lam(v, body, tloc())
}

///|
fn tp(dom : @core.CoreTerm, cod : @core.CoreTerm) -> @core.CoreTerm {
  @core.pi(dom, cod, None, tloc())
}

///|
fn tpn(
  dom : @core.CoreTerm,
  cod : @core.CoreTerm,
  n : String,
) -> @core.CoreTerm {
  @core.pi(dom, cod, Some(n), tloc())
}

///|
fn ta(t : @core.CoreTerm, ty : @core.CoreTerm) -> @core.CoreTerm {
  @core.ann(t, ty, tloc())
}

///|
fn tapp(f : @core.CoreTerm, a : @core.CoreTerm) -> @core.CoreTerm {
  @core.app(f, a)
}

///|
fn tspine(f : @core.CoreTerm, args : Array[@core.CoreTerm]) -> @core.CoreTerm {
  @core.app_spine(f, args)
}

///|
/// 取出变量项的自由名。
fn free_of(t : @core.CoreTerm) -> @core.FreeName {
  match t {
    @core.CoreTerm::Var(name, _) =>
      match name {
        @core.Name::Free(f) => f
        @core.Name::Bound(_) => abort("expected free name")
      }
    _ => abort("expected Var")
  }
}

///|
fn test_parse_program(src : String) -> @syntax.Program raise Error {
  @syntax.parse_program(@syntax.parse_context(src, "<test>", Map::new()))
}

///|
fn test_parse_command(src : String) -> @syntax.Command raise Error {
  test_parse_command_in(src, "<test>")
}

///|
fn test_parse_command_in(
  src : String,
  file : String,
) -> @syntax.Command raise Error {
  let (cmd, _) = @syntax.parse_command(
    @syntax.parse_context(src, file, Map::new()),
  )
  cmd.unwrap()
}

///|
fn test_parse_expr(src : String) -> @syntax.Expr raise Error {
  test_parse_expr_in(src, "<test>")
}

///|
fn test_parse_expr_in(src : String, file : String) -> @syntax.Expr raise Error {
  let (expr, _) = @syntax.parse_expr(
    @syntax.parse_context(src, file, Map::new()),
  )
  expr
}

///|
/// 繁饰命令；成功返回 `None`，失败返回错误。
fn elab_command_error(
  elab : MCElaborator,
  ctx : @core.Context,
  cmd : @syntax.Command,
) -> @exc.TypeError? {
  try {
    ignore(elaborate_command(elab, ctx, cmd))
    None
  } catch {
    e => Some(e)
  }
}

///|
/// 繁饰程序；成功返回 `None`，失败返回错误。
fn elab_program_error(
  elab : MCElaborator,
  ctx : @core.Context,
  program : @syntax.Program,
) -> @exc.TypeError? {
  try {
    ignore(elab.elaborate_program(ctx, program))
    None
  } catch {
    e => Some(e)
  }
}

///|
/// 繁饰顶层表达式；成功返回 `None`，失败返回错误。
fn elab_expr_error(
  elab : MCElaborator,
  ctx : @core.Context,
  expr : @syntax.Expr,
) -> @exc.TypeError? {
  try {
    ignore(elab.elaborate_expr(ctx, expr))
    None
  } catch {
    e => Some(e)
  }
}

///|
/// 错误的格式化文本。
fn error_text(e : @exc.TypeError) -> String {
  @exc.format_type(e)
}

///|
/// 错误的事后追加踪迹。
fn error_traces(e : @exc.TypeError) -> Array[(@source.SourceLoc, String)] {
  let @exc.TypeError(exc) = e
  exc.traces
}

///|
/// 空的局部名望远镜。
fn no_local_names() -> @util.SnocList[@core.FreeName] {
  @util.nil()
}
