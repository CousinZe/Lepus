///|
/// 类型检查器测试的共享外壳。对应 Java 版 `InferCheckTestBase`（以抽象方法
/// `inferCheck()` 参数化，`InferCheckTest` 与 `NaiveCheckerTest` 各自提供实现）。
///
/// 依赖 `elab.MetaContext` 的用例（元变量解引用/求解/同余）在 Phase 4 完成前
/// 暂不移植，此处只覆盖 WHNF 与 defEq 的纯核心部分。

///|
struct CheckerOps {
  whnf : (LocalContext, CoreTerm) -> CoreTerm
  def_eq : (LocalContext, CoreTerm, CoreTerm) -> Bool
}

///|
fn infer_check_ops() -> CheckerOps {
  {
    whnf: fn(ctx, t) { ic_whnf(ctx, reject_meta, t) },
    def_eq: fn(ctx, t1, t2) { ic_def_eq(ctx, reject_meta, t1, t2) },
  }
}

///|
fn naive_checker_ops() -> CheckerOps {
  {
    whnf: fn(ctx, t) { naive_whnf(ctx, reject_meta, t) },
    def_eq: fn(ctx, t1, t2) { naive_def_eq(ctx, reject_meta, t1, t2) },
  }
}

///|
fn all_checkers() -> Array[CheckerOps] {
  [infer_check_ops(), naive_checker_ops()]
}

///|
fn empty_local() -> LocalContext {
  make_context_default().enter("")
}

// ─────────────────────────── WHNF ───────────────────────────

///|
fn base_whnf_test1(ops : CheckerOps) -> Unit raise {
  let a = make_free("a")
  let b = make_free("b")
  let k = tl("x", tl("y", tvd(1)))
  let kab = app(app(k, vf(a)), vf(b))
  let r = (ops.whnf)(empty_local(), kab)
  assert_true(r == vf(a))
}

///|
fn base_whnf_test2(ops : CheckerOps) -> Unit raise {
  // Ω combinator: (λx. x x) (λx. x x)
  let o = app(tl("x", app(tvd(0), tvd(0))), tl("x", app(tvd(0), tvd(0))))
  let k = tl("x", tl("y", tvd(1)))
  let kuo = app(app(k, univ_nil), o)
  let r = (ops.whnf)(empty_local(), kuo)
  assert_true(r == univ_nil)
}

///|
fn base_whnf_test3(ops : CheckerOps) -> Unit raise {
  let a = make_free("a")
  let id = tl("x", tvd(0))
  let id_typed = ta(id, tp(univ_nil, univ_nil))
  let r1 = (ops.whnf)(empty_local(), id_typed)
  assert_true(r1 == id)
  let ida = app(id_typed, vf(a))
  let r2 = (ops.whnf)(empty_local(), ida)
  assert_true(r2 == vf(a))
}

///|
fn base_whnf_test4(ops : CheckerOps) -> Unit raise {
  let const_name = make_free("const")
  let id_name = make_free("id")
  let a = make_free("a")
  let k = tl("x", tl("y", tvd(1)))
  let id = tl("x", tvd(0))
  let ctx = make_context_default()
  ignore(ctx.bind(const_name, univ_nil, Some(k)))
  ignore(ctx.bind(id_name, univ_nil, Some(id)))
  let lctx = ctx.enter("")
  let kidaid = app(app(app(vf(const_name), vf(id_name)), vf(a)), vf(id_name))
  let r = (ops.whnf)(lctx, kidaid)
  assert_true(r == id)
}

///|
fn base_whnf_test5(ops : CheckerOps) -> Unit raise {
  let irreducible1 = tl("x", app(tl("y", tvd(0)), tvd(0)))
  let r1 = (ops.whnf)(empty_local(), irreducible1)
  assert_true(r1 == irreducible1)

  let irreducible2 = tpn(app(tl("y", tvd(0)), univ_nil), univ_nil, "x")
  let r2 = (ops.whnf)(empty_local(), irreducible2)
  assert_true(r2 == irreducible2)

  // ∀ (X : Type), X
  let weird_id = tpn(univ_nil, tvd(0), "X")
  let id_name = make_free("id")
  let a = make_free("a")
  let ctx = make_context_default()
  ignore(ctx.bind(id_name, weird_id, None))
  let lctx = ctx.enter("")
  let ida = app(vf(id_name), vf(a))
  let r3 = (ops.whnf)(lctx, ida)
  assert_true(r3 == ida)
}

