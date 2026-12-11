///|
/// Meta-Collecting Elaborator：只生成元变量、收集其约束，但不求解。
/// 对应 Java 版 `MCElaborator`。
///
/// 所有元变量最终都会经 `check_unsolved_metas` 抛出 `TypeError`，作为提示。
///
/// 各分支注释中的繁饰规则记法：
/// - `Γ ⊢ e ⇒ A`：推断出表层表达式 `e` 的类型为 `A`；
/// - `Γ ⊢ e ↝ t`：表层表达式 `e` 繁饰为核心项 `t`；与上一条成对出现；
/// - `Γ ⊢ e ⇐ A ↝ t`：以类型 `A` 检查 `e`，其繁饰为核心项 `t`；
/// - `Γ ⊢ A ≟ B`：若 `A ≡ B` 则通过；否则两侧均无元变量时报错，有元变量时记为约束；
/// - `?α : Π Γ. A, ?α fresh`：新建元变量，代表一个待定的未知量；
///   `?α Γ̄` 为将其应用于 Γ 中各局部假设（let 绑定除外）；
/// - 规则右侧的 `(n)` 为前提编号，代码中以同样的编号标注对应的步骤。
pub struct MCElaborator {
  checker : &@core.ITypeChecker
  subst : &@core.ISubst
  global_scope : Scope
}

///|
/// 以指定内核构造繁饰器。对应 Java 版 `MCElaborator.make(checker, subst)`。
pub fn make_mc_elaborator(
  checker : &@core.ITypeChecker,
  subst : &@core.ISubst,
) -> MCElaborator {
  { checker, subst, global_scope: make_global_scope(), }
}

///|
/// 默认繁饰器（朴素内核）。对应 Java 版 `MCElaborator.make()`。
pub fn make_mc_elaborator_default() -> MCElaborator {
  make_mc_elaborator(@core.naive_checker, @core.naive_subst_instance)
}

///|
pub fn MCElaborator::global_scope(self : MCElaborator) -> Scope {
  self.global_scope
}

///|
/// 繁饰所用的内核类型检查器。对应 Java 版 `MCElaborator.checker()`，
/// 供 CLI 的 `:whnf` 指令归约核心项。
pub fn MCElaborator::checker(self : MCElaborator) -> &@core.ITypeChecker {
  self.checker
}

///|
/// 逐条繁饰程序中的命令。
pub fn MCElaborator::elaborate_program(
  self : MCElaborator,
  ctx : @core.Context,
  program : @syntax.Program,
) -> Array[ElabResult] raise @exc.TypeError {
  let results : Array[ElabResult] = []
  for command in program.commands() {
    results.push(elaborate_command(self, ctx, command))
  }
  results
}

// ───────────────────────────── 工具 ─────────────────────────────

///|
/// 剥去所有外层括号。
fn strip_paren(expr : @syntax.Expr) -> @syntax.Expr {
  let mut e = expr
  while true {
    match e {
      @syntax.Expr::Paren(inner, _, _) => e = inner
      _ => return e
    }
  }
  abort("unreachable")
}

///|
fn join_lexemes(tokens : Array[@syntax.Token]) -> String {
  let buf = StringBuilder()
  for i, tok in tokens {
    if i > 0 {
      buf.write_string(" ")
    }
    buf.write_string(tok.lexeme())
  }
  buf.to_string()
}

///|
/// 名称重复定义的诊断。对应 Java 版 `MCElaborator.alreadyDefined`。
fn already_defined(
  scope : Scope,
  tok : @syntax.Token,
  prev_loc : @source.SourceLoc,
) -> @exc.TypeError {
  @exc.add_trace_ty(
    @exc.type_error(
      tok,
      @util.weld([
        "变量",
        tok.lexeme(),
        "在作用域“",
        scope.name(),
        "”中已定义",
      ]),
    ),
    prev_loc,
    "先前定义于此处",
  )
}

///|
/// 登记词法作用域条目；本层已有同名条目则报错。
fn put_scope(
  scope : Scope,
  tok : @syntax.Token,
  name : @core.FreeName,
) -> Unit raise @exc.TypeError {
  match scope.put(tok.lexeme(), name, tok) {
    Some(existing) => raise already_defined(scope, tok, existing.loc())
    None => ()
  }
}

///|
/// 绑定一个参数：登记作用域（`_` 除外）并压入局部语境与参数列表。
fn bind_param(
  ctx : @core.LocalContext,
  scope : Scope,
  tok : @syntax.Token,
  ty : @core.CoreTerm,
  params : Array[(@core.FreeName, @core.CoreTerm)],
) -> @core.FreeName raise @exc.TypeError {
  let name = @core.make_free(tok.lexeme())
  if !@syntax.is_underscore(tok) {
    put_scope(scope, tok, name)
  }
  ignore(ctx.bind_type(name, ty))
  params.push((name, ty))
  name
}

