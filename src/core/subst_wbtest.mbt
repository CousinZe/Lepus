///|
/// 代换测试。对应 Java 版 `SubstTestBase`（共享用例）、`SubstTest`
/// （多燃料预算与结构共享）与 `NaiveSubstTest`（参照实现）。

///|
/// 一组代换操作的闭包包（Java 版以 `List<? extends ISubst>` 参数化）。
struct SubstOps {
  inst : (CoreTerm, CoreTerm) -> CoreTerm
  inst_n : (CoreTerm, Array[CoreTerm]) -> CoreTerm
  open : (CoreTerm, FreeName) -> CoreTerm
  close : (CoreTerm, FreeName) -> CoreTerm
  subst : (CoreTerm, (CoreTerm, Int32) -> Bool, (CoreTerm, Int32) -> CoreTerm) -> CoreTerm
}

///|
fn fuel_ops(s : Subst) -> SubstOps {
  {
    inst: fn(body, image) { subst_inst(s, body, image) },
    inst_n: fn(body, images) { subst_inst_n(s, body, images) },
    open: fn(body, free) { subst_open(s, body, free) },
    close: fn(body, free) { subst_close(s, body, free) },
    subst: fn(body, pred, gen) { subst_with(s, body, pred, gen) },
  }
}

///|
fn naive_ops() -> SubstOps {
  {
    inst: fn(body, image) { naive_inst(body, image) },
    inst_n: fn(body, images) { naive_inst_n(body, images) },
    open: fn(body, free) { naive_open(body, free) },
    close: fn(body, free) { isubst_close(naive_subst_instance, body, free) },
    subst: fn(body, pred, gen) { naive_subst(body, pred, gen) },
  }
}

///|
/// Java 版 `SubstTest.IMPLS`：燃料 0/1/2/3 与默认预算。
fn fuel_impls() -> Array[SubstOps] {
  [
    fuel_ops(make_subst(0)),
    fuel_ops(make_subst(1)),
    fuel_ops(make_subst(2)),
    fuel_ops(make_subst(3)),
    fuel_ops(the_subst),
  ]
}

///|
/// Java 版 `substImpls()`：燃料版各预算 + 朴素参照实现。
fn all_impls() -> Array[SubstOps] {
  let impls = fuel_impls()
  impls.push(naive_ops())
  impls
}

///|
fn base_instantiate_under_binders_and_ann(ops : SubstOps) -> Unit raise {
  let body = tl("y", app(tvd(1), tvd(0)))
  let identity = ta(tl("z", tvd(0)), tp(univ_nil, univ_nil))
  let expected = tl("y", app(identity, tvd(0)))

  let a = make_free("a")
  // Pi 定义域不增 depth（替换 var(0)），余定义域增 depth（替换 var(1) 而保留 var(0)）
  let piBody = tpn(ta(tvd(0), univ_nil), app(tvd(1), tvd(0)), "x")
  let expectedPi = tpn(ta(vf(a), univ_nil), app(vf(a), tvd(0)), "x")

  let instantiated = (ops.inst)(body, identity)
  assert_true(instantiated == expected)
  assert_true(to_string(instantiated) == "λy. ((λz. z) : Type → Type) y")
  assert_true((ops.inst)(piBody, vf(a)) == expectedPi)
}

///|
fn base_instantiate_n_order_and_under_binder(ops : SubstOps) -> Unit raise {
  let a = make_free("a")
  let b = make_free("b")

  let body = tl("z", app_spine(tvd(3), [tvd(2), tvd(1), tvd(0)]))
  let expected = tl("z", app_spine(tvd(3), [vf(b), vf(a), tvd(0)]))

  assert_true(physical_equal(body, (ops.inst_n)(body, [])))
  let result = (ops.inst_n)(body, [vf(a), vf(b)])
  assert_true(result == expected)
  assert_true(result.loose_bound() == 3)
}

///|
fn base_open_then_close_under_binders(ops : SubstOps) -> Unit raise {
  let x = make_free("x")
  let body = tl("y", tpn(tvd(1), app(tvd(0), tvd(2)), "z"))
  let expectedOpened = tl("y", tpn(vf(x), app(tvd(0), vf(x)), "z"))

  let opened = (ops.open)(body, x)
  assert_true(opened == expectedOpened)
  assert_true((ops.close)(opened, x) == body)
}

