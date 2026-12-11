///|
/// 语境条目。对应 Java 版 `IContext.Entry`（type 与可空 value）。
#derive(@debug.Debug)
pub(all) struct CtxEntry {
  ty : CoreTerm
  value : CoreTerm?
}

///|
pub fn CtxEntry::ty(self : CtxEntry) -> CoreTerm {
  self.ty
}

///|
pub fn CtxEntry::value(self : CtxEntry) -> CoreTerm? {
  self.value
}

///|
/// 全局语境。对应 Java 版 `Context`：以 `FreeName.id` 索引的可变哈希表
/// 替代 `IdentityHashMap`。仅存顶层声明；禁止存入含局部自由变量或
/// 元变量的项（`Context.bind` 的契约比 `IContext.bind` 更严格）。
pub struct Context {
  name : String
  entries : Map[Int32, CtxEntry]
}

///|
/// 构造全局语境。对应 Java 版 `Context.make(name)`。
pub fn make_context(name : String) -> Context {
  let entries : Map[Int32, CtxEntry] = Map::new()
  { name, entries, }
}

///|
/// 构造默认命名的全局语境。对应 Java 版 `Context.make()`。
pub fn make_context_default() -> Context {
  make_context("<global>")
}

///|
pub fn Context::name(self : Context) -> String {
  self.name
}

///|
/// 进入局部语境。对应 Java 版 `Context.enter(name)`。
pub fn Context::enter(self : Context, name : String) -> LocalContext {
  new_local_context(name, self)
}

///|
/// 绑定全局声明。对应 Java 版 `Context.bind`（带断言：不重复绑定、不含元变量）。
pub fn Context::bind(
  self : Context,
  free : FreeName,
  ty : CoreTerm,
  value : CoreTerm?,
) -> Context {
  if self.entries.contains(free.id) {
    abort("Context.bind: 重复绑定 '\{free.name}'")
  }
  if ty.has_meta() {
    abort("Context.bind: 全局声明类型含元变量")
  }
  match value {
    Some(v) =>
      if v.has_meta() {
        abort("Context.bind: 全局声明值含元变量")
      }
    None => ()
  }
  self.entries[free.id] = { ty, value, }
  self
}

///|
/// 解绑。对应 Java 版 `Context.unbind`（带断言）。
pub fn Context::unbind(self : Context, free : FreeName) -> Context {
  if !self.entries.contains(free.id) {
    abort("Context.unbind: 未绑定 '\{free.name}'")
  }
  self.entries.remove(free.id)
  self
}

///|
/// 查询。对应 Java 版 `Context.lookup`。
pub fn Context::lookup(self : Context, free : FreeName) -> CtxEntry? {
  self.entries.get(free.id)
}

///|
/// 元变量条目。对应 Java 版 `MetaEntry`（类型与可空值）。
#derive(@debug.Debug)
pub(all) struct MetaEntry {
  ty : CoreTerm
  value : CoreTerm?
}

///|
pub fn MetaEntry::ty(self : MetaEntry) -> CoreTerm {
  self.ty
}

///|
pub fn MetaEntry::value(self : MetaEntry) -> CoreTerm? {
  self.value
}