///|
fn base_whnf_test6(ops : CheckerOps) -> Unit raise {
  // identity: (λx. x)
  let id = tl("x", tvd(0))
  let mut to_be_reduced = id
  for i = 0; i < 4096; i = i + 1 {
    to_be_reduced = app(to_be_reduced, id)
  }
  let r = (ops.whnf)(empty_local(), to_be_reduced)
  assert_true(r == id)
}

///|
fn base_whnf_over_saturated_and_spine_merge(ops : CheckerOps) -> Unit raise {
  let f = make_free("f")
  let fab_name = make_free("fab")
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")

  let ctx = make_context_default()
  ignore(ctx.bind(f, univ_nil, None))
  ignore(ctx.bind(fab_name, univ_nil, Some(app_spine(vf(f), [vf(a), vf(b)]))))
  let lctx = ctx.enter("")

  // 过饱和 β-规约：(λx. λy. f y x) a b c d → f b a c d
  // 验证剩余参数顺序与首项 Spine 拍平
  let swap2 = tl("x", tl("y", app_spine(vf(f), [tvd(0), tvd(1)])))
  let saturated = app_spine(swap2, [vf(a), vf(b), vf(c), vf(d)])
  let r1 = (ops.whnf)(lctx, saturated)
  assert_true(r1 == app_spine(vf(f), [vf(b), vf(a), vf(c), vf(d)]))

  // 上下文偏应用 δ-展开后拼接外层 Spine：fab c d → f a b c d
  let r2 = (ops.whnf)(lctx, app_spine(vf(fab_name), [vf(c), vf(d)]))
  assert_true(r2 == app_spine(vf(f), [vf(a), vf(b), vf(c), vf(d)]))

  // 剥离首项类型注解并保留完整 Spine：(f : Type) a b c → f a b c
  let ann_head = app_spine(ta(vf(f), univ_nil), [vf(a), vf(b), vf(c)])
  let r3 = (ops.whnf)(lctx, ann_head)
  assert_true(r3 == app_spine(vf(f), [vf(a), vf(b), vf(c)]))

  // 未发生规约的多元中立项保持相等
  let neutral = app_spine(vf(f), [vf(a), vf(b), vf(c)])
  let r4 = (ops.whnf)(lctx, neutral)
  assert_true(r4 == neutral)
}

///|
test "whnf test 1" {
  for ops in all_checkers() {
    base_whnf_test1(ops)
  }
}

///|
test "whnf test 2 omega" {
  for ops in all_checkers() {
    base_whnf_test2(ops)
  }
}

///|
test "whnf test 3 annotation" {
  for ops in all_checkers() {
    base_whnf_test3(ops)
  }
}

///|
test "whnf test 4 context delta" {
  for ops in all_checkers() {
    base_whnf_test4(ops)
  }
}

///|
test "whnf test 5 irreducible" {
  for ops in all_checkers() {
    base_whnf_test5(ops)
  }
}

///|
test "whnf test 6 deep application chain" {
  for ops in all_checkers() {
    base_whnf_test6(ops)
  }
}

///|
test "whnf over saturated and spine merge" {
  for ops in all_checkers() {
    base_whnf_over_saturated_and_spine_merge(ops)
  }
}

// ─────────────────────────── defEq ───────────────────────────

