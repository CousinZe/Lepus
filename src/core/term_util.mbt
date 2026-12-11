///|
/// 核心项数组的辅助函数（供两个检查器的 whnf 使用）。

///|
/// 逆序拷贝。对应 Java 版 `ImmutableSeq.reversed()`。
pub fn reversed(arr : Array[CoreTerm]) -> Array[CoreTerm] {
  let out : Array[CoreTerm] = Array::new(capacity=arr.length())
  for i = arr.length() - 1; i >= 0; i = i - 1 {
    out.push(arr[i])
  }
  out
}

///|
/// 自 `start` 起的拷贝。对应 Java 版 `ImmutableSeq.drop(start)`。
pub fn drop_from(arr : Array[CoreTerm], start : Int32) -> Array[CoreTerm] {
  let out : Array[CoreTerm] = Array::new(capacity=arr.length() - start)
  for i = start; i < arr.length(); i = i + 1 {
    out.push(arr[i])
  }
  out
}

///|
/// 自 `start` 起的子数组视图拷贝（保持原序）。
pub fn take_range(
  arr : Array[CoreTerm],
  start : Int32,
  count : Int32,
) -> Array[CoreTerm] {
  let out : Array[CoreTerm] = Array::new(capacity=count)
  for i = start; i < start + count; i = i + 1 {
    out.push(arr[i])
  }
  out
}