///|
/// 新建元变量并将其应用于局部望远镜。
///
/// 元变量存放在 `MetaContext` 中，寿命长于局部语境 `Γ`，故不能直接引用 Γ 中的
/// 变量：目标类型被逐层提升为 `Π Γ. A`，元变量项则为 `?α Γ̄`（带值的局部绑定
/// 直接内联，不进入望远镜与 spine）。
fn MCElaborator::fresh_meta_term(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  target_type : @core.CoreTerm,
  source : MetaSource,
  loc : @source.SourceLoc,
) -> @core.CoreTerm {
  let mut iter = ctx.local_names()
  let mut acc = target_type
  let spine_vars : Array[@core.CoreTerm] = []
  while true {
    match iter {
      @util.Snoc(init, name, _) => {
        let entry = match ctx.lookup_local(name) {
          Some(e) => e
          None => abort("fresh_meta_term: 局部名未绑定: \{name.name()}")
        }
        match entry.value() {
          Some(v) => acc = @core.isubst_subst_free(self.subst, acc, name, v)
          None => {
            acc = @core.pi(
              entry.ty(),
              @core.isubst_close(self.subst, acc, name),
              Some(name.name()),
              loc,
            )
            spine_vars.push(@core.var_of(@core.name_free(name), loc))
          }
        }
        iter = init
      }
      @util.Nil => break
    }
  }

  let solve = mctx.fresh_meta_source(source, loc, acc)
  let spine : Array[@core.CoreTerm] = []
  for i = spine_vars.length() - 1; i >= 0; i = i - 1 {
    spine.push(spine_vars[i])
  }
  @core.app_spine(@core.meta_of(solve.meta()), spine)
}

///|
/// `Γ ⊢ A ≟ B`：定义相等则通过；否则两侧均无元变量时报错，有元变量时记为约束。
fn MCElaborator::constraint_eq(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  loc : @source.SourceLoc,
  expected : @core.CoreTerm,
  got : @core.CoreTerm,
) -> Unit raise @exc.TypeError {
  if !self.checker.def_eq(ctx, mctx, got, expected) {
    if !got.has_meta() && !expected.has_meta() {
      raise @core.expected_got(loc, expected, got)
    }
    mctx.add_constraint(expected, got, ctx.fork(), loc)
  }
}

// ───────────────────────────── infer ─────────────────────────────

///|
/// 推断表层表达式的核心项与类型。
pub fn MCElaborator::infer(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  expr : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  let expr = strip_paren(expr)
  match expr {
    @syntax.Expr::Univ(_) => self.infer_univ(expr)
    @syntax.Expr::Ann(_, _, _) => self.infer_ann(ctx, mctx, scope, expr)
    @syntax.Expr::Var(_) => self.infer_var(ctx, scope, expr)
    @syntax.Expr::Arrow(_, _, _) => self.infer_arrow(ctx, mctx, scope, expr)
    @syntax.Expr::Hole(_) => self.infer_hole(ctx, mctx, expr)
    @syntax.Expr::Pi(_, _, _, _) => self.infer_pi(ctx, mctx, scope, expr)
    @syntax.Expr::Fun(_, _, _, _) => self.infer_fun(ctx, mctx, scope, expr)
    @syntax.Expr::App(_, _, _) => self.infer_app(ctx, mctx, scope, expr)
    @syntax.Expr::Lit(_) | @syntax.Expr::PartialApp(_, _, _, _, _) =>
      raise @exc.type_error(expr, "尚未实现")
    @syntax.Expr::Paren(_, _, _) => abort("这应该是不可能的")
  }
}

///|
/// ```
/// ───────────────
/// Γ ⊢ Type ⇒ Type       表达式 Type 的类型为 Type
/// Γ ⊢ Type ↝ Type       其繁饰结果为核心项 Type
/// ```
fn MCElaborator::infer_univ(
  self : MCElaborator,
  univ : @syntax.Expr,
) -> Inferred {
  ignore(self)
  match univ {
    @syntax.Expr::Univ(tok) =>
      { term: @core.univ(tok.loc()), ty: @core.univ_nil, }
    _ => abort("infer_univ: 期望 Expr.Univ")
  }
}

