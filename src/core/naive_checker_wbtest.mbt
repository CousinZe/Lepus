///|
/// 朴素类型检查器的双向检查测试。对应 Java 版 `NaiveCheckerTest` 的
/// `BidirectionalTypeCheckTest` 嵌套类。

///|
/// 期望推断抛出 `TypeError`。
fn expect_type_error_infer(ctx : LocalContext, term : CoreTerm) -> Bool {
  try {
    ignore(naive_infer(ctx, reject_meta, term))
    false
  } catch {
    _ => true
  }
}

///|
/// 期望依类型检查抛出 `TypeError`。
fn expect_type_error_check(
  ctx : LocalContext,
  term : CoreTerm,
  ty : CoreTerm,
) -> Bool {
  try {
    naive_check(ctx, reject_meta, term, ty)
    false
  } catch {
    _ => true
  }
}

///|
/// 推断失败时取出错误携带的位置。
fn infer_error_loc(ctx : LocalContext, term : CoreTerm) -> @source.SourceLoc {
  try {
    ignore(naive_infer(ctx, reject_meta, term))
    abort("expected TypeError")
  } catch {
    e => {
      let @exc.TypeError(exc) = e
      exc.loc()
    }
  }
}

///|
test "naive checker univ var ann and pi formation" {
  let nat = make_free("Nat")
  let zero = make_free("zero")
  let alias = make_free("alias")

  let context = make_context_default()
  ignore(context.bind(nat, univ_nil, None))
  ignore(context.bind(zero, vf(nat), None))
  ignore(context.bind(alias, vf(nat), Some(vf(zero))))
  let lctx = context.enter("")

  assert_true(naive_infer_or_abort(lctx, univ_nil) == univ_nil)
  assert_true(naive_infer_or_abort(lctx, vf(zero)) == vf(nat))
  assert_true(naive_infer_or_abort(lctx, vf(alias)) == vf(nat))

  // (A : Type) → A → A ⇒ Type
  let poly_id_type = tpn(univ_nil, tp(tvd(0), tvd(1)), "A")
  assert_true(naive_infer_or_abort(lctx, poly_id_type) == univ_nil)

  // (A : Type) → (P : A → Type) → (x : A) → P x ⇒ Type
  let dep_pi = tpn(
    univ_nil,
    tpn(tp(tvd(0), univ_nil), tpn(tvd(1), app(tvd(1), tvd(0)), "x"), "P"),
    "A",
  )
  assert_true(naive_infer_or_abort(lctx, dep_pi) == univ_nil)

  // (λA. λx. x) : (A : Type) → A → A ⇒ (A : Type) → A → A
  let poly_id_ann = ta(tl("A", tl("x", tvd(0))), poly_id_type)
  assert_true(naive_infer_or_abort(lctx, poly_id_ann) == poly_id_type)
}

///|
test "naive checker dependent lambda and s combinator" {
  let lctx = empty_local()

  // 绑定名与 Π 形参名不同，以及嵌套同名遮蔽时的 α-一致检查
  let poly_id_type = tpn(univ_nil, tpn(tvd(0), tvd(1), "x"), "A")
  naive_check_or_abort(lctx, tl("T", tl("v", tvd(0))), poly_id_type)
  naive_check_or_abort(lctx, tl("x", tl("x", tvd(0))), poly_id_type)

  // 多态 K 组合子：λA. λB. λx. λy. x ⇐ (A : Type) → (B : Type) → A → B → A
  let poly_k_type = tpn(
    univ_nil,
    tpn(univ_nil, tp(tvd(1), tp(tvd(1), tvd(3))), "B"),
    "A",
  )
  let poly_k = tl("A", tl("B", tl("x", tl("y", tvd(1)))))
  naive_check_or_abort(lctx, poly_k, poly_k_type)
  let poly_k_bad = tl("A", tl("B", tl("x", tl("y", tvd(0)))))
  assert_true(expect_type_error_check(lctx, poly_k_bad, poly_k_type))

  // 依值 S 组合子：
  // (A : Type) → (B : A → Type) → (C : (x : A) → B x → Type)
  //   → ((x : A) → (y : B x) → C x y) → (f : (x : A) → B x) → (x : A) → C x (f x)
  let c_dom = tpn(tvd(1), tp(app(tvd(1), tvd(0)), univ_nil), "x")
  let g_dom = tpn(
    tvd(2),
    tpn(app(tvd(2), tvd(0)), app_spine(tvd(2), [tvd(1), tvd(0)]), "y"),
    "x",
  )
  let f_dom = tpn(tvd(3), app(tvd(3), tvd(0)), "x")
  let s_ret = tpn(tvd(4), app_spine(tvd(3), [tvd(0), app(tvd(1), tvd(0))]), "x")
  let s_f = tpn(f_dom, s_ret, "f")
  let s_g = tp(g_dom, s_f)
  let s_c = tpn(c_dom, s_g, "C")
  let s_b = tpn(tp(tvd(0), univ_nil), s_c, "B")
  let dep_s_type = tpn(univ_nil, s_b, "A")
  assert_true(naive_infer_or_abort(lctx, dep_s_type) == univ_nil)

  let dep_s = tl(
    "A",
    tl(
      "B",
      tl(
        "C",
        tl(
          "g",
          tl("f", tl("x", app_spine(tvd(2), [tvd(0), app(tvd(1), tvd(0))]))),
        ),
      ),
    ),
  )
  naive_check_or_abort(lctx, dep_s, dep_s_type)
}

