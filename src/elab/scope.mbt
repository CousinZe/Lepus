///|
/// 词法作用域条目：自由名与其定义位置。对应 Java 版 `Scope.Entry`。
#derive(@debug.Debug)
pub struct ScopeEntry {
  free : @core.FreeName
  loc : @source.SourceLoc
}

///|
pub fn ScopeEntry::free(self : ScopeEntry) -> @core.FreeName {
  self.free
}

///|
pub fn ScopeEntry::loc(self : ScopeEntry) -> @source.SourceLoc {
  self.loc
}

///|
pub impl @source.ILocated for ScopeEntry with fn loc(self : ScopeEntry) -> @source.SourceLoc {
  self.loc
}

///|
/// 词法作用域。对应 Java 版 `Scope`（记录 + 可变哈希表）：`enter` 派生
/// 子作用域并沿 `parent` 链向上查找；同名条目以先到先得为准，不覆盖。
pub struct Scope {
  parent : Scope?
  name : String
  entries : Map[String, ScopeEntry]
}

///|
/// 构造全局作用域。对应 Java 版 `Scope.makeGlobal()`。
pub fn make_global_scope() -> Scope {
  let entries : Map[String, ScopeEntry] = Map::new()
  { parent: None, name: "全局", entries, }
}

///|
pub fn Scope::name(self : Scope) -> String {
  self.name
}

///|
pub fn Scope::is_global(self : Scope) -> Bool {
  self.parent is None
}

///|
/// 派生具名子作用域。对应 Java 版 `Scope.enter(name)`。
pub fn Scope::enter(self : Scope, name : String) -> Scope {
  let entries : Map[String, ScopeEntry] = Map::new()
  { parent: Some(self), name, entries, }
}

///|
/// 仅查本层。对应 Java 版 `Scope.lookupLocalEntry`。
pub fn Scope::lookup_local_entry(self : Scope, name : String) -> ScopeEntry? {
  self.entries.get(name)
}

///|
/// 沿父链查找。对应 Java 版 `Scope.lookupEntry`。
pub fn Scope::lookup_entry(self : Scope, name : String) -> ScopeEntry? {
  let mut iter : Scope? = Some(self)
  while true {
    match iter {
      Some(scope) =>
        match scope.lookup_local_entry(name) {
          Some(entry) => return Some(entry)
          None => iter = scope.parent
        }
      None => return None
    }
  }
  abort("unreachable")
}

///|
/// 沿父链查找自由名。对应 Java 版 `Scope.lookup`。
pub fn Scope::lookup(self : Scope, name : String) -> @core.FreeName? {
  match self.lookup_entry(name) {
    Some(entry) => Some(entry.free)
    None => None
  }
}

///|
/// 仅查本层自由名。对应 Java 版 `Scope.lookupLocal`。
pub fn Scope::lookup_local(self : Scope, name : String) -> @core.FreeName? {
  match self.lookup_local_entry(name) {
    Some(entry) => Some(entry.free)
    None => None
  }
}

///|
/// 登记条目；本层已有同名条目时原样返回该条目而不覆盖。
/// 对应 Java 版 `Scope.put(name, free, loc)`。
pub fn[A : @source.ILocated] Scope::put(
  self : Scope,
  name : String,
  free : @core.FreeName,
  loc : A,
) -> ScopeEntry? {
  match self.lookup_local_entry(name) {
    Some(existing) => Some(existing)
    None => {
      self.entries[name] = { free, loc: loc.loc(), }
      None
    }
  }
}

///|
/// 无位置信息地登记条目。对应 Java 版 `@TestOnly Scope.put(name, free)`。
pub fn Scope::put_nil(
  self : Scope,
  name : String,
  free : @core.FreeName,
) -> ScopeEntry? {
  self.put(name, free, @source.nil_sentinel())
}

///|
/// 本层全部条目（按登记先后）。对应 Java 版 `Scope.entries()`，
/// 供 CLI 的 `:env` 指令遍历全局语境。
pub fn Scope::entries(self : Scope) -> Map[String, ScopeEntry] {
  self.entries
}
