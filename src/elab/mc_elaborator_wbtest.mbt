///|
/// 繁饰器测试。对应 Java 版 `MCElaboratorTest`。
///
/// 后端固定为 `NaiveChecker + NaiveSubst`（Java 版 `InferCheck + Subst` 的用例
/// 在原仓库中已被注释掉）。

///|
/// 朴素内核后端。
fn naive_backend() -> MCElaborator {
  make_mc_elaborator(@core.naive_checker, @core.naive_subst_instance)
}

///|
/// 用独立的朴素内核检查器对繁饰结果做终检，验证所有产物局部闭合、无残留元变量且良型。
fn assert_kernel_well_typed(
  ctx : @core.Context,
  results : Array[ElabResult],
) -> Unit raise {
  let kctx = ctx.enter("kernel-verify")
  for r in results {
    match r {
      ElabResult::Axiom(ax) => {
        assert_true(@core.is_locally_closed(ax.ty()) && !ax.ty().has_meta())
        @core.naive_check(kctx, @core.reject_meta, ax.ty(), @core.univ_nil)
        for v in ax.vars() {
          assert_true(@core.naive_infer(kctx, @core.reject_meta, v) == ax.ty())
        }
      }
      ElabResult::Definition(d) => {
        assert_true(@core.is_locally_closed(d.ty()) && !d.ty().has_meta())
        assert_true(@core.is_locally_closed(d.value()) && !d.value().has_meta())
        @core.naive_check(kctx, @core.reject_meta, d.ty(), @core.univ_nil)
        @core.naive_check(kctx, @core.reject_meta, d.value(), d.ty())
        let inferred = @core.naive_infer(kctx, @core.reject_meta, d.var_term())
        assert_true(inferred == d.ty())
      }
      ElabResult::Check(c) => {
        assert_true(@core.is_locally_closed(c.term()) && !c.term().has_meta())
        assert_true(@core.is_locally_closed(c.ty()) && !c.ty().has_meta())
        @core.naive_check(kctx, @core.reject_meta, c.ty(), @core.univ_nil)
        let kernel_inferred = @core.naive_infer(
          kctx,
          @core.reject_meta,
          c.term(),
        )
        assert_true(
          @core.naive_def_eq(kctx, @core.reject_meta, kernel_inferred, c.ty()),
        )
      }
    }
  }
}

///|
fn run_leibniz_equality_and_dependent_combinators(
  backend : MCElaborator,
) -> Unit raise {
  let program = test_parse_program(
    (
      #|Axiom Nat Bool : Type.
      #|Postulate zero : Nat.
      #|Assumption succ : Nat -> Nat.
      #|
      #|Definition Endo (A : Type) : Type := A -> A.
      #|Definition idEndo (A : Type) : Endo A := fun x => x.
      #|
      #|Definition depS
      #|    (A : Type)
      #|    (B : A -> Type)
      #|    (C : forall (x : A), B x -> Type)
      #|    (g : forall (x : A), forall (y : B x), C x y)
      #|    (f : forall (x : A), B x)
      #|    (x : A)
      #|    : C x (f x) :=
      #|    g x (f x).
      #|
      #|Definition Eq (A : Type) (x y : A) : Type :=
      #|    forall (P : A -> Type), P x -> P y.
      #|
      #|Theorem refl (A : Type) (x : A) : Eq A x x :=
      #|    fun P px => px.
      #|
      #|Theorem sym (A : Type) (x y : A) (h : Eq A x y) : Eq A y x :=
      #|    h (fun z => Eq A z x) (refl A x).
      #|
      #|Theorem trans (A : Type) (x y z : A) (h1 : Eq A x y) (h2 : Eq A y z) : Eq A x z :=
      #|    h2 (fun w => Eq A x w) h1.
      #|
      #|Check idEndo Nat (succ zero).
      #|Check fun (x : Nat) => sym Nat zero x.
    ),
  )

  let ctx = @core.make_context_default()
  let results = backend.elaborate_program(ctx, program)

  assert_true(results.length() == 12)
  assert_kernel_well_typed(ctx, results)

  // 验证 idEndo Nat (succ zero) 可经 δ+β 规约为 succ zero
  let check0 = match results[10] {
    ElabResult::Check(c) => c
    _ => abort("results[10] 应为 Check")
  }
  let nat_free = backend.global_scope().lookup("Nat").unwrap()
  let zero_free = backend.global_scope().lookup("zero").unwrap()
  let succ_free = backend.global_scope().lookup("succ").unwrap()

  assert_true(check0.ty() == vf(nat_free))
  let reduced = @core.naive_whnf(
    ctx.enter("eval"),
    make_meta_context(),
    check0.term(),
  )
  assert_true(reduced == tapp(vf(succ_free), vf(zero_free)))
}