///|
test "naive checker leibniz equality spine and higher order" {
  let eq_name = make_free("Eq")
  let refl_name = make_free("refl")
  let nat = make_free("Nat")
  let a = make_free("a")
  let b = make_free("b")

  let context = make_context_default()
  ignore(context.bind(nat, univ_nil, None))
  ignore(context.bind(a, vf(nat), None))
  ignore(context.bind(b, vf(nat), None))
  let lctx = context.enter("")

  // Eq : (A : Type) → A → A → Type
  // Eq := λA. λx. λy. (P : A → Type) → P x → P y
  let eq_type = tpn(univ_nil, tp(tvd(0), tp(tvd(1), univ_nil)), "A")
  let eq_val = tl(
    "A",
    tl(
      "x",
      tl(
        "y",
        tpn(
          tp(tvd(2), univ_nil),
          tp(app(tvd(0), tvd(2)), app(tvd(1), tvd(2))),
          "P",
        ),
      ),
    ),
  )
  naive_check_or_abort(lctx, eq_val, eq_type)
  ignore(context.bind(eq_name, eq_type, Some(eq_val)))

  // refl : (A : Type) → (x : A) → Eq A x x
  // refl := λA. λx. λP. λpx. px（目标类型 Eq A x x 需先经 whnf 展开为 Π）
  let refl_type = tpn(
    univ_nil,
    tpn(tvd(0), app_spine(vf(eq_name), [tvd(1), tvd(0), tvd(0)]), "x"),
    "A",
  )
  let refl_val = tl("A", tl("x", tl("P", tl("px", tvd(0)))))
  naive_check_or_abort(lctx, refl_val, refl_type)
  ignore(context.bind(refl_name, refl_type, Some(refl_val)))

  // 多元依值应用推断：refl Nat a ⇒ Eq Nat a a
  let inferred_refl = naive_infer_or_abort(
    lctx,
    app_spine(vf(refl_name), [vf(nat), vf(a)]),
  )
  let expected_refl = app_spine(vf(eq_name), [vf(nat), vf(a), vf(a)])
  assert_true(naive_def_eq(lctx, reject_meta, expected_refl, inferred_refl))

  // sym : (A : Type) → (x : A) → (y : A) → Eq A x y → Eq A y x
  // sym := λA. λx. λy. λeq. eq (λz. Eq A z x) (refl A x)
  let sym_type = tpn(
    univ_nil,
    tpn(
      tvd(0),
      tpn(
        tvd(1),
        tp(
          app_spine(vf(eq_name), [tvd(2), tvd(1), tvd(0)]),
          app_spine(vf(eq_name), [tvd(3), tvd(1), tvd(2)]),
        ),
        "y",
      ),
      "x",
    ),
    "A",
  )
  let sym_val = tl(
    "A",
    tl(
      "x",
      tl(
        "y",
        tl(
          "eq",
          app_spine(tvd(0), [
            tl("z", app_spine(vf(eq_name), [tvd(4), tvd(0), tvd(3)])),
            app_spine(vf(refl_name), [tvd(3), tvd(2)]),
          ]),
        ),
      ),
    ),
  )
  naive_check_or_abort(lctx, sym_val, sym_type)
}