///|
fn base_def_eq_basic_and_identity(ops : CheckerOps) -> Unit raise {
  let ctx = empty_local()
  let a1 = make_free("a")
  let a2 = make_free("a")
  let b = make_free("b")

  assert_true((ops.def_eq)(ctx, univ_nil, univ_nil))
  assert_true((ops.def_eq)(ctx, vf(a1), vf(a1)))
  // Name.Free 使用对象身份
  assert_true(!(ops.def_eq)(ctx, vf(a1), vf(a2)))
  assert_true(!(ops.def_eq)(ctx, vf(a1), vf(b)))

  // 同一项引用
  let complex = tpn(univ_nil, app(vf(a1), tvd(0)), "x")
  assert_true((ops.def_eq)(ctx, complex, complex))

  // 构造子不匹配
  assert_true(!(ops.def_eq)(ctx, univ_nil, vf(a1)))
  assert_true(!(ops.def_eq)(ctx, tl("x", tvd(0)), univ_nil))
  assert_true(!(ops.def_eq)(ctx, tp(univ_nil, univ_nil), tl("x", univ_nil)))
  assert_true(!(ops.def_eq)(ctx, vf(a1), app(vf(a1), vf(b))))
}

///|
fn base_def_eq_alpha_equivalence(ops : CheckerOps) -> Unit raise {
  let ctx = empty_local()
  let x = make_free("x")

  // λx. x ≡ λy. y
  assert_true((ops.def_eq)(ctx, tl("x", tvd(0)), tl("y", tvd(0))))

  // K = λx. λy. x  vs  K* = λx. λy. y
  let k1 = tl("x", tl("y", tvd(1)))
  let k2 = tl("a", tl("b", tvd(1)))
  let k_star = tl("x", tl("y", tvd(0)))
  assert_true((ops.def_eq)(ctx, k1, k2))
  assert_true(!(ops.def_eq)(ctx, k1, k_star))

  // 同名绑定子遮蔽不得捕获
  let shadow1 = tl("x", tl("x", tvd(1)))
  let shadow2 = tl("a", tl("b", tvd(1)))
  let shadow_inner = tl("a", tl("b", tvd(0)))
  assert_true((ops.def_eq)(ctx, shadow1, shadow2))
  assert_true(!(ops.def_eq)(ctx, shadow1, shadow_inner))

  // 打开名为 "x" 的绑定子不得与既有的同名自由变量相撞
  assert_true(!(ops.def_eq)(ctx, tl("x", tvd(0)), tl("y", vf(x))))
}

///|
fn base_def_eq_pi_types(ops : CheckerOps) -> Unit raise {
  let ctx = empty_local()
  let a = make_free("a")
  let b = make_free("b")

  // 非依值 Pi：无名形参与具名形参
  assert_true(
    (ops.def_eq)(ctx, tp(univ_nil, univ_nil), tpn(univ_nil, univ_nil, "x")),
  )
  assert_true(
    (ops.def_eq)(ctx, tpn(univ_nil, univ_nil, "x"), tp(univ_nil, univ_nil)),
  )

  // 依值 Pi 的 α-等价：(x : Type) → x ≡ (y : Type) → y
  assert_true(
    (ops.def_eq)(ctx, tpn(univ_nil, tvd(0), "x"), tpn(univ_nil, tvd(0), "y")),
  )

  // 依值与非依值
  assert_true(
    !(ops.def_eq)(ctx, tpn(univ_nil, tvd(0), "x"), tp(univ_nil, univ_nil)),
  )

  // 定义域或余定义域不匹配
  assert_true(!(ops.def_eq)(ctx, tp(vf(a), univ_nil), tp(vf(b), univ_nil)))
  assert_true(!(ops.def_eq)(ctx, tp(univ_nil, vf(a)), tp(univ_nil, vf(b))))

  // Pi 定义域与余定义域内规约
  let red_dom = app(tl("t", tvd(0)), univ_nil)
  let red_cod = app(tl("y", tvd(0)), tvd(0))
  assert_true(
    (ops.def_eq)(ctx, tpn(red_dom, red_cod, "a"), tpn(univ_nil, tvd(0), "b")),
  )
}