///|
test "elab leibniz equality and dependent combinators program" {
  run_leibniz_equality_and_dependent_combinators(naive_backend())
}

///|
fn run_direct_entry_points_shadowing_and_underscore(
  elab : MCElaborator,
) -> Unit raise {
  let ctx = @core.make_context_default()

  let types_res = elab.elaborate_axiom(
    ctx,
    test_parse_command("Axiom A B : Type."),
  )
  assert_true(types_res.vars().length() == 2)
  assert_true(types_res.ty() == @core.univ_nil)
  let a_var = types_res.vars()[0]
  let b_var = types_res.vars()[1]

  let vals_res = elab.elaborate_axiom(ctx, test_parse_command("Axiom a : A."))
  let b_vals_res = elab.elaborate_axiom(ctx, test_parse_command("Axiom b : B."))
  assert_true(vals_res.vars().length() == 1)
  assert_true(b_vals_res.vars().length() == 1)

  // 匿名占位参数 "_" 不应进入词法作用域，且内层同名参数应正确遮蔽外层与全局名称
  let pick_second_res = elab.elaborate_definition(
    ctx,
    test_parse_command(
      "Definition pickSecond (_ : A) (_ : B) (x : A) : B := (fun (A : A) => fun (A : B) => A) x b.",
    ),
  )
  let pick_second = pick_second_res.var_term()
  assert_true(elab.global_scope().lookup("_") is None)
  let pick_entry = ctx.lookup(free_of(pick_second)).unwrap()
  assert_true(pick_entry.ty() == pick_second_res.ty())
  match pick_entry.value() {
    Some(v) => {
      assert_true(v == pick_second_res.value())
      @core.naive_check(ctx.enter(""), @core.reject_meta, v, pick_entry.ty())
    }
    None => abort("pickSecond 应有值")
  }

  // 多层括号与无注解多参匿名函数的双向检查
  let check_res = elaborate_check(
    elab,
    ctx,
    test_parse_command("Check (((fun x _ z => z))) : A -> B -> A -> A."),
  )
  let expected_check_type = tp(a_var, tp(b_var, tp(a_var, a_var)))
  assert_true(check_res.ty() == expected_check_type)

  // 直接繁饰顶层 Expr：inferFun 带类型标注参数组 + 应用求值
  let expr_res = elab.elaborate_expr(
    ctx,
    test_parse_expr("(fun (x : A) (y : B) => pickSecond x y x) a b"),
  )
  assert_true(expr_res.ty() == b_var)
  let reduced = @core.naive_whnf(
    ctx.enter("eval"),
    make_meta_context(),
    expr_res.term(),
  )
  assert_true(reduced == b_vals_res.vars()[0])
}

///|
test "elab direct entry points shadowing and underscore binder" {
  run_direct_entry_points_shadowing_and_underscore(naive_backend())
}