///|
/// ```
/// Γ ⊢ T ⇐ Type ↝ A          (1) 若类型注解 T 确是一个类型，其繁饰为核心项 A
/// Γ ⊢ e ⇐ A ↝ t             (2) 且表达式 e 确有 A 类型，其繁饰为核心项 t
/// ─────────────────────
/// Γ ⊢ (e : T) ⇒ A               则表达式 (e : T) 的类型为 A
/// Γ ⊢ (e : T) ↝ (t : A)         且其繁饰结果为核心项 (t : A)
/// ```
fn MCElaborator::infer_ann(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  ann : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  match ann {
    @syntax.Expr::Ann(expr, ty_expr, _) => {
      let ty = self.check(ctx, mctx, scope, ty_expr, @core.univ_nil) // (1)
      let term = self.check(ctx, mctx, scope, expr, ty) // (2)
      { term: @core.ann(term, ty, ann.loc()), ty, }
    }
    _ => abort("infer_ann: 期望 Expr.Ann")
  }
}

///|
/// ```
/// x : A ∈ Γ         若上下文 Γ 中有 x : A
/// ─────────
/// Γ ⊢ x ⇒ A         则变量 x 的类型为 A
/// Γ ⊢ x ↝ x         且其繁饰结果为核心项 x
/// ```
fn MCElaborator::infer_var(
  self : MCElaborator,
  ctx : @core.LocalContext,
  scope : Scope,
  var_expr : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  ignore(self)
  match var_expr {
    @syntax.Expr::Var(tok) => {
      let name = match scope.lookup(tok.lexeme()) {
        Some(name) => name
        None =>
          raise @exc.type_error(
            tok,
            @util.weld([
              "变量",
              tok.lexeme(),
              "在作用域“" + scope.name() + "”中未定义",
            ]),
          )
      }
      match ctx.lookup(name) {
        Some(entry) =>
          {
            term: @core.var_of(@core.name_free(name), tok.loc()),
            ty: entry.ty(),
          }
        None =>
          abort("infer_var: 词法作用域与语境不一致: \{name.name()}")
      }
    }
    _ => abort("infer_var: 期望 Expr.Var")
  }
}

///|
/// ```
/// Γ ⊢ S ⇐ Type ↝ A            (1) 若 S 确是一个类型，其繁饰为核心项 A
/// Γ ⊢ T ⇐ Type ↝ B            (2) 且 T 确是一个类型，其繁饰为核心项 B
/// ───────────────────────
/// Γ ⊢ S → T ⇒ Type                则表达式 S → T 的类型为 Type
/// Γ ⊢ S → T ↝ (_ : A) → B         且其繁饰结果为核心项 (_ : A) → B
/// ```
fn MCElaborator::infer_arrow(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  arrow : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  match arrow {
    @syntax.Expr::Arrow(from, to, _) => {
      let from_type = self.check(ctx, mctx, scope, from, @core.univ_nil) // (1)
      let to_type = self.check(ctx, mctx, scope, to, @core.univ_nil) // (2)
      {
        term: @core.pi(from_type, to_type, None, arrow.loc()),
        ty: @core.univ_nil,
      }
    }
    _ => abort("infer_arrow: 期望 Expr.Arrow")
  }
}

///|
/// ```
/// ?α : Π Γ. Type, ?α fresh   (1) 新建元变量 ?α，代表“Hole 的类型”
/// ?β : Π Γ. ?α Γ̄, ?β fresh   (2) 新建元变量 ?β，代表“Hole 的值”
/// ────────────────────────
/// Γ ⊢ _ ⇒ ?α Γ̄                   则可以设 Hole 表达式的类型为 ?α Γ̄
/// Γ ⊢ _ ↝ ?β Γ̄                   且其繁饰结果为核心项 ?β Γ̄
/// ```
fn MCElaborator::infer_hole(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  hole : @syntax.Expr,
) -> Inferred {
  let hole_type = self.fresh_meta_term(
    ctx,
    mctx,
    @core.univ_nil,
    hole_type_source(hole),
    hole.loc(),
  ) // (1)
  let hole_term = self.fresh_meta_term(
    ctx,
    mctx,
    hole_type,
    hole_source(hole),
    hole.loc(),
  ) // (2)
  { term: hole_term, ty: hole_type, }
}

