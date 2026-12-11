///|
/// 核心项测试。对应 Java 版 `CoreTermTest`。
test "core term app spine flattening and empty identity" {
  let f = tv("f")
  let g = tv("g")
  let a = tv("a")
  let b = tv("b")
  let c = tv("c")
  let d = tv("d")

  // 左结合二元调用、可变参数与序列构造应归一化为同一扁平 Spine
  let curried = app(app(app(f, a), b), c)
  let varargs = app_spine(f, [a, b, c])
  assert_true(varargs == curried)

  match curried {
    App(func, spine, _, _) => {
      assert_true(physical_equal(f, func))
      assert_true(spine == [a, b, c])
    }
    _ => abort("expected App")
  }

  // 对已有 App 继续应用多参或序列时应追加到原 Spine，而参数位置的 App 保持独立
  assert_true(
    app_spine(f, [a, b, c, d]) == app_spine(app(app(f, a), b), [c, d]),
  )
  assert_true(
    app_spine(f, [a, b, c, d]) == app_spine(app(app(f, a), b), [c, d]),
  )

  let nestedArg = app_spine(g, [b, c])
  match app_spine(f, [a, nestedArg, d]) {
    App(_, spine, _, _) => assert_true(spine == [a, nestedArg, d])
    _ => abort("expected App")
  }

  // 空参数序列应退化为恒等操作
  assert_true(physical_equal(f, app_spine(f, [])))
  assert_true(curried == app_spine(curried, []))
}

///|
test "core term is locally closed" {
  // K combinator: λx₁ yₒ. x₁
  let k = tl("x", tl("y", tvd(1)))
  // λyₒ. 𝔻₁
  let k1 = tl("y", tvd(1))

  assert_true(is_locally_closed(k))
  assert_true(!is_locally_closed(k1))

  // Y combinator: λf₁ xₒ. f₁ (xₒ xₒ)
  let y = tl("f", tl("x", app(tvd(1), app(tvd(0), tvd(0)))))
  assert_true(is_locally_closed(y))

  // 多参 Spine 中任意位置出现越界绑定变量均应检出
  let closedSpine = tl(
    "x",
    tl("y", app_spine(tvd(1), [univ_nil, tvd(0), app(tvd(1), tvd(0))])),
  )
  let openMiddleArg = tl("x", tl("y", app_spine(tvd(1), [tvd(2), tvd(0)])))
  let openLastArg = tl("x", tl("y", app_spine(tvd(1), [univ_nil, tvd(2)])))
  assert_true(is_locally_closed(closedSpine))
  assert_true(!is_locally_closed(openMiddleArg))
  assert_true(!is_locally_closed(openLastArg))
}

///|
test "core term loose bound" {
  let f = tv("f")

  // 闭合体穿过一层或多层绑定子时下界必须截断在 0，不能下溢为负数
  let constLam1 = tl("x", univ_nil)
  let constLam2 = tl("x", tl("y", f))
  let nonDepPi = tp(constLam1, tp(univ_nil, f))
  assert_true(constLam1.loose_bound() == 0)
  assert_true(constLam2.loose_bound() == 0)
  assert_true(nonDepPi.loose_bound() == 0)

  // 悬空变量逐层被外层 λ 捕获：4 → 3 → 2 → 1 → 0 → 0
  let mut t = tvd(3)
  assert_true(t.loose_bound() == 4)
  t = tl("z", t)
  assert_true(t.loose_bound() == 3)
  t = tl("y", t)
  assert_true(t.loose_bound() == 2)
  t = tl("x", t)
  assert_true(t.loose_bound() == 1)
  assert_true(!is_locally_closed(t))
  t = tl("w", t)
  assert_true(t.loose_bound() == 0)
  assert_true(is_locally_closed(t))
  t = tl("v", t)
  assert_true(t.loose_bound() == 0)

  // Pi 仅在余定义域绑定：定义域索引不减，余定义域索引减 1
  assert_true(tpn(tvd(0), univ_nil, "x").loose_bound() == 1)
  assert_true(tpn(univ_nil, tvd(0), "x").loose_bound() == 0)
  assert_true(tpn(tvd(1), tvd(3), "x").loose_bound() == 3)
  assert_true(tpn(tvd(3), tvd(1), "x").loose_bound() == 4)

  // App（二元追加与序列拼接）及 Ann 取各子项悬空上界的最大值
  let openHeadCurried = app(app(tvd(2), univ_nil), f)
  let openTailCurried = app(app(f, univ_nil), tvd(2))
  let appendedSeq = app_spine(app(tvd(1), univ_nil), [f, tvd(3), tvd(0)])
  assert_true(openHeadCurried.loose_bound() == 3)
  assert_true(openTailCurried.loose_bound() == 3)
  assert_true(appendedSeq.loose_bound() == 4)
  assert_true(ta(tl("z", tvd(0)), tvd(1)).loose_bound() == 2)
  assert_true(ta(tvd(2), tpn(univ_nil, tvd(0), "z")).loose_bound() == 3)
}

