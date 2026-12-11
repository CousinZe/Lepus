///|
/// 元变量语境只读接口。对应 Java 版 `IMetaContextRead`。
///
/// `pub(open)`：繁饰器（`elab` 包）的 `MetaContext` 需要在包外实现此接口。
pub(open) trait IMetaContextRead {
  ///| 查询元变量条目；未绑定时返回 `None`。
  fn lookup_meta(Self, MetaData) -> MetaEntry?
}

///|
/// 期望元变量已绑定，否则视为编程错误（对应 Java 版抛 `IllegalStateException`）。
pub fn[MC : IMetaContextRead] expect_meta(mc : MC, m : MetaData) -> MetaEntry {
  match mc.lookup_meta(m) {
    Some(entry) => entry
    None => abort("元变量未绑定: ?\{m.name}")
  }
}

///|
/// 元变量只读语境的预置哨兵。对应 Java 版 `IMetaContextRead.NoMeta`
/// （一切查询返回 `None`）与 `IMetaContextRead.RejectMeta`
/// （此处不应出现元变量，一切查询视为编程错误）。
pub enum MetaRead {
  NoMeta
  RejectMeta
}

///|
pub let no_meta : MetaRead = NoMeta

///|
pub let reject_meta : MetaRead = RejectMeta

///|
pub impl IMetaContextRead for MetaRead with fn lookup_meta(
  self : MetaRead,
  meta : MetaData,
) -> MetaEntry? {
  match self {
    NoMeta => None
    RejectMeta => abort("此处不应出现元变量: ?\{meta.name}")
  }
}