///|
fn base_def_eq_beta_and_annotation(ops : CheckerOps) -> Unit raise {
  let ctx = empty_local()
  let a = make_free("a")
  let b = make_free("b")

  let id = tl("x", tvd(0))
  let k = tl("x", tl("y", tvd(1)))
  let omega = app(tl("x", app(tvd(0), tvd(0))), tl("x", app(tvd(0), tvd(0))))

  // 顶层 β 与注解剥离
  assert_true((ops.def_eq)(ctx, app(id, vf(a)), vf(a)))
  assert_true((ops.def_eq)(ctx, ta(id, tp(univ_nil, univ_nil)), id))
  assert_true((ops.def_eq)(ctx, ta(vf(a), univ_nil), vf(a)))
  assert_true((ops.def_eq)(ctx, app(app(k, vf(a)), omega), vf(a)))
  assert_true(!(ops.def_eq)(ctx, app(app(k, vf(a)), vf(b)), vf(b)))

  // 绑定子下的 β 规约：S K K ≡ I
  // S = λx. λy. λz. x z (y z)
  let s = tl(
    "x",
    tl("y", tl("z", app(app(tvd(2), tvd(0)), app(tvd(1), tvd(0))))),
  )
  assert_true((ops.def_eq)(ctx, app(app(s, k), k), id))
}

///|
fn base_def_eq_church_numerals(ops : CheckerOps) -> Unit raise {
  let ctx = empty_local()
  let zero = tl("f", tl("x", tvd(0)))
  let one = tl("f", tl("x", app(tvd(1), tvd(0))))
  let three = tl("f", tl("x", app(tvd(1), app(tvd(1), app(tvd(1), tvd(0))))))

  // succ = λn. λf. λx. f (n f x)
  let succ = tl(
    "n",
    tl("f", tl("x", app(tvd(1), app(app(tvd(2), tvd(1)), tvd(0))))),
  )
  // add = λm. λn. λf. λx. m f (n f x)
  let add = tl(
    "m",
    tl(
      "n",
      tl(
        "f",
        tl("x", app(app(tvd(3), tvd(1)), app(app(tvd(2), tvd(1)), tvd(0)))),
      ),
    ),
  )

  let two = app(succ, one)
  assert_true((ops.def_eq)(ctx, app(succ, zero), one))
  assert_true((ops.def_eq)(ctx, app(app(add, one), two), three))
  assert_true(!(ops.def_eq)(ctx, two, three))
}

///|
fn base_def_eq_context_delta_and_neutral_app(ops : CheckerOps) -> Unit raise {
  let id_name = make_free("id")
  let alias_name = make_free("alias")
  let f = make_free("f")
  let a = make_free("a")
  let b = make_free("b")

  let id = tl("x", tvd(0))
  let ctx = make_context_default()
  ignore(ctx.bind(id_name, tp(univ_nil, univ_nil), Some(id)))
  ignore(ctx.bind(alias_name, tp(univ_nil, univ_nil), Some(vf(id_name))))
  ignore(ctx.bind(f, tp(univ_nil, univ_nil), None))
  ignore(ctx.bind(a, univ_nil, None))
  ignore(ctx.bind(b, univ_nil, None))
  let lctx = ctx.enter("")

  // 来自 Context 的 δ-规约
  assert_true((ops.def_eq)(lctx, vf(id_name), tl("y", tvd(0))))
  assert_true((ops.def_eq)(lctx, app(vf(alias_name), vf(a)), vf(a)))

  // 中立应用：实参仍需规约并参与比较
  let lhs = app(vf(f), app(vf(alias_name), vf(a)))
  assert_true((ops.def_eq)(lctx, lhs, app(vf(f), vf(a))))
  assert_true(!(ops.def_eq)(lctx, app(vf(f), vf(a)), app(vf(f), vf(b))))
  let over = app(app(vf(f), vf(a)), vf(b))
  assert_true(!(ops.def_eq)(lctx, app(vf(f), vf(a)), over))
}