///|
test "elab telescope lifting and valued local inlining" {
  let global = @core.make_context_default()
  let g_type = @core.make_free("G")
  ignore(global.bind(g_type, @core.univ_nil, None))

  let elab = make_mc_elaborator_default()
  ignore(elab.global_scope().put_nil("G", g_type))

  let a_free = @core.make_free("A")
  let x_free = @core.make_free("x")
  let let_y = @core.make_free("y")
  let lctx = global.enter("local")
  ignore(lctx.bind_type(a_free, @core.univ_nil))
  ignore(lctx.bind_type(x_free, vf(a_free)))
  ignore(lctx.bind(let_y, vf(a_free), Some(vf(x_free))))

  let scope = elab.global_scope().enter("local")
  ignore(scope.put_nil("A", a_free))
  ignore(scope.put_nil("x", x_free))
  ignore(scope.put_nil("y", let_y))

  let mctx = make_meta_context()
  // 目标类型引用带定义值的局部变量 y（依赖类型 P y）
  let p_free = @core.make_free("P")
  ignore(lctx.bind_type(p_free, tp(vf(a_free), @core.univ_nil)))
  ignore(scope.put_nil("P", p_free))

  let target_type = tapp(vf(p_free), vf(let_y))
  let hole_term = elab.check(
    lctx,
    mctx,
    scope,
    test_parse_expr("_"),
    target_type,
  )

  // 带值绑定 y := x 必须被内联，不出现在元变量 spine 与 Π 望远镜参数中；
  // 全局常量 G 亦不进入局部 spine，故 spine 恰好为 [A, x, P]
  let (meta, spine) = match hole_term {
    @core.CoreTerm::App(func, spine, _, _) =>
      match func {
        @core.CoreTerm::Meta(m) => (m, spine)
        _ => abort("hole 项的首项应为元变量")
      }
    _ => abort("hole 项应为元变量应用")
  }
  assert_true(spine.length() == 3)
  assert_true(spine[0] == vf(a_free))
  assert_true(spine[1] == vf(x_free))
  assert_true(spine[2] == vf(p_free))

  let solve = mctx.expect_solve(meta)
  assert_true(@core.is_locally_closed(solve.ty()))
  // Π (A : Type) (x : A) (P : A → Type). P x —— 返回类型中的 y 已替换为 x
  let expected_meta_type = tpn(
    @core.univ_nil,
    tpn(tvd(0), tpn(tp(tvd(1), @core.univ_nil), tapp(tvd(0), tvd(1)), "P"), "x"),
    "A",
  )
  assert_true(solve.ty() == expected_meta_type)
  // 内核用闭合 Π 类型推断 ?₀ A x P，实例化后应与 P y 定义相等
  let inferred = @core.naive_infer(lctx, mctx, hole_term)
  assert_true(@core.naive_def_eq(lctx, mctx, inferred, target_type))
}

///|
test "elab meta head application and split check fun constraints" {
  let global = @core.make_context_default()
  let elab = make_mc_elaborator_default()
  ignore(elab.elaborate_axiom(global, test_parse_command("Axiom Nat : Type.")))
  ignore(elab.elaborate_axiom(global, test_parse_command("Axiom zero : Nat.")))
  let nat_free = elab.global_scope().lookup("Nat").unwrap()

  // 1. 首项类型为元变量的函数应用：`_ zero` 应引入 ?t_dom、依赖 ?t_cod 并收集函数类型约束
  let lctx1 = global.enter("app-meta")
  let mctx1 = make_meta_context()
  let app_res = elab.infer(
    lctx1,
    mctx1,
    elab.global_scope().enter("app-meta"),
    test_parse_expr("_ zero"),
  )
  assert_true(app_res.term().has_meta())
  assert_true(mctx1.solves().length() == 4) // ?t_hole₀, ?₀, ?t_dom₀, ?t_cod₀
  assert_true(mctx1.constraints().length() == 2)

  // 2. checkFun 半检查半推断分段模式：期望类型为 (x : Nat) → ?cod x，
  //    首个参数走 check，第二个参数退化为 infer
  let lctx2 = global.enter("split-fun")
  let mctx2 = make_meta_context()
  let cod_meta = mctx2.fresh_meta_named(
    "cod",
    tpn(vf(nat_free), @core.univ_nil, "x"),
  )
  let partial_expected = tpn(
    vf(nat_free),
    tapp(@core.meta_of(cod_meta.meta()), tvd(0)),
    "x",
  )

  let fun_term = elab.check(
    lctx2,
    mctx2,
    elab.global_scope().enter("split-fun"),
    test_parse_expr("fun x y => x"),
    partial_expected,
  )
  assert_true(@core.is_locally_closed(fun_term))
  assert_true(lctx2.local_names() == no_local_names())
  // x 直接从 Pi 定义域获得 Nat，仅对第二个无注解参数 y 分配了一个新的参数类型元变量 ?y₀
  let solves2 = mctx2.solves()
  assert_true(solves2.length() == 2)
  assert_true(solves2[1].meta().to_string() == "?y₀")
  assert_true(mctx2.constraints().length() == 1)
}