///|
test "naive checker type level computation and conversion" {
  let nat = make_free("Nat")
  let vec = make_free("Vec")
  let endo = make_free("Endo")
  let f = make_free("f")
  let z = make_free("z")
  let v = make_free("v")

  // Church 数类型 NatC := (X : Type) → (X → X) → X → X
  let nat_c = tpn(univ_nil, tp(tp(tvd(0), tvd(1)), tp(tvd(1), tvd(2))), "X")
  let one = ta(tl("X", tl("s", tl("x", app(tvd(1), tvd(0))))), nat_c)
  let two = ta(
    tl("X", tl("s", tl("x", app(tvd(1), app(tvd(1), tvd(0)))))),
    nat_c,
  )
  let three = ta(
    tl("X", tl("s", tl("x", app(tvd(1), app(tvd(1), app(tvd(1), tvd(0))))))),
    nat_c,
  )

  // add : NatC → NatC → NatC
  let add_body = tl(
    "m",
    tl(
      "n",
      tl(
        "X",
        tl(
          "s",
          tl(
            "x",
            app_spine(tvd(4), [
              tvd(2),
              tvd(1),
              app_spine(tvd(3), [tvd(2), tvd(1), tvd(0)]),
            ]),
          ),
        ),
      ),
    ),
  )
  let add = ta(add_body, tp(nat_c, tp(nat_c, nat_c)))

  // Endo := λT. T → T : Type → Type
  let endo_type = tp(univ_nil, univ_nil)
  let endo_val = tl("T", tp(tvd(0), tvd(1)))

  let context = make_context_default()
  ignore(context.bind(nat, univ_nil, None))
  ignore(context.bind(z, vf(nat), None))
  ignore(context.bind(endo, endo_type, Some(endo_val)))
  ignore(context.bind(f, app(vf(endo), vf(nat)), None))
  ignore(context.bind(vec, tp(univ_nil, tp(nat_c, univ_nil)), None))
  let v_ty = app_spine(vf(vec), [vf(nat), app_spine(add, [one, two])])
  ignore(context.bind(v, v_ty, None))
  let lctx = context.enter("")

  // 首项类型与目标类型为类型级应用 Endo Nat 时，经 whnf 规约为 Nat → Nat
  naive_check_or_abort(lctx, tl("x", tvd(0)), app(vf(endo), vf(nat)))
  assert_true(naive_infer_or_abort(lctx, app(vf(f), vf(z))) == vf(nat))

  // 索引类型 Vec Nat (add 1 2) 与 Vec Nat 3 通过转换规则判等，与 Vec Nat 2 不等
  naive_check_or_abort(lctx, vf(v), app_spine(vf(vec), [vf(nat), three]))
  let bad = app_spine(vf(vec), [vf(nat), two])
  assert_true(expect_type_error_check(lctx, vf(v), bad))
}

///|
test "naive checker type error location and context cleanup" {
  let loc1 = @source.point("test.ty", 1, 12, 5)
  let loc2 = @source.point("test.ty", 1, 20, 9)

  let a1 = make_free("a")
  let a2 = make_free("a")
  let nat = make_free("Nat")

  let context = make_context_default()
  ignore(context.bind(nat, univ_nil, None))
  ignore(context.bind(a1, vf(nat), None))
  let lctx = context.enter("")

  // 同名但不同对象身份的自由变量视为未绑定，且异常携带对应 SourceLoc
  let unbound_loc = infer_error_loc(lctx, var_of(Free(a2), loc1))
  assert_true(physical_equal(loc1, unbound_loc))

  // 无注解 λ 不能直接推断类型
  let unann_loc = infer_error_loc(lctx, lam("x", tvd(0), loc2))
  assert_true(physical_equal(loc2, unann_loc))

  // 对非函数类型的值执行应用（首参及多元 Spine 过饱和）均报错
  let non_fn_app = app(var_of(Free(a1), loc1), vf(a1))
  assert_true(expect_type_error_infer(lctx, non_fn_app))
  let unary_id = ta(tl("x", tvd(0)), tp(vf(nat), vf(nat)))
  assert_true(
    expect_type_error_infer(lctx, app_spine(unary_id, [vf(a1), vf(a1)])),
  )

  // 将 λ 按非函数类型检查，或注解中的类型本身不是 Type 均报错
  assert_true(expect_type_error_check(lctx, lam("x", tvd(0), loc1), vf(nat)))
  assert_true(expect_type_error_infer(lctx, ta(vf(a1), vf(a1))))

  // Pi 余定义域与 Lam 函数体检查中途抛错后，作用域不得残留内部临时绑定
  assert_true(expect_type_error_infer(lctx, tpn(vf(nat), tvd(0), "tmp")))
  let bad_lam = tl("tmp", univ_nil)
  let nat_to_nat = tp(vf(nat), vf(nat))
  assert_true(expect_type_error_check(lctx, bad_lam, nat_to_nat))

  match context.lookup(a1) {
    Some(entry) => assert_true(entry.ty == vf(nat))
    None => abort("a1 应仍绑定在全局语境中")
  }
  assert_true(context.lookup(a2) is None)
  let empty_names : @util.SnocList[FreeName] = @util.nil()
  assert_true(lctx.local_names() == empty_names)
  naive_check_or_abort(lctx, tl("tmp", tvd(0)), nat_to_nat)
}