///|
fn base_def_eq_multi_arg_spine(ops : CheckerOps) -> Unit raise {
  let f = make_free("f")
  let g = make_free("g")
  let partial_name = make_free("partial")
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")

  let id = tl("x", tvd(0))
  let ctx = make_context_default()
  ignore(ctx.bind(f, univ_nil, None))
  ignore(ctx.bind(g, univ_nil, None))
  let partial_val = tl("x", app_spine(vf(f), [vf(a), tvd(0)]))
  ignore(ctx.bind(partial_name, univ_nil, Some(partial_val)))
  ignore(ctx.bind(a, univ_nil, None))
  ignore(ctx.bind(b, univ_nil, None))
  ignore(ctx.bind(c, univ_nil, None))
  ignore(ctx.bind(d, univ_nil, None))
  let lctx = ctx.enter("")

  // 过饱和偏应用展开后与直接多元中立应用相等：partial b c d ≡ f a b c d
  let lhs = app_spine(vf(partial_name), [vf(b), app(id, vf(c)), vf(d)])
  let rhs = app_spine(vf(f), [app(id, vf(a)), vf(b), vf(c), vf(d)])
  assert_true((ops.def_eq)(lctx, lhs, rhs))

  // 首项不同、首/中/尾槽位实参不同、参数顺序颠倒、Spine 长度不同均应判为不等
  let baseline = app_spine(vf(f), [vf(a), vf(b), vf(c)])
  let other_head = app_spine(vf(g), [vf(a), vf(b), vf(c)])
  assert_true(!(ops.def_eq)(lctx, baseline, other_head))
  let head_slot = app_spine(vf(f), [vf(d), vf(b), vf(c)])
  assert_true(!(ops.def_eq)(lctx, baseline, head_slot))
  let mid_slot = app_spine(vf(f), [vf(a), vf(d), vf(c)])
  assert_true(!(ops.def_eq)(lctx, baseline, mid_slot))
  let tail_slot = app_spine(vf(f), [vf(a), vf(b), vf(d)])
  assert_true(!(ops.def_eq)(lctx, baseline, tail_slot))
  let swapped = app_spine(vf(f), [vf(c), vf(b), vf(a)])
  assert_true(!(ops.def_eq)(lctx, baseline, swapped))
  let shorter = app_spine(vf(f), [vf(a), vf(b)])
  assert_true(!(ops.def_eq)(lctx, baseline, shorter))
  let longer = app_spine(vf(f), [vf(a), vf(b), vf(c), vf(d)])
  assert_true(!(ops.def_eq)(lctx, baseline, longer))
}

///|
test "def eq basic and identity" {
  for ops in all_checkers() {
    base_def_eq_basic_and_identity(ops)
  }
}

///|
test "def eq alpha equivalence" {
  for ops in all_checkers() {
    base_def_eq_alpha_equivalence(ops)
  }
}

///|
test "def eq pi types" {
  for ops in all_checkers() {
    base_def_eq_pi_types(ops)
  }
}

///|
test "def eq beta and annotation reduction" {
  for ops in all_checkers() {
    base_def_eq_beta_and_annotation(ops)
  }
}

///|
test "def eq church numerals" {
  for ops in all_checkers() {
    base_def_eq_church_numerals(ops)
  }
}

///|
test "def eq context delta and neutral app" {
  for ops in all_checkers() {
    base_def_eq_context_delta_and_neutral_app(ops)
  }
}

///|
test "def eq multi arg spine" {
  for ops in all_checkers() {
    base_def_eq_multi_arg_spine(ops)
  }
}

// ───────────────────── InferCheck 专有 ─────────────────────

///|
test "infer check whnf neutral identity" {
  let f = make_free("f")
  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")

  let ctx = make_context_default()
  ignore(ctx.bind(f, univ_nil, None))
  let lctx = ctx.enter("")
  let neutral = app_spine(vf(f), [vf(a), vf(b), vf(c)])
  // 未发生规约的中立项不触发分配，直接原样返回原引用
  assert_true(physical_equal(neutral, ic_whnf(lctx, reject_meta, neutral)))
}

///|
test "infer check deep nesting def eq" {
  let mut t1 = tvd(0)
  let mut t2 = tvd(0)
  for i = 0; i < 2048; i = i + 1 {
    t1 = tl("x", t1)
    t2 = tl("y", t2)
  }
  assert_true(ic_def_eq(empty_local(), reject_meta, t1, t2))
}