///|
test "elab unsolved meta diagnostics and atomicity on failure" {
  let ctx = @core.make_context_default()
  let elab = make_mc_elaborator_default()
  ignore(elab.elaborate_axiom(ctx, test_parse_command("Axiom Nat : Type.")))
  ignore(elab.elaborate_axiom(ctx, test_parse_command("Axiom zero : Nat.")))

  // 1. 定义参数缺省类型导致元变量未解：报错诊断包含来源解释，且失败后名称未写入全局
  match
    elab_command_error(
      elab,
      ctx,
      test_parse_command("Definition bad (x) : Type := Type."),
    ) {
    Some(e) => {
      let text = error_text(e)
      assert_true(text.contains("?x₀"))
      assert_true(text.contains("定义 bad 的第 1 个参数 x"))
    }
    None => abort("缺省参数类型应导致未解元变量错误")
  }
  assert_true(elab.global_scope().lookup("bad") is None)

  // 失败未污染全局作用域，同名合法定义随后可以成功
  match
    elab_command_error(
      elab,
      ctx,
      test_parse_command("Definition bad (x : Nat) : Nat := x."),
    ) {
    None => ()
    Some(e) => abort("合法定义不应失败: " + error_text(e))
  }
  assert_true(!(elab.global_scope().lookup("bad") is None))

  // 2. 带未解约束的 Check：诊断中应列出收集到的元变量等式约束
  match elab_program_error(elab, ctx, test_parse_program("Check (zero : _).")) {
    Some(e) => {
      assert_true(!error_traces(e).is_empty())
      let text = error_text(e)
      assert_true(text.contains("元变量约束"))
      assert_true(text.contains("="))
    }
    None => abort("带未解约束的 Check 应失败")
  }

  // 3. 全局重名、同条 Axiom 内部重名及手工构造 AST 参数重名的诊断位置与原子性拦截
  match
    elab_command_error(
      elab,
      ctx,
      test_parse_command("Axiom fresh1 Nat : Type."),
    ) {
    Some(e) => {
      assert_true(elab.global_scope().lookup("fresh1") is None)
      let traces = error_traces(e)
      assert_true(traces[0].0.column() == 7)
      assert_true(error_text(e).contains("先前定义于此处"))
    }
    None => abort("全局重名应失败")
  }

  match
    elab_command_error(elab, ctx, test_parse_command("Axiom dup dup : Type.")) {
    Some(e) => {
      assert_true(elab.global_scope().lookup("dup") is None)
      let traces = error_traces(e)
      assert_true(traces[0].0.column() == 7)
      assert_true(error_text(e).contains("先前定义于此处"))
    }
    None => abort("同条 Axiom 内部重名应失败")
  }

  match
    elab_command_error(
      elab,
      ctx,
      test_parse_command("Definition Nat : Type := Type."),
    ) {
    Some(e) => {
      let traces = error_traces(e)
      assert_true(traces[0].0.column() == 7)
      assert_true(error_text(e).contains("先前定义于此处"))
    }
    None => abort("定义与全局重名应失败")
  }

  let x_first = @syntax.Token::ident("x", @source.point("<macro>", 1, 10, 5))
  let x_second = @syntax.Token::ident("x", @source.point("<macro>", 5, 10, 9))
  let nat_tok = @syntax.Token::ident("Nat", @source.nil_sentinel())
  let dup_group = @syntax.make_param_group(
    [x_first, x_second],
    Some(@syntax.make_expr_var(nat_tok)),
    None,
    None,
  )
  let dup_fun = @syntax.make_expr_fun(
    [dup_group],
    @syntax.make_expr_var(@syntax.Token::ident("x", @source.nil_sentinel())),
  )
  match elab_expr_error(elab, ctx, dup_fun) {
    Some(e) =>
      assert_true(error_text(e).contains("<macro>:10:5: 先前定义于此处"))
    None => abort("手工构造的参数重名应失败")
  }

  // 4. 刚性类型错误与尚未支持特性的拦截
  let rigid = [
    "Check unknownVar.", "Check zero zero.", "Check (fun x => x) : Nat.", "Check (zero : Type).",
    "Check 42.", "Check fun {A : Type} => A.", "Check forall {A : Type}, A.", "Check bad {zero}.",
    "Definition imp {A : Type} : Type := A.", "Notation left 50 (+) := bad.", "Macro m := zero.",
  ]
  for src in rigid {
    let cmd = test_parse_command(src)
    assert_true(elab_command_error(elab, ctx, cmd) is Some(_))
  }
}
