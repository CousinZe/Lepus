///|
/// 类型检查器接口。对应 Java 版 `ITypeChecker`。
///
/// Java 版以 `<MC extends IMetaContextRead>` 泛型参数传入元变量语境；
/// MoonBit 的 trait 方法不支持泛型参数，故此处以 `&IMetaContextRead`
/// trait object 传入，语义等价（动态派发，调用点无需显式上转）。
pub trait ITypeChecker {
  ///| 推断类型。
  fn infer(Self, LocalContext, &IMetaContextRead, CoreTerm) -> CoreTerm raise @exc.TypeError

  ///| 依类型检查。
  fn check(Self, LocalContext, &IMetaContextRead, CoreTerm, CoreTerm) -> Unit raise @exc.TypeError

  ///| 弱首范式。
  fn whnf(Self, LocalContext, &IMetaContextRead, CoreTerm) -> CoreTerm

  ///| 定义相等。
  fn def_eq(Self, LocalContext, &IMetaContextRead, CoreTerm, CoreTerm) -> Bool
}

///|
/// 构造类型错误。对应 Java 版 `TypeError.make(loc, message)`。
pub fn type_error(loc : @source.SourceLoc, message : String) -> @exc.TypeError {
  @exc.TypeError(@exc.make_exc(loc, message))
}

///|
/// 构造“期望类型 X，实际类型 Y”错误。
/// 对应 Java 版 `TypeError.expectedGot(loc, expected, got)`。
pub fn expected_got(
  loc : @source.SourceLoc,
  expected : CoreTerm,
  got : CoreTerm,
) -> @exc.TypeError {
  @exc.TypeError(
    @exc.make_exc(
      loc,
      "Expected type \{to_string(expected)}, got \{to_string(got)}",
    ),
  )
}