///|
/// ```
/// Γ ⊢ T ⇐ Type ↝ A                              (1a) 若注解 T 确是类型，其繁饰为 A
/// Γ, x : A ⊢ e ⇒ B                              (2)  且加入 x : A 后，e 的类型为 B
/// ────────────────────────────────────────────
/// Γ ⊢ fun (x : T) => e ⇒ (x : A) → B                 则其类型为 (x : A) → B
/// Γ ⊢ fun (x : T) => e ↝ (λx. t : (x : A) → B)       且繁饰为带注解的 λx. t
///
/// ?α : Π Γ. Type, ?α fresh                      (1b) 新建元变量 ?α，代表 x 的类型
/// Γ, x : ?α Γ̄ ⊢ e ⇒ B                           (2)  且加入 x : ?α Γ̄ 后，e 的类型为 B
/// ─────────────────────────────────────────
/// Γ ⊢ fun x => e ⇒ (x : ?α Γ̄) → B                    则其类型为 (x : ?α Γ̄) → B
/// Γ ⊢ fun x => e ↝ (λx. t : (x : ?α Γ̄) → B)          且繁饰为带注解的 λx. t
/// ```
fn MCElaborator::infer_fun(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  fun : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  match fun {
    @syntax.Expr::Fun(param_groups, body, _, _) => {
      let ctx = ctx.fork()
      let scope = scope.enter("匿名函数的参数组")
      let params : Array[(@core.FreeName, @core.CoreTerm)] = []
      let mut param_idx = 0
      for group in param_groups {
        if group.is_implicit() {
          raise @exc.type_error(
            group, "尚未支持带隐式参数的函数繁饰",
          )
        }
        match group.type_ann() {
          Some(group_type) => {
            // 参数组的类型注解只需繁饰一次，组内参数共用同一个类型；
            // 它在组内参数绑定之前繁饰，只能引用前面参数组的参数。
            let ty = self.check(ctx, mctx, scope, group_type, @core.univ_nil) // (1a)
            for tok in group.names() {
              ignore(bind_param(ctx, scope, tok, ty, params))
              param_idx = param_idx + 1
            }
          }
          None =>
            for tok in group.names() {
              // 每个参数都需要新的元变量；须先绑定当前参数，
              // 下一个参数的类型才能依值于前面所有参数（包括同组的）。
              let ty = self.fresh_meta_term(
                ctx,
                mctx,
                @core.univ_nil,
                fun_param(fun, param_idx),
                tok.loc(),
              ) // (1b)
              ignore(bind_param(ctx, scope, tok, ty, params))
              param_idx = param_idx + 1
            }
        }
      }

      // 多参数时先绑定全部参数，函数体只推断一次
      let inferred = self.infer(ctx, mctx, scope, body) // (2)
      let mut term_acc = inferred.term
      let mut type_acc = inferred.ty
      // 由内向外逐个闭合成 Lam 与 Pi；Ann 只包在最外层
      for i = params.length() - 1; i >= 0; i = i - 1 {
        let (name, ty) = params[i]
        ignore(ctx.unbind(name))
        term_acc = @core.lam(
          name.name(),
          @core.isubst_close(self.subst, term_acc, name),
          fun.loc(),
        )
        type_acc = @core.pi(
          ty,
          @core.isubst_close(self.subst, type_acc, name),
          Some(name.name()),
          fun.loc(),
        )
      }
      { term: @core.ann(term_acc, type_acc, fun.loc()), ty: type_acc, }
    }
    _ => abort("infer_fun: 期望 Expr.Fun")
  }
}

///|
/// ```
/// Γ ⊢ T ⇐ Type ↝ A                 (1a) 若注解 T 确是类型，其繁饰为 A
/// Γ, x : A ⊢ e ⇐ Type ↝ B          (2)  且加入 x : A 后，e 确是类型，其繁饰为 B
/// ──────────────────────────────
/// Γ ⊢ ∀ (x : T), e ⇒ Type               则其类型为 Type
/// Γ ⊢ ∀ (x : T), e ↝ (x : A) → B        且其繁饰结果为核心项 (x : A) → B
///
/// ?α : Π Γ. Type, ?α fresh         (1b) 新建元变量 ?α，代表 x 的类型
/// Γ, x : ?α Γ̄ ⊢ e ⇐ Type ↝ B       (2)  且加入 x : ?α Γ̄ 后，e 确是类型
/// ───────────────────────────
/// Γ ⊢ ∀ x, e ⇒ Type                     则其类型为 Type
/// Γ ⊢ ∀ x, e ↝ (x : ?α Γ̄) → B           且其繁饰结果为核心项 (x : ?α Γ̄) → B
/// ```
fn MCElaborator::infer_pi(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  pi : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  match pi {
    @syntax.Expr::Pi(param_group, body, _, _) => {
      if param_group.is_implicit() {
        raise @exc.type_error(
          param_group, "尚未支持带隐式参数的 Pi 类型繁饰",
        )
      }
      let ctx = ctx.fork()
      let scope = scope.enter("Pi 类型的参数组")
      let params : Array[(@core.FreeName, @core.CoreTerm)] = []
      match param_group.type_ann() {
        Some(group_type) => {
          // 多个参数视作嵌套的单参数 Pi，但类型注解只繁饰一次、各参数共用。
          let ty = self.check(ctx, mctx, scope, group_type, @core.univ_nil) // (1a)
          for tok in param_group.names() {
            ignore(bind_param(ctx, scope, tok, ty, params))
          }
        }
        None => {
          // 每个参数都先绑定再生成下一个元变量，后一个参数的元变量上下文才包含前面的参数。
          let names = param_group.names()
          for i = 0; i < names.length(); i = i + 1 {
            let tok = names[i]
            let ty = self.fresh_meta_term(
              ctx,
              mctx,
              @core.univ_nil,
              pi_param(pi, i),
              tok.loc(),
            ) // (1b)
            ignore(bind_param(ctx, scope, tok, ty, params))
          }
        }
      }

      let mut cod = self.check(ctx, mctx, scope, body, @core.univ_nil) // (2)
      // 由内向外逐个闭合成嵌套的 Pi
      for i = params.length() - 1; i >= 0; i = i - 1 {
        let (name, ty) = params[i]
        ignore(ctx.unbind(name))
        cod = @core.pi(
          ty,
          @core.isubst_close(self.subst, cod, name),
          Some(name.name()),
          pi.loc(),
        )
      }
      { term: cod, ty: @core.univ_nil, }
    }
    _ => abort("infer_pi: 期望 Expr.Pi")
  }
}

