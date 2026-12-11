///|
/// 源码位置的承载者。对应 Java 版 `ILocated`。
pub(open) trait ILocated {
  fn loc(Self) -> SourceLoc
}
