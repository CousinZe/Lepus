///|
/// 语境接口。对应 Java 版 `IContext<C>`。
pub trait IContext {
  ///| 绑定条目，返回自身语境。
  fn bind(Self, FreeName, CoreTerm, CoreTerm?) -> Self

  ///| 解绑条目，返回自身语境。
  fn unbind(Self, FreeName) -> Self

  ///| 查询条目。
  fn lookup(Self, FreeName) -> CtxEntry?
}

///|
/// 让 `Context` 满足 `IContext`。
pub impl IContext for Context with fn bind(
  self : Context,
  free : FreeName,
  ty : CoreTerm,
  value : CoreTerm?,
) -> Context {
  Context::bind(self, free, ty, value)
}

///|
pub impl IContext for Context with fn unbind(self : Context, free : FreeName) -> Context {
  Context::unbind(self, free)
}

///|
pub impl IContext for Context with fn lookup(self : Context, free : FreeName) -> CtxEntry? {
  Context::lookup(self, free)
}

///|
/// 局部语境。对应 Java 版 `LocalContext`：共享全局 `Context` 引用，局部
/// `entries` 为持久化哈希映射（`@immut/hashmap`，按 `FreeName.id` 身份索引），
/// `localNames` 为 `SnocList`，支持 LIFO `unbind` 断言与 O(1) `fork` 派生。
pub struct LocalContext {
  name : String
  context_ref : Context
  mut local_entries : @hashmap.HashMap[Int32, CtxEntry]
  mut local_names : @util.SnocList[FreeName]
}

///|
/// 构造局部语境（内部）。
pub fn new_local_context(name : String, context_ref : Context) -> LocalContext {
  {
    name,
    context_ref,
    local_entries: @hashmap.HashMap::empty(),
    local_names: @util.nil(),
  }
}

///|
pub fn LocalContext::name(self : LocalContext) -> String {
  self.name
}

///|
/// 有序局部名望远镜。对应 Java 版 `LocalContext.localNames()`。
pub fn LocalContext::local_names(
  self : LocalContext,
) -> @util.SnocList[FreeName] {
  self.local_names
}

///|
/// 绑定局部条目。对应 Java 版 `LocalContext.bind`（带断言：不与局部或
/// 全局重复绑定）。
pub fn LocalContext::bind(
  self : LocalContext,
  free : FreeName,
  ty : CoreTerm,
  value : CoreTerm?,
) -> LocalContext {
  if self.local_entries.contains(free.id) {
    abort("LocalContext.bind: 局部重复绑定 '\{free.name}'")
  }
  if !(self.context_ref.lookup(free) is None) {
    abort("LocalContext.bind: 与全局冲突 '\{free.name}'")
  }
  self.local_entries = self.local_entries.insert(free.id, { ty, value, })
  self.local_names = @util.snoc(self.local_names, free)
  self
}

///|
/// 绑定无值条目。对应 Java 版 `IContext.bind(free, type)` 默认方法。
pub fn LocalContext::bind_type(
  self : LocalContext,
  free : FreeName,
  ty : CoreTerm,
) -> LocalContext {
  self.bind(free, ty, None)
}

///|
/// 解绑。对应 Java 版 `LocalContext.unbind`（带 LIFO 断言）。
pub fn LocalContext::unbind(
  self : LocalContext,
  free : FreeName,
) -> LocalContext {
  match self.local_names {
    @util.Snoc(init, last, _) => {
      if last.id != free.id {
        abort(
          "LocalContext.unbind: 违反 LIFO（期望 '\{last.name}'，实为 '\{free.name}'）",
        )
      }
      if !self.local_entries.contains(free.id) {
        abort("LocalContext.unbind: 未绑定 '\{free.name}'")
      }
      self.local_names = init
      self.local_entries = self.local_entries.remove(free.id)
      self
    }
    @util.Nil => abort("LocalContext.unbind: 局部语境为空")
  }
}

///|
/// 按逆序弹出并解绑一批按正序压入的局部变量。
/// 对应 Java 版 `LocalContext.unbindN`。
pub fn LocalContext::unbind_n(
  self : LocalContext,
  frees : Array[FreeName],
) -> LocalContext {
  for i = frees.length() - 1; i >= 0; i = i - 1 {
    ignore(self.unbind(frees[i]))
  }
  self
}

///|
/// O(1) 派生独立的局部上下文副本：共享全局 `Context`，局部持久化结构共享，
/// 后续修改互不影响。对应 Java 版 `LocalContext.fork`。
pub fn LocalContext::fork(self : LocalContext) -> LocalContext {
  {
    name: self.name,
    context_ref: self.context_ref,
    local_entries: self.local_entries,
    local_names: self.local_names,
  }
}

///|
/// 仅查局部。对应 Java 版 `LocalContext.lookupLocal`。
pub fn LocalContext::lookup_local(
  self : LocalContext,
  free : FreeName,
) -> CtxEntry? {
  self.local_entries.get(free.id)
}

///|
/// 仅查全局。对应 Java 版 `LocalContext.lookupGlobal`。
pub fn LocalContext::lookup_global(
  self : LocalContext,
  free : FreeName,
) -> CtxEntry? {
  self.context_ref.lookup(free)
}

///|
pub fn LocalContext::is_local(self : LocalContext, free : FreeName) -> Bool {
  self.local_entries.contains(free.id)
}

///|
pub fn LocalContext::is_global(self : LocalContext, free : FreeName) -> Bool {
  !self.local_entries.contains(free.id) &&
  !(self.context_ref.lookup(free) is None)
}

///|
pub fn LocalContext::lookup(self : LocalContext, free : FreeName) -> CtxEntry? {
  match self.local_entries.get(free.id) {
    Some(entry) => Some(entry)
    None => self.context_ref.lookup(free)
  }
}

///|
/// 让 `LocalContext` 满足 `IContext`。
pub impl IContext for LocalContext with fn bind(
  self : LocalContext,
  free : FreeName,
  ty : CoreTerm,
  value : CoreTerm?,
) -> LocalContext {
  LocalContext::bind(self, free, ty, value)
}

///|
pub impl IContext for LocalContext with fn unbind(
  self : LocalContext,
  free : FreeName,
) -> LocalContext {
  LocalContext::unbind(self, free)
}

///|
pub impl IContext for LocalContext with fn lookup(
  self : LocalContext,
  free : FreeName,
) -> CtxEntry? {
  LocalContext::lookup(self, free)
}