///|
/// whnf(C) 为 Pi 类型时：
/// ```
/// Γ ⊢ f ⇒ C                             (1) 若函数 f 的类型为 C
/// whnf(C) = (x : A) → B                     且 C 化简后为函数类型
/// Γ ⊢ a ⇐ A ↝ u                         (2) 且实参 a 确有 A 类型，其繁饰为 u
/// ───────────────────
/// Γ ⊢ f a ⇒ B[x := u]                       则 f a 的类型为 B[x := u]
/// Γ ⊢ f a ↝ t u                             且其繁饰结果为核心项 t u
/// ```
///
/// whnf(C) 的头部为未解元变量时：
/// ```
/// ?α : Π Γ. Type, ?α fresh              (3) 新建元变量 ?α，代表参数类型
/// ?β : Π (Γ, z : ?α Γ̄). Type, ?β fresh  (4) 新建元变量 ?β，代表返回类型，可依赖参数 z
/// Γ ⊢ C ≟ (z : ?α Γ̄) → ?β Γ̄ z           (5) 且 C 是该函数类型（一般记为约束）
/// Γ ⊢ a ⇐ ?α Γ̄ ↝ u                      (6) 且实参 a 确有 ?α Γ̄ 类型，其繁饰为 u
/// ────────────────
/// Γ ⊢ f a ⇒ ?β Γ̄ u                          则 f a 的类型为 ?β Γ̄ u
/// Γ ⊢ f a ↝ t u                             且其繁饰结果为核心项 t u
/// ```
///
/// whnf(C) 为其他形式时报错。
fn MCElaborator::infer_app(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  app : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  match app {
    @syntax.Expr::App(func, args, _) => {
      let inferred = self.infer(ctx, mctx, scope, func) // (1)
      let mut term_acc = inferred.term
      let mut type_acc = inferred.ty

      // 多个实参视作逐个应用：函数只推断一次，此后累积已应用部分的词项与类型
      for i = 0; i < args.length(); i = i + 1 {
        // 上一轮 inst 的结果可能归约出新的 Pi 或以元变量为头部，故每轮都重新 whnf
        type_acc = self.checker.whnf(ctx, mctx, type_acc)
        let arg = args[i]
        if arg.is_implicit() {
          raise @exc.type_error(arg, "尚未支持隐式参数的函数应用")
        }
        let arg_expr = arg.expr()
        match type_acc {
          @core.CoreTerm::Pi(dom, cod, _, _, _, _) => {
            let arg_term = self.check(ctx, mctx, scope, arg_expr, dom) // (2)
            term_acc = @core.app(term_acc, arg_term)
            type_acc = @core.isubst_inst(self.subst, cod, arg_term)
          }
          @core.CoreTerm::Meta(_)
          | @core.CoreTerm::App(@core.CoreTerm::Meta(_), _, _, _) => {
            let dom = self.fresh_meta_term(
              ctx,
              mctx,
              @core.univ_nil,
              app_dom(app, i),
              arg_expr.loc(),
            ) // (3)
            let z = @core.make_free("z" + i.to_string())
            // codOpen 在额外绑定了 z 的 ctx1 中创建、再闭合 z，值域才能依值于实参；
            // 而下面的约束仍记在 ctx 中。
            let ctx1 = ctx.fork()
            ignore(ctx1.bind_type(z, dom))
            let cod_open = self.fresh_meta_term(
              ctx1,
              mctx,
              @core.univ_nil,
              app_cod(app, i),
              arg_expr.loc(),
            ) // (4)
            let cod = @core.isubst_close(self.subst, cod_open, z)
            let pi_type = @core.pi(dom, cod, Some(z.name()), arg_expr.loc())
            self.constraint_eq(ctx, mctx, arg_expr.loc(), pi_type, type_acc) // (5)

            let arg_term = self.check(ctx, mctx, scope, arg_expr, dom) // (6)
            term_acc = @core.app(term_acc, arg_term)
            type_acc = @core.isubst_inst(self.subst, cod, arg_term)
          }
          _ =>
            raise @exc.type_error(
              arg_expr,
              @util.weld([
                "被应用参数的词项须具有函数类型，",
                "实际类型为",
                @core.to_string(type_acc),
              ]),
            )
        }
      }
      { term: term_acc, ty: type_acc, }
    }
    _ => abort("infer_app: 期望 Expr.App")
  }
}

