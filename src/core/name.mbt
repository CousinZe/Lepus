///|
/// 名字。对应 Java 版 `Name`：`Free`（自由名，对象身份）或 `Bound`（绑定名，de Bruijn 索引）。
#derive(@debug.Debug)
pub enum Name {
  /// 自由名（全局对象身份）
  Free(FreeName)
  /// 绑定名（de Bruijn 索引，非负断言）
  Bound(Int32)
}

///|
/// 自由名。对应 Java 版 `Name.Free`（`@ObjectIdentity`）：以全局单调计数器
/// `id` 替代对象身份，相等与哈希均按 `id`。
#derive(@debug.Debug)
pub struct FreeName {
  id : Int32
  name : String
}

///|
/// 全局单调计数器。
let free_name_counter : Ref[Int32] = { val: 0, }

///|
/// 构造自由名。对应 Java 版 `Name.free(name)`。
pub fn make_free(name : String) -> FreeName {
  let id = free_name_counter.val
  free_name_counter.val = id + 1
  { id, name, }
}

///|
pub fn FreeName::name(self : FreeName) -> String {
  self.name
}

///|
pub fn FreeName::id(self : FreeName) -> Int32 {
  self.id
}

///|
/// 按 `id` 判等（对象身份语义）。对应 Java 版对象 `equals`/`==`。
pub impl Eq for FreeName with fn equal(a : FreeName, b : FreeName) -> Bool {
  a.id == b.id
}

///|
/// 按 `id` 哈希（对应 Java 版 `identityHashCode` 的替身，分布更均匀）。
pub impl Hash for FreeName with fn hash_combine(
  self : FreeName,
  hasher : Hasher,
) -> Unit {
  hasher.combine_int(self.id)
}

///|
/// 按 `id` 判等。对应 Java 版 `Name.Bound` 按 `dbi`、`Name.Free` 按身份。
pub impl Eq for Name with fn equal(a : Name, b : Name) -> Bool {
  match (a, b) {
    (Free(f1), Free(f2)) => f1.id == f2.id
    (Bound(d1), Bound(d2)) => d1 == d2
    _ => false
  }
}

///|
pub impl Hash for Name with fn hash_combine(self : Name, hasher : Hasher) -> Unit {
  match self {
    Free(f) => hasher.combine_int(f.id)
    Bound(dbi) => hasher.combine_int(dbi)
  }
}

///|
/// 与 Java 版一致：`Free` 打印名字，`Bound` 打印带下标的 `𝜼`（U+1D43B）。
pub impl Show for Name with fn to_string(self : Name) -> String {
  match self {
    Free(free) => free.name
    Bound(dbi) => @util.subscript_num("\u{1D43B}", dbi)
  }
}

///|
pub impl Show for FreeName with fn to_string(self : FreeName) -> String {
  self.name
}

///|
pub extend Name with Show::{to_string}

///|
pub extend FreeName with Show::{to_string}

///|
/// 把 `FreeName` 包成 `Name`（构造器对包外只读，故经此工厂）。
pub fn name_free(free : FreeName) -> Name {
  Free(free)
}

///|
/// 构造绑定名。对应 Java 版 `Name.bound(dbi)`（断言 `dbi >= 0`）。
pub fn make_bound(dbi : Int32) -> Name {
  if dbi < 0 {
    abort("Name.bound: dbi 不能为负数: \{dbi}")
  }
  Bound(dbi)
}
