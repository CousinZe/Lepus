///|
/// 元变量求解条目。对应 Java 版 `MetaSolve`。
///
/// 记录元变量本身、其语法来源、实例化位置、目标类型与（可空的）闭合解；
/// `entry` 为向核心类型检查器暴露的 `MetaEntry` 缓存，写入解时同步更新。
pub struct MetaSolve {
  meta : @core.MetaData
  source : MetaSource
  inst_loc : @source.SourceLoc
  ty : @core.CoreTerm
  mut solution : @core.CoreTerm?
  mut entry : @core.MetaEntry
}

///|
/// 构造求解条目（包内）。对应 Java 版 `MetaSolve` 的包级构造器。
pub fn new_meta_solve(
  meta : @core.MetaData,
  source : MetaSource,
  inst_loc : @source.SourceLoc,
  ty : @core.CoreTerm,
) -> MetaSolve {
  if !@core.is_locally_closed(ty) {
    abort("MetaSolve: 元变量类型并非局部闭合")
  }
  { meta, source, inst_loc, ty, solution: None, entry: { ty, value: None, }, }
}

///|
pub fn MetaSolve::meta(self : MetaSolve) -> @core.MetaData {
  self.meta
}

///|
pub fn MetaSolve::source(self : MetaSolve) -> MetaSource {
  self.source
}

///|
pub fn MetaSolve::inst_loc(self : MetaSolve) -> @source.SourceLoc {
  self.inst_loc
}

///|
/// 元变量的目标类型（局部闭合，如望远镜提升后的 `Π Γ. A`）。
pub fn MetaSolve::ty(self : MetaSolve) -> @core.CoreTerm {
  self.ty
}

///|
pub fn MetaSolve::solution(self : MetaSolve) -> @core.CoreTerm? {
  self.solution
}

///|
/// 向核心类型检查器暴露的条目缓存。
pub fn MetaSolve::entry(self : MetaSolve) -> @core.MetaEntry {
  self.entry
}

///|
/// 写入闭合解并同步 `entry`（包内）。对应 Java 版 `MetaSolve.setSolution`。
fn MetaSolve::set_solution(self : MetaSolve, solution : @core.CoreTerm) -> Unit {
  if !@core.is_locally_closed(solution) {
    abort("MetaSolve.set_solution: 解并非局部闭合")
  }
  if !(self.solution is None) {
    abort("MetaSolve.set_solution: 元变量已求解")
  }
  self.solution = Some(solution)
  self.entry = { ty: self.ty, value: Some(solution), }
}