// ───────────────────────────── check ─────────────────────────────

///|
/// 以期望类型检查表层表达式。
pub fn MCElaborator::check(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  expr : @syntax.Expr,
  expected : @core.CoreTerm,
) -> @core.CoreTerm raise @exc.TypeError {
  let expr = strip_paren(expr)
  match expr {
    @syntax.Expr::Hole(_) => self.check_hole(ctx, mctx, expr, expected)
    @syntax.Expr::Fun(_, _, _, _) =>
      self.check_fun(ctx, mctx, scope, expr, expected)
    _ => self.check_by_infer(ctx, mctx, scope, expr, expected)
  }
}

///|
/// ```
/// ?α : Π Γ. A, ?α fresh       新建元变量 ?α，代表“Hole 的值”，其类型即期望类型 A
/// ─────────────────────
/// Γ ⊢ _ ⇐ A ↝ ?α Γ̄            则 Hole 确有 A 类型，其繁饰结果为核心项 ?α Γ̄
/// ```
fn MCElaborator::check_hole(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  hole : @syntax.Expr,
  expected : @core.CoreTerm,
) -> @core.CoreTerm {
  self.fresh_meta_term(ctx, mctx, expected, hole_source(hole), hole.loc())
}

///|
/// ```
/// Γ ⊢ e ⇒ A       (1) 若推断出表达式 e 的类型为 A
/// Γ ⊢ A ≟ B       (2) 且 A 与期望类型 B 一致
/// ─────────────
/// Γ ⊢ e ⇐ B ↝ t       则表达式 e 确有 B 类型，其繁饰结果为核心项 t
/// ```
fn MCElaborator::check_by_infer(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  expr : @syntax.Expr,
  expected : @core.CoreTerm,
) -> @core.CoreTerm raise @exc.TypeError {
  let inferred = self.infer(ctx, mctx, scope, expr) // (1)
  self.constraint_eq(ctx, mctx, expr.loc(), expected, inferred.ty) // (2)
  inferred.term
}