///|
test "core term has meta" {
  let f = tv("f")
  let x = tv("x")
  let m = tmeta("m")

  assert_true(m.has_meta())
  assert_true(!univ_nil.has_meta())
  assert_true(!f.has_meta())
  assert_true(!tvd(0).has_meta())

  // 元变量出现在任一子项中都应向上传播
  assert_true(tl("y", m).has_meta())
  assert_true(tp(m, univ_nil).has_meta())
  assert_true(tpn(univ_nil, m, "y").has_meta())
  assert_true(ta(m, univ_nil).has_meta())
  assert_true(ta(x, m).has_meta())
  assert_true(!ta(tl("y", tvd(0)), tp(univ_nil, univ_nil)).has_meta())

  // 二元追加、可变参数与序列拼接均合并首项与全部实参的标志
  assert_true(app(m, x).has_meta())
  assert_true(app(app(m, x), x).has_meta())
  assert_true(app(app(f, x), m).has_meta())
  assert_true(app(app(f, m), x).has_meta())
  assert_true(app_spine(f, [x, x, m]).has_meta())
  assert_true(app_spine(app(f, m), [x, x]).has_meta())
  assert_true(app_spine(app(f, x), [x, m]).has_meta())
  assert_true(!app_spine(app(f, x), [x, f]).has_meta())
  assert_true(!app_spine(f, [x, app(f, x)]).has_meta())
  assert_true(app_spine(f, [x, app(f, m)]).has_meta())

  // 深层嵌套中仅叶节点含元变量
  let mut deep = m
  let mut deepClean = x
  for i = 0; i < 4096; i = i + 1 {
    deep = tl("z", app(f, deep))
    deepClean = tl("z", app(f, deepClean))
  }
  assert_true(deep.has_meta())
  assert_true(!deepClean.has_meta())

  // 代换经工厂方法重建节点，标志随之更新
  let body = app(f, tvd(0))
  assert_true(!body.has_meta())
  assert_true(inst(body, m).has_meta())
  assert_true(naive_inst(body, m).has_meta())
  assert_true(!inst(body, x).has_meta())

  // 结构相同但一侧含元变量时不相等
  assert_true(tl("y", app(f, x)) != tl("y", app(f, m)))
  assert_true(tl("y", app(f, m)) == tl("y", app(f, m)))
}

///|
test "core term pi binds only in codomain" {
  // ∀xₒ : Type, xₒ
  assert_true(is_locally_closed(tpn(univ_nil, tvd(0), "x")))
  // ∀xₒ : xₒ, Type
  assert_true(!is_locally_closed(tpn(tvd(0), univ_nil, "x")))
  // ∀xₒ : Type, 𝔻₁
  assert_true(!is_locally_closed(tpn(univ_nil, tvd(1), "x")))
}

