///|
/// core 包白盒测试的共享辅助函数（对应 Java 版 `@TestOnly` 构造器与
/// `CoreTermTest` 的 `UNIV`/`var(...)` 等便捷入口）。

///|
fn tloc() -> @source.SourceLoc {
  @source.nil_sentinel()
}

///|
fn tv(s : String) -> CoreTerm {
  Var(Free(make_free(s)), tloc())
}

///|
fn tvd(dbi : Int32) -> CoreTerm {
  Var(Bound(dbi), tloc())
}

///|
fn tmeta(s : String) -> CoreTerm {
  meta(s, 0, tloc())
}

///|
fn tl(v : String, body : CoreTerm) -> CoreTerm {
  lam(v, body, tloc())
}

///|
fn tp(dom : CoreTerm, cod : CoreTerm) -> CoreTerm {
  pi(dom, cod, None, tloc())
}

///|
fn tpn(dom : CoreTerm, cod : CoreTerm, n : String) -> CoreTerm {
  pi(dom, cod, Some(n), tloc())
}

///|
fn ta(t : CoreTerm, ty : CoreTerm) -> CoreTerm {
  ann(t, ty, tloc())
}

///|
fn hash_of(t : CoreTerm) -> Int32 {
  hash(t)
}

///|
/// 以既有 `FreeName` 实例构造变量。
fn vf(f : FreeName) -> CoreTerm {
  Var(Free(f), tloc())
}

///|
/// 取出变量的名字。
fn name_of(t : CoreTerm) -> Name {
  match t {
    Var(n, _) => n
    _ => abort("expected Var")
  }
}

///|
/// 取出应用的实参序列。
fn spine_of(t : CoreTerm) -> ReadOnlyArray[CoreTerm] {
  match t {
    App(_, spine, _, _) => spine
    _ => abort("expected App")
  }
}

///|
/// 推断类型，出错即视为测试失败。
fn naive_infer_or_abort(ctx : LocalContext, term : CoreTerm) -> CoreTerm {
  naive_infer(ctx, reject_meta, term) catch {
    e => abort("unexpected TypeError: \{@exc.format_type(e)}")
  }
}

///|
/// 依类型检查，出错即视为测试失败。
fn naive_check_or_abort(
  ctx : LocalContext,
  term : CoreTerm,
  ty : CoreTerm,
) -> Unit {
  naive_check(ctx, reject_meta, term, ty) catch {
    e => abort("unexpected TypeError: \{@exc.format_type(e)}")
  }
}