///|
/// whnf(C) 为 Pi 类型，参数带注解时：
/// ```
/// Γ ⊢ T ⇐ Type ↝ A'                 (1) 且注解 T 确是类型，其繁饰为 A'
/// Γ ⊢ A ≟ A'                        (2) 且 A' 与 C 的参数类型 A 一致
/// Γ, x : A' ⊢ e ⇐ B ↝ t             (3) 且加入 x : A' 后 e 确有 B 类型，繁饰为 t
/// ────────────────────────────────
/// Γ ⊢ fun (x : T) => e ⇐ C ↝ λx. t      则 fun 确有 C 类型，繁饰为 λx. t
/// ```
///
/// 参数无注解时直接取 Pi 定义域；whnf(C) 不是 Pi 类型但含元变量时，
/// 从第一个剥不开的参数起退化为 infer 模式（(4)(5)(6)），但不包 Ann。
/// whnf(C) 既不是 Pi 类型、也不含元变量时报错。
fn MCElaborator::check_fun(
  self : MCElaborator,
  ctx : @core.LocalContext,
  mctx : MetaContext,
  scope : Scope,
  fun : @syntax.Expr,
  expected : @core.CoreTerm,
) -> @core.CoreTerm raise @exc.TypeError {
  match fun {
    @syntax.Expr::Fun(param_groups, body, _, _) => {
      let ctx = ctx.fork()
      let scope = scope.enter("匿名函数的参数组")
      let params : Array[(@core.FreeName, @core.CoreTerm)] = []
      let mut expected = expected

      // 多参数时逐个剥开 expected 的 Pi；从第一个剥不开的参数起 checking 置为 false，
      // 其余参数与函数体按 inferFun 的方式处理。切换是单向的。
      let mut checking = true
      let mut split_idx = 0
      let mut param_idx = 0

      for group in param_groups {
        if group.is_implicit() {
          raise @exc.type_error(
            group, "尚未支持带隐式参数的函数繁饰",
          )
        }
        let group_type = group.type_ann()
        // (1)；同组参数共用 annType，即使组内中途 checking 变为 false
        let ann_type : @core.CoreTerm? = match group_type {
          Some(t) => Some(self.check(ctx, mctx, scope, t, @core.univ_nil))
          None => None
        }

        for tok in group.names() {
          if checking {
            expected = self.checker.whnf(ctx, mctx, expected)
            match expected {
              @core.CoreTerm::Pi(dom, cod, _, _, _, _) => {
                match (group_type, ann_type) {
                  (Some(t), Some(at)) =>
                    self.constraint_eq(ctx, mctx, t.loc(), dom, at) // (2)
                  _ => ()
                }
                // 有注解时绑定 annType 而非 dom；二者不一致时上面的约束已记下
                let param_type = match ann_type {
                  Some(at) => at
                  None => dom
                }
                let name = bind_param(ctx, scope, tok, param_type, params)
                expected = @core.isubst_inst(
                  self.subst,
                  cod,
                  @core.var_of(@core.name_free(name), tok.loc()),
                )
                split_idx = split_idx + 1
                param_idx = param_idx + 1
                continue
              }
              _ =>
                if !expected.has_meta() {
                  raise @exc.add_trace_ty(
                    @exc.type_error(tok, "期望的类型不是 Pi 类型"),
                    expected.loc(),
                    @util.weld([
                      "实际遇到的类型为",
                      @core.to_string(expected),
                    ]),
                  )
                } else {
                  checking = false
                }
            }
          }

          // (4)；有注解时直接沿用 annType
          let param_type = match ann_type {
            Some(at) => at
            None =>
              self.fresh_meta_term(
                ctx,
                mctx,
                @core.univ_nil,
                fun_param(fun, param_idx),
                tok.loc(),
              )
          }
          ignore(bind_param(ctx, scope, tok, param_type, params))
          param_idx = param_idx + 1
        }
      }

      if checking {
        let mut term_acc = self.check(ctx, mctx, scope, body, expected) // (3)
        for i = params.length() - 1; i >= 0; i = i - 1 {
          let (name, _) = params[i]
          ignore(ctx.unbind(name))
          term_acc = @core.lam(
            name.name(),
            @core.isubst_close(self.subst, term_acc, name),
            fun.loc(),
          )
        }
        term_acc
      } else {
        let inferred = self.infer(ctx, mctx, scope, body) // (5)
        let mut term_acc = inferred.term
        let mut type_acc = inferred.ty

        // 只有 splitIdx 之后的参数参与构造 typeAcc，用来与 expected 比较
        for i = params.length() - 1; i >= split_idx; i = i - 1 {
          let (name, ty) = params[i]
          ignore(ctx.unbind(name))
          term_acc = @core.lam(
            name.name(),
            @core.isubst_close(self.subst, term_acc, name),
            fun.loc(),
          )
          type_acc = @core.pi(
            ty,
            @core.isubst_close(self.subst, type_acc, name),
            Some(name.name()),
            fun.loc(),
          )
        }

        // (6)；此时上下文中仍绑定着前 splitIdx 个已剥开 Pi 的参数
        self.constraint_eq(ctx, mctx, fun.loc(), expected, type_acc)

        // 前 splitIdx 个参数的类型已在剥 Pi 时与 expected 对齐，只需闭合成 Lam
        for i = split_idx - 1; i >= 0; i = i - 1 {
          let (name, _) = params[i]
          ignore(ctx.unbind(name))
          term_acc = @core.lam(
            name.name(),
            @core.isubst_close(self.subst, term_acc, name),
            fun.loc(),
          )
        }
        term_acc
      }
    }
    _ => abort("check_fun: 期望 Expr.Fun")
  }
}

// ─────────────────────── IElaborator 实现 ───────────────────────

///|
pub impl IElaborator for MCElaborator with fn elaborate_axiom(
  self : MCElaborator,
  ctx : @core.Context,
  axiom : @syntax.Command,
) -> AxiomResult raise @exc.TypeError {
  match axiom {
    @syntax.Command::Axiom(names, type_expr, axiom_tok, _, _) => {
      let seen : Map[String, @syntax.Token] = Map::new()
      for tok in names {
        let lexeme = tok.lexeme()
        match self.global_scope.lookup_local_entry(lexeme) {
          Some(existing) =>
            raise already_defined(self.global_scope, tok, existing.loc())
          None => ()
        }
        match seen.get(lexeme) {
          Some(prev) =>
            raise already_defined(self.global_scope, tok, prev.loc())
          None => seen[lexeme] = tok
        }
      }

      let scope_name = axiom_tok.lexeme() + " " + join_lexemes(names)
      let local_ctx = ctx.enter(scope_name)
      let mctx = make_meta_context()
      let scope = self.global_scope.enter(scope_name)
      let ty = self.check(local_ctx, mctx, scope, type_expr, @core.univ_nil)

      check_unsolved_metas(mctx, axiom)

      self.checker.check(
        ctx.enter("Double Check"),
        @core.reject_meta,
        ty,
        @core.univ_nil,
      ) catch {
        e =>
          raise @exc.add_trace_nil_ty(
            e, "该核心项由繁饰器生成，但被核心类型检查器拒绝了",
          )
      }

      let vars : Array[@core.CoreTerm] = []
      for tok in names {
        let name = @core.make_free(tok.lexeme())
        put_scope(self.global_scope, tok, name)
        ignore(ctx.bind(name, ty, None))
        vars.push(@core.var_of(@core.name_free(name), tok.loc()))
      }
      { vars, ty, }
    }
    _ => abort("elaborate_axiom: 期望 Command.Axiom")
  }
}

