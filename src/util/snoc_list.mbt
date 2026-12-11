///|
/// 尾插（snoc）持久链表：`snoc` 在尾部追加，`rev_get` 自尾向头取元素。
/// 与 Java 版 `club.doki7.petrel.util.SnocList` 对齐，供 `LocalContext` 记录有序望远镜。
#derive(Eq, @debug.Debug)
pub enum SnocList[T] {
  ///
  Nil
  /// (init, last, len)
  Snoc(SnocList[T], T, Int32)
}

///|
pub fn[T] SnocList::length(self : SnocList[T]) -> Int32 {
  match self {
    Nil => 0
    Snoc(_, _, len) => len
  }
}

///|
/// 自尾向头索引：`rev_get(0)` 返回最后追加的元素；越界抛错。
pub fn[T] SnocList::rev_get(
  self : SnocList[T],
  index : Int32,
) -> T raise Failure {
  let mut current = self
  let mut i = index
  while current is Snoc(init, last, _) {
    if i == 0 {
      return last
    }
    guard i > 0 else { raise Failure("index out of bounds: \{index}") }
    current = init
    i = i - 1
  }
  raise Failure("index out of bounds: \{index}")
}

///|
/// 头至尾为正序列表；`Nil` 产空数组。
pub fn[T] SnocList::to_list(self : SnocList[T]) -> Array[T] {
  let elements : Array[T] = []
  let mut current = self
  while current is Snoc(init, last, _) {
    elements.push(last)
    current = init
  }
  elements.rev()
}

///|
pub fn[T] SnocList::any_of(self : SnocList[T], predicate : (T) -> Bool) -> Bool {
  let mut current = self
  while current is Snoc(init, last, _) {
    if predicate(last) {
      return true
    }
    current = init
  }
  false
}

///|
/// 打印为 `["x", 1]` 形式，与 Java 版一致。
pub impl[T : Show] Show for SnocList[T] with fn to_string(self) {
  let buf = StringBuilder()
  buf.write_char('[')
  let elements = self.to_list()
  for idx, element in elements {
    buf.write_string(element.to_string())
    if idx < elements.length() - 1 {
      buf.write_string(", ")
    }
  }
  buf.write_char(']')
  buf.to_string()
}

///|
pub fn[T] snoc(head : SnocList[T], tail : T) -> SnocList[T] {
  Snoc(head, tail, head.length() + 1)
}

///|
pub extend SnocList with Show::{to_string}

///|
pub fn[T] nil() -> SnocList[T] {
  Nil
}

///|
/// 按正序把元素逐个 `snoc`。
pub fn[T] SnocList::from(list : Array[T]) -> SnocList[T] {
  let mut acc = nil()
  for element in list {
    acc = snoc(acc, element)
  }
  acc
}
