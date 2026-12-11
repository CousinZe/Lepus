///|
/// 元变量约束。对应 Java 版 `MetaContext.Constraint`（sealed interface，仅 `TermEq`）。
pub enum Constraint {
  /// (lhs, rhs, ctx, loc)
  TermEq(@core.CoreTerm, @core.CoreTerm, @core.LocalContext, @source.SourceLoc)
}

///|
pub fn Constraint::lhs(self : Constraint) -> @core.CoreTerm {
  match self {
    TermEq(lhs, _, _, _) => lhs
  }
}

///|
pub fn Constraint::rhs(self : Constraint) -> @core.CoreTerm {
  match self {
    TermEq(_, rhs, _, _) => rhs
  }
}

///|
pub fn Constraint::ctx(self : Constraint) -> @core.LocalContext {
  match self {
    TermEq(_, _, ctx, _) => ctx
  }
}

///|
pub fn Constraint::loc(self : Constraint) -> @source.SourceLoc {
  match self {
    TermEq(_, _, _, loc) => loc
  }
}

///|
pub impl @source.ILocated for Constraint with fn loc(self : Constraint) -> @source.SourceLoc {
  Constraint::loc(self)
}

///|
/// 繁饰期元变量上下文表。对应 Java 版 `MetaContext`。
///
/// 维护局部闭合的元变量条目 `MetaSolve`，按创建先后保序存储，
/// 并向核心类型检查器提供 `IMetaContextRead` 只读视图。
pub struct MetaContext {
  next_ids : Map[String, Int32]
  order : Array[MetaSolve]
  by_id : Map[Int32, MetaSolve]
  constraint_list : Array[Constraint]
}

///|
/// 构造空元变量上下文。对应 Java 版 `MetaContext.make()`。
pub fn make_meta_context() -> MetaContext {
  let next_ids : Map[String, Int32] = Map::new()
  let by_id : Map[Int32, MetaSolve] = Map::new()
  { next_ids, order: [], by_id, constraint_list: [], }
}

///|
/// 以显式提示名分配并注册一个新的闭合元变量。
///
/// - `name`：用于打印与诊断的提示名，不含前导 `?` 与下标
/// - `source`：元变量的语法来源
/// - `inst_loc`：元变量在当前核心项中的实例化位置
/// - `ty`：局部闭合的目标类型，如望远镜提升后的 `Π Γ. A`
pub fn MetaContext::fresh_meta(
  self : MetaContext,
  name : String,
  source : MetaSource,
  inst_loc : @source.SourceLoc,
  ty : @core.CoreTerm,
) -> MetaSolve {
  if !@core.is_locally_closed(ty) {
    abort("MetaContext.fresh_meta: 元变量类型并非局部闭合")
  }
  let n = match self.next_ids.get(name) {
    Some(id) => id
    None => 0
  }
  self.next_ids[name] = n + 1
  let meta = @core.new_meta_data(name, n, inst_loc)
  let solve = new_meta_solve(meta, source, inst_loc, ty)
  self.by_id[meta.id()] = solve
  self.order.push(solve)
  solve
}

///|
/// 根据 `MetaSource::default_name()` 自动推导提示名。
pub fn MetaContext::fresh_meta_source(
  self : MetaContext,
  source : MetaSource,
  inst_loc : @source.SourceLoc,
  ty : @core.CoreTerm,
) -> MetaSolve {
  self.fresh_meta(source.default_name(), source, inst_loc, ty)
}

///|
/// 以来源自身位置作为实例化位置（对应 Java 版 `@TestOnly freshMeta(source, type)`）。
pub fn MetaContext::fresh_meta_at(
  self : MetaContext,
  source : MetaSource,
  ty : @core.CoreTerm,
) -> MetaSolve {
  self.fresh_meta_source(source, source.loc(), ty)
}

///|
/// 以显式提示名、无实义来源与位置分配（对应 Java 版 `@TestOnly freshMeta(name, type)`）。
pub fn MetaContext::fresh_meta_named(
  self : MetaContext,
  name : String,
  ty : @core.CoreTerm,
) -> MetaSolve {
  self.fresh_meta(
    name,
    hole_source(synthetic_hole()),
    @source.nil_sentinel(),
    ty,
  )
}

///|
/// 为当前上下文中尚未求解的元变量写入闭合解；禁止对未绑定或已求解的元变量赋值。
pub fn MetaContext::solve(
  self : MetaContext,
  meta : @core.MetaData,
  solution : @core.CoreTerm,
) -> Unit {
  if !@core.is_locally_closed(solution) {
    abort("MetaContext.solve: 解并非局部闭合")
  }
  let entry = self.expect_solve(meta)
  if !(entry.solution() is None) {
    abort("元变量已求解: \{meta.to_string()}")
  }
  entry.set_solution(solution)
}

///|
pub fn MetaContext::lookup_solve(
  self : MetaContext,
  meta : @core.MetaData,
) -> MetaSolve? {
  self.by_id.get(meta.id())
}

///|
/// 期望元变量已注册，否则视为编程错误
/// （对应 Java 版 `MetaContext.expectSolve` 抛 `IllegalStateException`）。
pub fn MetaContext::expect_solve(
  self : MetaContext,
  meta : @core.MetaData,
) -> MetaSolve {
  match self.by_id.get(meta.id()) {
    Some(solve) => solve
    None => abort("元变量未绑定: \{meta.to_string()}")
  }
}

///|
/// 按创建先后顺序返回所有元变量求解条目（返回内部数组，调用方不得修改）。
pub fn MetaContext::solves(self : MetaContext) -> Array[MetaSolve] {
  self.order
}

///|
pub fn MetaContext::add_constraint(
  self : MetaContext,
  lhs : @core.CoreTerm,
  rhs : @core.CoreTerm,
  ctx : @core.LocalContext,
  loc : @source.SourceLoc,
) -> Unit {
  self.constraint_list.push(TermEq(lhs, rhs, ctx, loc))
}

///|
/// 按收集先后顺序返回所有约束（返回内部数组，调用方不得修改）。
pub fn MetaContext::constraints(self : MetaContext) -> Array[Constraint] {
  self.constraint_list
}

///|
pub fn MetaContext::has_unsolved(self : MetaContext) -> Bool {
  for solve in self.order {
    if solve.solution() is None {
      return true
    }
  }
  false
}

///|
pub impl @core.IMetaContextRead for MetaContext with fn lookup_meta(
  self : MetaContext,
  meta : @core.MetaData,
) -> @core.MetaEntry? {
  match self.by_id.get(meta.id()) {
    Some(solve) => Some(solve.entry())
    None => None
  }
}

///|
/// 将只读接口实现提升为可直接点调用的方法。
pub extend MetaContext with @core.IMetaContextRead::{lookup_meta}