///|
fn base_subst_preserves_spine_order_and_flattens_head(
  ops : SubstOps,
) -> Unit raise {
  let f = make_free("f")
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")
  let x = make_free("x")
  let y = make_free("y")

  let multiBinderBody = tl(
    "y",
    tl("z", app_spine(tvd(2), [tvd(1), tvd(0), vf(a)])),
  )
  let partial = app_spine(vf(f), [vf(a), vf(b)])
  let headRedexBody = tl("z", app_spine(tvd(1), [vf(c), tvd(0), vf(d)]))
  let expectedFlattened = tl(
    "z",
    app_spine(vf(f), [vf(a), vf(b), vf(c), tvd(0), vf(d)]),
  )
  let bothPosBody = app_spine(tvd(0), [vf(c), tvd(0)])

  let closedApp = app_spine(vf(f), [vf(a), vf(b)])
  let closedAnn = ta(tl("k", tvd(0)), tp(univ_nil, univ_nil))

  // 多参 Spine 经逐层 open 与 close 后参数顺序必须严格保持
  let openedX = (ops.open)(multiBinderBody, x)
  assert_true(
    openedX == tl("y", tl("z", app_spine(vf(x), [tvd(1), tvd(0), vf(a)]))),
  )
  let openedXBody = match openedX {
    Lam(_, b, _, _, _) => b
    _ => abort("expected Lam")
  }
  let openedXY = (ops.open)(openedXBody, y)
  assert_true(openedXY == tl("z", app_spine(vf(x), [vf(y), tvd(0), vf(a)])))
  assert_true(
    (ops.close)(tl("y", (ops.close)(openedXY, y)), x) == multiBinderBody,
  )

  // 首项绑定变量被实例化为偏应用 App 时拍平到外层 Spine，实参位置保持嵌套 App
  assert_true((ops.inst)(headRedexBody, partial) == expectedFlattened)
  assert_true(
    (ops.inst)(bothPosBody, partial) ==
    app_spine(vf(f), [vf(a), vf(b), vf(c), partial]),
  )

  // 闭合项在代换后语义保持不变
  assert_true(closedApp == (ops.inst)(closedApp, univ_nil))
  assert_true(closedApp == (ops.close)(closedApp, x))
  assert_true(closedAnn == (ops.close)(closedAnn, x))
}

///|
fn base_evaluation_order(ops : SubstOps) -> Unit raise {
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")
  let term = ta(
    tpn(vf(a), tl("x", app_spine(vf(b), [vf(c), tvd(0)])), "y"),
    vf(d),
  )

  let visited : Array[Name] = []
  let result = (ops.subst)(
    term,
    fn(v, _) {
      visited.push(name_of(v))
      false
    },
    fn(v, _) { v },
  )
  assert_true(result == term)
  assert_true(visited == [Free(a), Free(b), Free(c), Bound(0), Free(d)])
}

///|
fn base_loose_bound_after_subst(ops : SubstOps) -> Unit raise {
  let f = make_free("f")
  let x = make_free("x")

  let body1 = tl("y", app(tvd(1), tvd(0)))
  let body2 = tl("y", app_spine(tvd(2), [tvd(1), tvd(0)]))
  let bodyN = app_spine(tvd(2), [tvd(1), tvd(0)])

  let opened1 = (ops.open)(body1, x)
  assert_true(opened1.loose_bound() == 0)
  assert_true((ops.close)(opened1, x).loose_bound() == 1)
  assert_true((ops.inst)(body1, univ_nil).loose_bound() == 0)

  assert_true((ops.open)(body2, x).loose_bound() == 2)
  assert_true(
    (ops.inst_n)(bodyN, [univ_nil, vf(f), univ_nil]).loose_bound() == 0,
  )
}

///|
test "subst base instantiate under binders and ann" {
  for ops in all_impls() {
    base_instantiate_under_binders_and_ann(ops)
  }
}

///|
test "subst base instantiate n order and under binder" {
  for ops in all_impls() {
    base_instantiate_n_order_and_under_binder(ops)
  }
}

///|
test "subst base open then close under binders" {
  for ops in all_impls() {
    base_open_then_close_under_binders(ops)
  }
}

