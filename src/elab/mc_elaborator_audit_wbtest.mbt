///|
/// MCElaborator 静态审计的定向复现。对应 Java 版 `MCElaboratorAuditTest`：
/// 缺陷用例断言当前观察到的行为，防止回归时悄悄改变语义。

///|
test "audit valued lambda inlining produces uninferable meta type" {
  let global = @core.make_context_default()
  let elab = make_mc_elaborator_default()
  let mctx = make_meta_context()
  let family = @core.make_free("F")
  let family_type = tp(@core.univ_nil, @core.univ_nil)
  let family_value = tl("A", tvd(0))
  let lctx = global.enter("valued-family")
  ignore(lctx.bind(family, family_type, Some(family_value)))
  let scope = elab.global_scope().enter("valued-family")
  ignore(scope.put_nil("F", family))
  let target_type = tapp(vf(family), @core.univ_nil)

  // 输入的带值局部绑定及目标类型均通过内核检查。
  @core.naive_check(lctx, mctx, family_value, family_type)
  @core.naive_check(lctx, mctx, target_type, @core.univ_nil)
  let hole = elab.check(lctx, mctx, scope, test_parse_expr("_"), target_type)
  let meta = match hole {
    @core.CoreTerm::Meta(m) => m
    _ => abort("带值局部绑定的 Hole 应繁饰为裸元变量")
  }
  let lifted_type = mctx.expect_solve(meta).ty()
  assert_true(@core.is_locally_closed(lifted_type))
  assert_true(lifted_type == tapp(family_value, @core.univ_nil))

  // 内联后首项变为裸 λ，闭合的元变量类型却不再能被双向内核检查。
  let verify_ctx = global.enter("verify")
  let failed = try {
    @core.naive_check(verify_ctx, mctx, lifted_type, @core.univ_nil)
    None
  } catch {
    e => Some(e)
  }
  match failed {
    Some(e) =>
      assert_true(
        @exc.format_type(e).contains("不能推断无注解函数的类型"),
      )
    None => abort("内联后的元变量类型应无法被朴素内核检查")
  }
}

///|
test "audit meta hidden in local value is rejected instead of collected" {
  let global = @core.make_context_default()
  let elab = make_mc_elaborator_default()
  let mctx = make_meta_context()
  let unknown_type = mctx.fresh_meta_named("T", @core.univ_nil)
  let alias = @core.make_free("T")
  let x = @core.make_free("x")
  let unknown_term = @core.meta_of(unknown_type.meta())
  let lctx = global.enter("hidden-meta")
  ignore(lctx.bind(alias, @core.univ_nil, Some(unknown_term)))
  ignore(lctx.bind_type(x, vf(alias)))
  let scope = elab.global_scope().enter("hidden-meta")
  ignore(scope.put_nil("T", alias))
  ignore(scope.put_nil("x", x))

  @core.naive_check(lctx, mctx, unknown_term, @core.univ_nil)
  let whnf_alias = @core.naive_whnf(lctx, mctx, vf(alias))
  assert_true(physical_equal(unknown_term, whnf_alias))
  // 合法约束应为 ?T = Type；当前 hasMeta() 仅检查 Var(T) 的语法结构。
  let err = try {
    ignore(elab.check(lctx, mctx, scope, test_parse_expr("x"), @core.univ_nil))
    None
  } catch {
    e => Some(e)
  }
  assert_true(err is Some(_))
  assert_true(mctx.constraints().is_empty())
  mctx.solve(unknown_type.meta(), @core.univ_nil)
  @core.naive_check(lctx, mctx, vf(x), @core.univ_nil)
}

///|
test "audit split constraint retains exactly the checked prefix" {
  let global = @core.make_context_default()
  let elab = make_mc_elaborator_default()
  let mctx = make_meta_context()
  let cod = mctx.fresh_meta_named("cod", tp(@core.univ_nil, @core.univ_nil))
  let expected = tpn(
    @core.univ_nil,
    tapp(@core.meta_of(cod.meta()), tvd(0)),
    "A",
  )
  let lctx = global.enter("split")
  let term = elab.check(
    lctx,
    mctx,
    elab.global_scope().enter("split"),
    test_parse_expr("fun (A) (x : A) => x"),
    expected,
  )

  assert_true(@core.is_locally_closed(term))
  assert_true(lctx.local_names() == no_local_names())
  assert_true(mctx.constraints().length() == 1)
  let eq = mctx.constraints()[0]
  assert_true(eq.ctx().local_names().length() == 1)
  let a_var = match eq.lhs() {
    @core.CoreTerm::App(_, spine, _, _) =>
      if spine.is_empty() {
        abort("约束左侧应为元变量应用")
      } else {
        spine[0]
      }
    _ => abort("约束左侧应为应用")
  }
  assert_true(!(eq.ctx().lookup_local(free_of(a_var)) is None))
  assert_true(
    @core.naive_def_eq(eq.ctx(), mctx, tpn(a_var, a_var, "x"), eq.rhs()),
  )
  // 即使退出 checkFun，约束快照中的 A 仍有效，且两侧本身均具有 Type 类型。
  @core.naive_check(eq.ctx().fork(), mctx, eq.lhs(), @core.univ_nil)
  @core.naive_check(eq.ctx().fork(), mctx, eq.rhs(), @core.univ_nil)
}