///|
test "core term to string" {
  assert_true(to_string(univ_nil) == "Type")
  assert_true(to_string(tv("x")) == "x")
  assert_true(to_string(tvd(0)) == "\u{1D43B}\u{2080}")

  // K combinator: λx. λy. x
  assert_true(to_string(tl("x", tl("y", tvd(1)))) == "λx. λy. x")

  // Application associativity & parentheses
  let f = tv("f")
  let x = tv("x")
  let y = tv("y")
  assert_true(to_string(app(app(f, x), y)) == "f x y")
  assert_true(to_string(app(f, app(x, y))) == "f (x y)")
  assert_true(to_string(app(tl("x", tvd(0)), y)) == "(λx. x) y")

  // 首项带括号且多元 Spine 混合原子项、App、Lam、Pi、Ann（含末尾参数闭括号收尾）
  let mixedSpine = app_spine(tl("x", tvd(0)), [
    app(f, x),
    y,
    tl("z", tvd(0)),
    tp(univ_nil, univ_nil),
    ta(x, univ_nil),
  ])
  assert_true(
    to_string(mixedSpine) ==
    "(λx. x) (f x) y (λz. z) (Type → Type) (x : Type)",
  )

  // Pi types (non-dependent and dependent)
  assert_true(to_string(tp(univ_nil, univ_nil)) == "Type → Type")
  assert_true(
    to_string(tp(univ_nil, tp(univ_nil, univ_nil))) == "Type → Type → Type",
  )
  assert_true(
    to_string(tp(tp(univ_nil, univ_nil), univ_nil)) ==
    "(Type → Type) → Type",
  )
  assert_true(to_string(tpn(univ_nil, tvd(0), "x")) == "(x : Type) → x")

  // Annotation (top-level & as App head)
  let identity = ta(tl("z", tvd(0)), tp(univ_nil, univ_nil))
  assert_true(to_string(identity) == "(λz. z) : Type → Type")
  assert_true(
    to_string(tl("y", app(identity, tvd(0)))) ==
    "λy. ((λz. z) : Type → Type) y",
  )
}

///|
test "core term to string deep nesting and fuel" {
  // 超过默认 fuel 的深层 λ 链不会栈溢出，且在 DEFAULT_TO_STRING_FUEL 层后截断为 …
  let mut deepLam = tvd(0)
  let depth = 1000
  for i = 0; i < depth; i = i + 1 {
    deepLam = tl("x", deepLam)
  }
  let prefix = "λx. ".repeat(256)
  assert_true(to_string(deepLam) == prefix + "…")

  // 显式调用传入更大 fuel 时可完整展开
  assert_true(
    to_string_with_fuel(deepLam, depth) == "λx. ".repeat(depth) + "x",
  )

  // 深层右嵌套应用截断时外层括号仍严格配对闭合，超长水平 Spine 不消耗纵向 fuel
  let f = tv("f")
  let x = tv("x")
  let appDepth = 1000
  let mut rightNested = x
  for i = 0; i < appDepth; i = i + 1 {
    rightNested = app(f, rightNested)
  }
  assert_true(
    to_string(rightNested) == "f (".repeat(256) + "…" + ")".repeat(256),
  )

  let wideSpine : Array[CoreTerm] = Array::new(capacity=appDepth)
  for i = 0; i < appDepth; i = i + 1 {
    wideSpine.push(x)
  }
  let wideStr = to_string(app_spine(f, wideSpine))
  assert_true(wideStr.length() == 1 + appDepth * 2)

  // 叶子节点在 fuel 归零时仍正常输出，且左分支截断不影响后续兄弟分支的绑定名栈
  let scoped = tl("outer", app(tl("inner1", tl("inner2", tvd(0))), tvd(0)))
  assert_true(
    to_string_with_fuel(scoped, 3) == "λouter. (λinner1. …) outer",
  )
}

