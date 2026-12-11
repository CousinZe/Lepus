///|
/// 元变量上下文测试。对应 Java 版 `MetaContextTest`。

///|
test "meta context source name derivation global ordering and loc separation" {
  let def = test_parse_command_in(
    "Definition f {A B} (_ x) : Type := Type.", "def.ty",
  )
  let fun = test_parse_expr_in("fun (a) (_ b) => a", "fun.ty")
  let pi = test_parse_expr_in("forall u _ w, type", "pi.ty")
  let hole = test_parse_expr_in("_", "hole.ty")

  let call_site = @source.point("call.ty", 42, 5, 120)
  let mctx = make_meta_context()

  // 跨多个 ParamGroup 展平索引、匿名 "_" 归一化为空串，以及按提示名分别单调递增下标
  let s0 = mctx.fresh_meta_source(
    DefParamType(def, 0),
    call_site,
    @core.univ_nil,
  )
  let s1 = mctx.fresh_meta_source(
    DefParamType(def, 1),
    call_site,
    @core.univ_nil,
  )
  let s2 = mctx.fresh_meta_source(
    DefParamType(def, 2),
    call_site,
    @core.univ_nil,
  )
  let s3 = mctx.fresh_meta_source(
    DefParamType(def, 3),
    call_site,
    @core.univ_nil,
  )
  let s4 = mctx.fresh_meta_at(FunParamType(fun, 0), @core.univ_nil)
  let s5 = mctx.fresh_meta_at(FunParamType(fun, 1), @core.univ_nil)
  let s6 = mctx.fresh_meta_at(FunParamType(fun, 2), @core.univ_nil)
  let s7 = mctx.fresh_meta_at(PiParamType(pi, 0), @core.univ_nil)
  let s8 = mctx.fresh_meta_at(PiParamType(pi, 1), @core.univ_nil)
  let s9 = mctx.fresh_meta_at(PiParamType(pi, 2), @core.univ_nil)
  let s10 = mctx.fresh_meta_source(Hole(hole), call_site, @core.univ_nil)
  let s11 = mctx.fresh_meta_source(HoleType(hole), call_site, @core.univ_nil)
  let s12 = mctx.fresh_meta("explicit", Hole(hole), call_site, @core.univ_nil)
  let s13 = mctx.fresh_meta("A", Hole(hole), call_site, @core.univ_nil)

  let expected_order = [
    s0, s1, s2, s3, s4, s5, s6, s7, s8, s9, s10, s11, s12, s13,
  ]
  assert_eq(expected_order.length(), mctx.solves().length())
  for i in 0..<expected_order.length() {
    assert_true(physical_equal(expected_order[i], mctx.solves()[i]))
  }

  let actual_rendered : Array[String] = []
  for s in mctx.solves() {
    actual_rendered.push(s.meta().to_string())
  }
  assert_eq(
    [
      "?A₀", "?B₀", "?₀", "?x₀", "?a₀", "?₁", "?b₀", "?u₀", "?₂",
      "?w₀", "?₃", "?t_hole₀", "?explicit₀", "?A₁",
    ],
    actual_rendered,
  )

  // CoreTerm.Meta 自身携带实例化位置 instLoc，而语法声明处位置保留在 source.loc()
  assert_true(physical_equal(call_site, s0.meta().loc()))
  assert_true(physical_equal(call_site, s0.inst_loc()))
  assert_eq("def.ty", s0.source().loc().file())
  assert_true(call_site.file() != s0.source().loc().file())

  // PiParamType.loc() 精确到具体参数 token 而非整个 ParamGroup
  assert_true(s7.source().loc().column() != s9.source().loc().column())
}

