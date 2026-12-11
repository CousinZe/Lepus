///|
test "下标与上标数字" {
  assert_eq(@util.subscript_num("?m", 0), "?m₀")
  assert_eq(@util.subscript_num("?m", 3), "?m₃")
  assert_eq(@util.subscript_num("?m", 10), "?m₁₀")
  assert_eq(@util.subscript_num("?m", 123), "?m₁₂₃")
  assert_eq(@util.subscript_num("?m", -4), "?m₋₄")
  assert_eq(@util.superscript_num("?m", 0), "?m⁰")
  assert_eq(@util.superscript_num("?m", 1), "?m¹")
  assert_eq(@util.superscript_num("?m", 2), "?m²")
  assert_eq(@util.superscript_num("?m", 3), "?m³")
  assert_eq(@util.superscript_num("?m", 10), "?m¹⁰")
  assert_eq(@util.superscript_num("?m", 123), "?m¹²³")
  assert_eq(@util.superscript_num("?m", -4), "?m⁻⁴")
  assert_eq(@util.superscript_num("𝔻", 7), "𝔻⁷")
}

///|
test "weld：词字符间补空格" {
  // ASCII 词 + ASCII 词 → 空格
  assert_eq(@util.weld(["变量", "x", "已定义"]), "变量 x 已定义")
  // 中文 + 中文 → 不补空格
  assert_eq(@util.weld(["变量", "已定义"]), "变量已定义")
  // 数字 + 中文
  assert_eq(@util.weld(["第", "1", "个"]), "第 1 个")
  // 标点不补空格
  assert_eq(@util.weld(["错误:", "x"]), "错误:x")
  // 空段跳过；边界判断用去空白后的文本，但写入原文
  assert_eq(@util.weld(["a", "  ", "b"]), "a b")
  assert_eq(@util.weld(["  a  ", "b"]), "  a  b")
  // 数学字母数字区视作词字符
  assert_eq(@util.weld(["绑定变量", "𝔻₃"]), "绑定变量 𝔻₃")
  assert_eq(@util.weld([]), "")
}