///|
test "core term equals and hash deep and structural" {
  let loc1 = @source.point("a.ty", 1, 1, 1)
  let loc2 = @source.point("b.ty", 9, 1, 9)
  let fName = make_free("f")
  let xName = make_free("x")
  let f = Var(Free(fName), loc1)
  let g = Var(Free(make_free("g")), loc2)
  let x = Var(Free(xName), loc1)

  // 不同 SourceLoc 的同构项相等且 hashCode 一致；嵌套分组不同或绑定名不同则不等
  let termLoc1 = pi(
    ann(app_spine(f, [g, x]), univ(loc1), loc1),
    Var(Bound(0), loc1),
    Some("p"),
    loc1,
  )
  let termLoc2 = pi(
    ann(app(app(f, g), x), univ(loc2), loc2),
    Var(Bound(0), loc2),
    Some("p"),
    loc2,
  )
  assert_true(termLoc1 == termLoc2)
  assert_true(hash_of(termLoc1) == hash_of(termLoc2))

  assert_true(app_spine(f, [g, x]) != app(f, app(g, x)))
  assert_true(hash_of(app_spine(f, [g, x])) != hash_of(app(f, app(g, x))))
  assert_true(tl("x", tvd(0)) != tl("y", tvd(0)))
  assert_true(tpn(univ_nil, univ_nil, "x") != tp(univ_nil, univ_nil))

  // 超深层 λ 链与右嵌套 App 的 equals / hashCode 不栈溢出，且能检出最内层叶子差异
  let depth = 5000
  let mut deepLam1 = f
  let mut deepLam2 = Var(Free(fName), loc2)
  let mut deepLamDiffLeaf = g
  let mut deepApp1 = x
  let mut deepApp2 = Var(Free(xName), loc2)
  let mut deepAppDiffLeaf = g
  for i = 0; i < depth; i = i + 1 {
    deepLam1 = tl("v", deepLam1)
    deepLam2 = tl("v", deepLam2)
    deepLamDiffLeaf = tl("v", deepLamDiffLeaf)
    deepApp1 = app(f, deepApp1)
    deepApp2 = app(f, deepApp2)
    deepAppDiffLeaf = app(f, deepAppDiffLeaf)
  }

  assert_true(deepLam1 == deepLam2)
  assert_true(hash_of(deepLam1) == hash_of(deepLam2))
  assert_true(deepLam1 != deepLamDiffLeaf)

  assert_true(deepApp1 == deepApp2)
  assert_true(hash_of(deepApp1) == hash_of(deepApp2))
  assert_true(deepApp1 != deepAppDiffLeaf)

  let mut set : @hashset.HashSet[CoreTerm] = @hashset.HashSet::empty()
  set = set.insert(deepLam1)
  set = set.insert(deepApp1)
  assert_true(set.contains(deepLam2))
  assert_true(set.contains(deepApp2))
  assert_true(!set.contains(deepLamDiffLeaf))
}

///|
test "core term equality preserves meta identity across wrappers" {
  let data = new_meta_data("m", 0, @source.nil_sentinel())
  let first = meta_of(data)
  let second = meta_of(data)
  let distinct = meta("m", 0, @source.nil_sentinel())
  assert_true(first == second)
  assert_true(hash_of(first) == hash_of(second))
  assert_true(first != distinct)
  assert_true(app(univ_nil, first) == app(univ_nil, second))
  assert_true(app(univ_nil, first) != app(univ_nil, distinct))
}

///|
test "core term app spine is independent of the input array" {
  let f = tv("f")
  let args = [tvd(0), univ_nil]
  let term = app_spine(f, args)
  args[0] = univ_nil
  args[1] = tmeta("m")
  args.clear()

  assert_true(spine_of(term) == [tvd(0), univ_nil])
  assert_true(!is_locally_closed(term))
  assert_eq(term.loose_bound(), 1)
  assert_true(!term.has_meta())
  assert_true(inst(term, univ_nil) == app_spine(f, [univ_nil, univ_nil]))
}
