///|
test "nil：长度 0、打印 []" {
  let nil : @util.SnocList[Int32] = @util.nil()
  assert_eq(nil.length(), 0)
  assert_eq(nil.to_string(), "[]")
  // Java 版的 Nil 为单例；MoonBit 下 Nil 无字段，结构相等即同构
  let nil2 : @util.SnocList[Int32] = @util.nil()
  assert_true(nil == nil2)
}

///|
test "nil：rev_get 越界抛错" {
  let nil : @util.SnocList[Int32] = @util.nil()
  try {
    ignore(nil.rev_get(0))
    assert_false(true) // 不应到达
  } catch {
    _ => ()
  }
  try {
    ignore(nil.rev_get(-1))
    assert_false(true) // 不应到达
  } catch {
    _ => ()
  }
}

///|
test "snoc：长度" {
  assert_eq(@util.snoc(@util.nil(), 1).length(), 1)
  let list = @util.snoc(@util.snoc(@util.snoc(@util.nil(), 1), 2), 3)
  assert_eq(list.length(), 3)
}

///|
test "snoc：rev_get 反向索引" {
  let list = @util.snoc(@util.snoc(@util.snoc(@util.nil(), "a"), "b"), "c")
  assert_eq(list.rev_get(0), "c")
  assert_eq(list.rev_get(1), "b")
  assert_eq(list.rev_get(2), "a")
  assert_eq(@util.SnocList::from(["a", "b", "c"]), list)
}

///|
test "snoc：rev_get 越界抛错" {
  let list = @util.snoc(@util.snoc(@util.nil(), 1), 2)
  try {
    ignore(list.rev_get(2))
    assert_false(true) // 不应到达
  } catch {
    _ => ()
  }
  try {
    ignore(list.rev_get(10))
    assert_false(true) // 不应到达
  } catch {
    _ => ()
  }
}

///|
test "snoc：打印按正序" {
  assert_eq(
    @util.snoc(@util.snoc(@util.snoc(@util.nil(), 1), 2), 3).to_string(),
    "[1, 2, 3]",
  )
  assert_eq(@util.SnocList::from([1, 2, 3]).to_string(), "[1, 2, 3]")
}

///|
test "snoc：init/last/len 字段" {
  let init = @util.snoc(@util.snoc(@util.nil(), 1), 2)
  let full = @util.snoc(init, 3)
  guard! full is @util.Snoc(i, last, len)
  assert_true(i == init)
  assert_eq(last, 3)
  assert_eq(len, 3)
}

///|
test "to_list：正序数组" {
  let empty : @util.SnocList[Int32] = @util.nil()
  assert_eq(empty.to_list(), [])
  assert_eq(@util.SnocList::from([10, 20, 30]).to_list(), [10, 20, 30])
  assert_eq(@util.SnocList::from(["x", "y", "z"]).rev_get(2), "x")
}

///|
test "any_of" {
  let list = @util.SnocList::from([1, 2, 3])
  assert_true(list.any_of(x => x == 2))
  assert_false(list.any_of(x => x > 3))
  let empty : @util.SnocList[Int32] = @util.nil()
  assert_false(empty.any_of(_ => true))
}