///|
test "meta context solve lifecycle and type checker reduction integration" {
  let nat = @core.make_free("Nat")
  let zero = @core.make_free("zero")
  let succ = @core.make_free("succ")
  let global = @core.make_context_default()
  ignore(global.bind(nat, @core.univ_nil, None))
  ignore(global.bind(zero, vf(nat), None))
  ignore(global.bind(succ, tp(vf(nat), vf(nat)), None))

  let a_free = @core.make_free("A")
  let x_free = @core.make_free("x")
  let lctx = global.enter("elab")
  ignore(lctx.bind_type(a_free, @core.univ_nil))
  ignore(lctx.bind_type(x_free, vf(a_free)))

  let mctx = make_meta_context()
  let other_mctx = make_meta_context()

  // ?id : (A : Type) → A → A
  let poly_id_type = tpn(@core.univ_nil, tpn(tvd(0), tvd(1), "x"), "A")
  let id_solve = mctx.fresh_meta_named("id", poly_id_type)
  let id_meta = id_solve.meta()

  // ?op : Type → Nat → Nat（后续测试解的 λ 层数少于应用 spine 长度的过饱和规约）
  let op_type = tpn(@core.univ_nil, tp(vf(nat), vf(nat)), "T")
  let op_solve = mctx.fresh_meta_named("op", op_type)
  let op_meta = op_solve.meta()

  // 跨上下文隔离：未在该 MetaContext 注册的元变量不可串表命中
  assert_true(other_mctx.lookup_meta(id_meta) is None)
  assert_true(other_mctx.lookup_solve(id_meta) is None)

  let applied_local = tspine(@core.meta_of(id_meta), [vf(a_free), vf(x_free)])
  let applied_global = tspine(@core.meta_of(id_meta), [vf(nat), vf(zero)])
  let over_saturated = tspine(@core.meta_of(op_meta), [vf(nat), vf(zero)])

  // 求解前：whnf 停在未解元变量首项，infer 能沿闭合 Π 类型正常实例化，defEq 仅同余相等
  let unsolved_entry = @core.expect_meta(mctx, id_meta)
  assert_true(unsolved_entry.value() is None)
  assert_true(
    physical_equal(applied_local, @core.ic_whnf(lctx, mctx, applied_local)),
  )
  assert_true(@core.naive_whnf(lctx, mctx, applied_local) == applied_local)
  assert_true(@core.naive_infer(lctx, mctx, applied_local) == vf(a_free))
  @core.naive_check(lctx, mctx, applied_local, vf(a_free))

  let same_applied_local = tspine(@core.meta_of(id_meta), [
    vf(a_free),
    vf(x_free),
  ])
  assert_true(@core.ic_def_eq(lctx, mctx, applied_local, same_applied_local))
  assert_true(@core.naive_def_eq(lctx, mctx, applied_local, same_applied_local))
  assert_true(!@core.ic_def_eq(lctx, mctx, applied_local, vf(x_free)))
  assert_true(!@core.naive_def_eq(lctx, mctx, applied_local, vf(x_free)))

  // 写入闭合解后：MetaEntry 同步更新，whnf / defEq 自动穿透展开并处理恰好饱和与过饱和应用
  let id_sol = tl("A", tl("x", tvd(0)))
  let op_sol = tl("T", vf(succ))
  mctx.solve(id_meta, id_sol)
  mctx.solve(op_meta, op_sol)

  assert_true(physical_equal(id_sol, id_solve.solution().unwrap()))
  match @core.expect_meta(mctx, id_meta).value() {
    Some(v) => assert_true(physical_equal(id_sol, v))
    None => abort("已求解元变量应有值")
  }

  assert_true(@core.ic_whnf(lctx, mctx, applied_local) == vf(x_free))
  assert_true(@core.naive_whnf(lctx, mctx, applied_local) == vf(x_free))
  assert_true(@core.ic_def_eq(lctx, mctx, applied_local, vf(x_free)))
  assert_true(@core.naive_def_eq(lctx, mctx, applied_local, vf(x_free)))
  let global_only = global.enter("global-only")
  assert_true(@core.ic_def_eq(global_only, mctx, applied_global, vf(zero)))
  assert_true(@core.naive_def_eq(global_only, mctx, applied_global, vf(zero)))

  let expected_succ_zero = tapp(vf(succ), vf(zero))
  let whnf_ic = @core.ic_whnf(global_only, mctx, over_saturated)
  assert_true(whnf_ic == expected_succ_zero)
  let whnf_naive = @core.naive_whnf(global_only, mctx, over_saturated)
  assert_true(whnf_naive == expected_succ_zero)
  assert_true(
    @core.ic_def_eq(global_only, mctx, over_saturated, expected_succ_zero),
  )
  assert_true(
    @core.naive_def_eq(global_only, mctx, over_saturated, expected_succ_zero),
  )

  // 已求解的元变量保持原解
  match id_solve.solution() {
    Some(v) => assert_true(physical_equal(id_sol, v))
    None => abort("id 应已求解")
  }
  match @core.expect_meta(mctx, id_meta).value() {
    Some(v) => assert_true(physical_equal(id_sol, v))
    None => abort("id 应已求解")
  }
}

///|
test "meta context snapshots protect unsolved metas and constraints" {
  let mctx = make_meta_context()
  let solve = mctx.fresh_meta_named("m", @core.univ_nil)
  let meta_term = @core.meta_of(solve.meta())
  let loc = @source.nil_sentinel()
  let ctx = @core.make_context_default().enter("snapshot")
  mctx.add_constraint(meta_term, @core.univ_nil, ctx, loc)

  mctx.solves().clear()
  mctx.constraints().clear()

  assert_true(mctx.lookup_solve(solve.meta()) is Some(_))
  assert_eq(mctx.solves().length(), 1)
  assert_true(mctx.has_unsolved())
  assert_eq(mctx.constraints().length(), 1)
  let diagnostic = try {
    check_unsolved_metas(mctx, loc)
    ""
  } catch {
    e => @exc.format_type(e)
  }
  assert_true(diagnostic.contains("存在未解决的元变量"))
  assert_true(diagnostic.contains("?m₀ = Type"))
}