///|
pub impl IElaborator for MCElaborator with fn elaborate_definition(
  self : MCElaborator,
  ctx : @core.Context,
  def : @syntax.Command,
) -> DefinitionResult raise @exc.TypeError {
  match def {
    @syntax.Command::Definition(
      name_tok,
      param_groups,
      type_expr,
      body,
      def_tok,
      _,
      _,
      _,
    ) => {
      let def_name = name_tok.lexeme()
      match self.global_scope.lookup_local_entry(def_name) {
        Some(existing) =>
          raise already_defined(self.global_scope, name_tok, existing.loc())
        None => ()
      }

      let scope_name = def_tok.lexeme() + " " + def_name
      let local_ctx = ctx.enter(scope_name)
      let mctx = make_meta_context()
      let scope = self.global_scope.enter(scope_name)

      let params : Array[(@core.FreeName, @core.CoreTerm)] = []
      let mut param_idx = 0
      for group in param_groups {
        if group.is_implicit() {
          raise @exc.type_error(
            group, "尚未支持带隐式参数的定义繁饰",
          )
        }
        match group.type_ann() {
          Some(group_type) => {
            let param_type = self.check(
              local_ctx, mctx, scope, group_type, @core.univ_nil,
            )
            for tok in group.names() {
              ignore(bind_param(local_ctx, scope, tok, param_type, params))
              param_idx = param_idx + 1
            }
          }
          None =>
            for tok in group.names() {
              let param_type = self.fresh_meta_term(
                local_ctx,
                mctx,
                @core.univ_nil,
                def_param(def, param_idx),
                tok.loc(),
              )
              ignore(bind_param(local_ctx, scope, tok, param_type, params))
              param_idx = param_idx + 1
            }
        }
      }

      let mut type_acc = self.check(
        local_ctx, mctx, scope, type_expr, @core.univ_nil,
      )
      let mut term_acc = self.check(local_ctx, mctx, scope, body, type_acc)
      for i = params.length() - 1; i >= 0; i = i - 1 {
        let (param_name, param_type) = params[i]
        ignore(local_ctx.unbind(param_name))
        term_acc = @core.lam(
          param_name.name(),
          @core.isubst_close(self.subst, term_acc, param_name),
          def.loc(),
        )
        type_acc = @core.pi(
          param_type,
          @core.isubst_close(self.subst, type_acc, param_name),
          Some(param_name.name()),
          def.loc(),
        )
      }

      check_unsolved_metas(mctx, def)

      try {
        self.checker.check(
          ctx.enter("Double Check"),
          @core.reject_meta,
          type_acc,
          @core.univ_nil,
        )
        self.checker.check(
          ctx.enter("Double Check"),
          @core.reject_meta,
          term_acc,
          type_acc,
        )
      } catch {
        e =>
          raise @exc.add_trace_nil_ty(
            e, "该核心项由繁饰器生成，但被核心类型检查器拒绝了",
          )
      }

      let name = @core.make_free(def_name)
      put_scope(self.global_scope, name_tok, name)
      ignore(ctx.bind(name, type_acc, Some(term_acc)))
      let var_term = @core.var_of(@core.name_free(name), name_tok.loc())
      { var_term, ty: type_acc, value: term_acc, }
    }
    _ => abort("elaborate_definition: 期望 Command.Definition")
  }
}

///|
pub impl IElaborator for MCElaborator with fn elaborate_expr(
  self : MCElaborator,
  ctx : @core.Context,
  expr : @syntax.Expr,
) -> Inferred raise @exc.TypeError {
  let local_ctx = ctx.enter("Expr")
  let mctx = make_meta_context()
  let scope = self.global_scope.enter("Expr")
  let inferred = self.infer(local_ctx, mctx, scope, expr)
  check_unsolved_metas(mctx, expr)
  inferred
}

///|
/// 将接口实现提升为可直接点调用的方法。
pub extend MCElaborator with IElaborator::{
  elaborate_axiom,
  elaborate_definition,
  elaborate_expr,
}