///|
test "subst base preserves spine order and flattens head" {
  for ops in all_impls() {
    base_subst_preserves_spine_order_and_flattens_head(ops)
  }
}

///|
test "subst base evaluation order" {
  for ops in all_impls() {
    base_evaluation_order(ops)
  }
}

///|
test "subst base loose bound after subst" {
  for ops in all_impls() {
    base_loose_bound_after_subst(ops)
  }
}

///|
test "subst structural sharing across budgets" {
  let f = make_free("f")
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")
  let x = make_free("x")

  let closedApp = app_spine(vf(f), [vf(a), vf(b)])
  let closedAnn = ta(tl("k", tvd(0)), tp(univ_nil, univ_nil))
  let sharedSubArg = app(vf(f), vf(c))

  let headOpenApp = app_spine(tvd(0), [vf(a), vf(b)])
  let argOpenApp = app_spine(vf(f), [sharedSubArg, tvd(0), closedAnn])
  let headCloseApp = app_spine(vf(x), [sharedSubArg, closedAnn])
  let argCloseApp = app_spine(vf(f), [sharedSubArg, vf(x), closedAnn])

  for
    s in [make_subst(0), make_subst(1), make_subst(2), make_subst(3), the_subst] {
    // 结构共享检查（同时覆盖启用 looseBound 剪枝的 open 与不剪枝全遍历的 close）：
    // 1. 完全未变返回原节点
    // 2. 仅非 App 首项变化时复用原 spine
    // 3. 部分实参变化时，未变兄弟实参在完整遍历重建后仍保持原引用
    assert_true(physical_equal(closedApp, subst_inst(s, closedApp, univ_nil)))
    assert_true(physical_equal(closedApp, subst_close(s, closedApp, x)))
    assert_true(physical_equal(closedAnn, subst_close(s, closedAnn, x)))
    assert_true(
      physical_equal(
        closedAnn,
        subst_with(s, closedAnn, fn(_, _) { false }, fn(v, _) { v }),
      ),
    )

    let headOpened = subst_open(s, headOpenApp, f)
    assert_true(physical_equal(spine_of(headOpenApp), spine_of(headOpened)))

    let headClosed = subst_close(s, headCloseApp, x)
    assert_true(physical_equal(spine_of(headCloseApp), spine_of(headClosed)))

    let argOpened = subst_open(s, argOpenApp, d)
    let openedSpine = spine_of(argOpened)
    assert_true(physical_equal(sharedSubArg, openedSpine[0]))
    assert_true(openedSpine[1] == vf(d))
    assert_true(physical_equal(closedAnn, openedSpine[2]))

    let argClosed = subst_close(s, argCloseApp, x)
    let closedSpine = spine_of(argClosed)
    assert_true(physical_equal(sharedSubArg, closedSpine[0]))
    assert_true(closedSpine[1] == tvd(0))
    assert_true(physical_equal(closedAnn, closedSpine[2]))
  }
}

///|
test "subst deep nesting recursion to stack handoff" {
  let x = make_free("x")
  let depth = 10000
  let pureStack = make_subst(0)

  // 最内层引用穿过全部 10000 层 λ 的悬空变量 var(depth)，迫使整条链无法被
  // looseBound 剪枝，在 DEFAULT_FUEL 层递归后带着累计 depth 切换到显式栈
  let mut deepOpen = app(tvd(depth), tvd(0))
  for i = 0; i < depth; i = i + 1 {
    deepOpen = tl("v", deepOpen)
  }
  assert_true(deepOpen.loose_bound() == 1)

  let openedHybrid = subst_open(the_subst, deepOpen, x)
  let openedPureStack = subst_open(pureStack, deepOpen, x)
  assert_true(openedHybrid.loose_bound() == 0)
  assert_true(openedPureStack == openedHybrid)
  assert_true(hash_of(openedPureStack) == hash_of(openedHybrid))

  // close 不启用 looseBound 剪枝，同样验证超深层递归切栈与纯显式栈结果一致
  let closedHybrid = subst_close(the_subst, openedHybrid, x)
  let closedPureStack = subst_close(pureStack, openedHybrid, x)
  assert_true(closedHybrid == deepOpen)
  assert_true(closedPureStack == closedHybrid)
  assert_true(hash_of(deepOpen) == hash_of(closedHybrid))
}
