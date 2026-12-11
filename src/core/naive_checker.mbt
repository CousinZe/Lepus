///|
/// 朴素类型检查器（参照实现）。对应 Java 版 `NaiveChecker`（enum 单例）：
/// 递归推断/检查、朴素 `whnf`、递归 `defEq`，代换一律走 `NaiveSubst`。
pub enum NaiveChecker {
  Naive
}

///|
/// 全局唯一实例。对应 Java 版 `NaiveChecker.NaiveChecker`。
pub let naive_checker : NaiveChecker = Naive

///|
/// 推断类型。对应 Java 版 `NaiveChecker.infer`。
pub fn naive_infer(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm raise @exc.TypeError {
  if !is_locally_closed(term) {
    abort("NaiveChecker.infer: 项并非局部闭合: \{to_string(term)}")
  }

  match term {
    // ───────────────
    // Γ ⊢ Type ⇒ Type
    Univ(_) => term

    // x : A ∈ Γ
    // ─────────
    // Γ ⊢ x ⇒ A
    Var(Free(free), loc) =>
      match ctx.lookup(free) {
        Some(entry) => entry.ty
        None => raise type_error(loc, "未绑定的自由变量: \{free.name}")
      }
    Var(Bound(_), _) =>
      abort("此处不应出现绑定变量: \{to_string(term)}")
    Meta(m) => expect_meta(mctx, m).ty

    // Γ ⊢ T ⇐ Type
    // Γ ⊢ t ⇐ T
    // ───────────────
    // Γ ⊢ (t : T) ⇒ T
    Ann(term1, ty, _, _, _) => {
      naive_check(ctx, mctx, ty, univ(ty.loc()))
      naive_check(ctx, mctx, term1, ty)
      ty
    }

    // Γ ⊢ A ⇐ Type
    // Γ, x : A ⊢ B ⇐ Type
    // ──────────────────────
    // Γ ⊢ (x : A) → B ⇒ Type
    Pi(dom, cod, var_name, loc, _, _) => {
      naive_check(ctx, mctx, dom, univ(dom.loc()))
      let free = make_free(var_name.unwrap_or("x"))
      ignore(ctx.bind_type(free, dom))
      errdefer ignore(ctx.unbind(free))
      let cod1 = naive_open(cod, free)
      naive_check(ctx, mctx, cod1, univ(cod.loc()))
      ignore(ctx.unbind(free))
      univ(loc)
    }

    // Γ ⊢ f ⇒ (x : A) → B
    // Γ ⊢ a ⇐ A
    // ───────────────────
    // Γ ⊢ f a ⇒ B[x := a]
    App(func, spine, _, _) => {
      let mut acc_type = naive_infer(ctx, mctx, func)
      for arg in spine {
        acc_type = naive_whnf(ctx, mctx, acc_type)
        match acc_type {
          Pi(dom, cod, _, _, _, _) => {
            naive_check(ctx, mctx, arg, dom)
            acc_type = naive_inst(cod, arg)
          }
          _ =>
            raise type_error(
              func.loc(),
              "此处需要函数类型，实际类型却为: \{to_string(acc_type)}",
            )
        }
      }
      acc_type
    }
    Lam(_, _, _, _, _) =>
      raise type_error(term.loc(), "不能推断无注解函数的类型")
  }
}

///|
/// 依类型检查。对应 Java 版 `NaiveChecker.check`。
pub fn naive_check(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
  ty : CoreTerm,
) -> Unit raise @exc.TypeError {
  let term_closed = is_locally_closed(term)
  let ty_closed = is_locally_closed(ty)
  if !term_closed || !ty_closed {
    abort("NaiveChecker.check: 项并非局部闭合")
  }

  match term {
    // Γ ⊢ (x : A) → B ⇐ Type
    // Γ, x : A ⊢ b ⇐ B
    // ───────────────────────
    // Γ ⊢ λx. b ⇐ (x : A) → B
    Lam(var_name, body, loc, _, _) => {
      let ty1 = naive_whnf(ctx, mctx, ty)
      match ty1 {
        Pi(dom, cod, _, _, _, _) => {
          let free = make_free(var_name)
          ignore(ctx.bind_type(free, dom))
          errdefer ignore(ctx.unbind(free))
          let body1 = naive_open(body, free)
          let cod1 = naive_open(cod, free)
          naive_check(ctx, mctx, body1, cod1)
          ignore(ctx.unbind(free))
        }
        _ =>
          raise type_error(
            loc,
            "此处需要函数类型，实际类型却为: \{to_string(ty1)}",
          )
      }
    }

    // Γ ⊢ t ⇒ A
    // Γ ⊢ A ≡ B
    // ─────────
    // Γ ⊢ t ⇐ B
    _ => {
      let ty1 = naive_infer(ctx, mctx, term)
      if !naive_def_eq(ctx, mctx, ty1, ty) {
        raise expected_got(term.loc(), ty, ty1)
      }
    }
  }
}

///|
/// 定义相等。对应 Java 版 `NaiveChecker.defEq`（不支持 η 转换）。
pub fn naive_def_eq(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term1 : CoreTerm,
  term2 : CoreTerm,
) -> Bool {
  let closed1 = is_locally_closed(term1)
  let closed2 = is_locally_closed(term2)
  if !closed1 || !closed2 {
    abort("NaiveChecker.defEq: 项并非局部闭合")
  }

  let w1 = naive_whnf(ctx, mctx, term1)
  let w2 = naive_whnf(ctx, mctx, term2)

  match (w1, w2) {
    (Univ(_), Univ(_)) => true
    (Var(Free(f1), _), Var(Free(f2), _)) => f1.id == f2.id
    (Meta(m1), Meta(m2)) => m1.id == m2.id
    (Pi(dom1, cod1, name1, _, _, _), Pi(dom2, cod2, name2, _, _, _)) => {
      if !naive_def_eq(ctx, mctx, dom1, dom2) {
        return false
      }
      let free = make_free(name1.unwrap_or(name2.unwrap_or("x")))
      naive_def_eq(ctx, mctx, naive_open(cod1, free), naive_open(cod2, free))
    }
    (Lam(name1, body1, _, _, _), Lam(_, body2, _, _, _)) => {
      let free = make_free(name1)
      naive_def_eq(ctx, mctx, naive_open(body1, free), naive_open(body2, free))
    }
    (App(func1, spine1, _, _), App(func2, spine2, _, _)) => {
      if spine1.length() != spine2.length() {
        return false
      }
      if !naive_def_eq(ctx, mctx, func1, func2) {
        return false
      }
      for i in 0..<spine1.length() {
        if !naive_def_eq(ctx, mctx, spine1[i], spine2[i]) {
          return false
        }
      }
      true
    }
    // TODO: Not supporting eta-conversion for now
    _ => false
  }
}

///|
/// 弱首范式。对应 Java 版 `NaiveChecker.whnf`。
pub fn naive_whnf(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm {
  if !is_locally_closed(term) {
    abort("NaiveChecker.whnf: 项并非局部闭合: \{to_string(term)}")
  }

  match term {
    Univ(_) | Pi(_, _, _, _, _, _) | Lam(_, _, _, _, _) => term
    Meta(m) => {
      let entry = expect_meta(mctx, m)
      match entry.value {
        Some(v) => naive_whnf(ctx, mctx, v)
        None => term
      }
    }
    Ann(inner, _, _, _, _) => naive_whnf(ctx, mctx, inner)
    Var(Free(free), _) =>
      match ctx.lookup(free) {
        Some(entry) =>
          match entry.value {
            Some(v) => naive_whnf(ctx, mctx, v)
            None => term
          }
        None => term
      }
    Var(Bound(_), _) =>
      abort("NaiveChecker.whnf: 此处不应出现绑定变量")
    App(func, spine, _, _) => {
      let mut acc = naive_whnf(ctx, mctx, func)
      for i in 0..<spine.length() {
        match acc {
          Lam(_, body, _, _, _) =>
            acc = naive_whnf(ctx, mctx, naive_inst(body, spine[i]))
          _ => {
            let remaining : ReadOnlyArray[CoreTerm] = if i == 0 {
              spine
            } else {
              ReadOnlyArray::from_array(spine[i:])
            }
            return app_readonly_spine(acc, remaining)
          }
        }
      }
      acc
    }
  }
}

///|
/// 让 `NaiveChecker` 满足 `ITypeChecker`。
pub impl ITypeChecker for NaiveChecker with fn infer(
  self : NaiveChecker,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm raise @exc.TypeError {
  naive_infer(ctx, mctx, term)
}

///|
pub impl ITypeChecker for NaiveChecker with fn check(
  self : NaiveChecker,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
  ty : CoreTerm,
) -> Unit raise @exc.TypeError {
  naive_check(ctx, mctx, term, ty)
}

///|
pub impl ITypeChecker for NaiveChecker with fn whnf(
  self : NaiveChecker,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm {
  naive_whnf(ctx, mctx, term)
}

///|
pub impl ITypeChecker for NaiveChecker with fn def_eq(
  self : NaiveChecker,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term1 : CoreTerm,
  term2 : CoreTerm,
) -> Bool {
  naive_def_eq(ctx, mctx, term1, term2)
}
