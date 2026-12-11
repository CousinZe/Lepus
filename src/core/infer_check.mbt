///|
/// 燃料化类型检查器。对应 Java 版 `InferCheck`（enum 单例）：
/// `whnf` 一趟代换尽可能多地消费直接嵌套的 λ，`defEq` 用显式栈，
/// 代换一律走燃料版 `Subst`。
///
/// Java 版的 `infer`/`check` 仍是 `UnsupportedOperationException`，此处保持一致。
pub enum InferCheck {
  InferCheck
}

///|
/// 全局唯一实例。对应 Java 版 `InferCheck.InferCheck`。
pub let infer_check : InferCheck = InferCheck

///|
/// 推断类型。对应 Java 版 `InferCheck.infer`（Java 版仍抛
/// `UnsupportedOperationException`，此处保持一致）。
pub fn ic_infer(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm raise @exc.TypeError {
  ignore(ctx)
  ignore(mctx)
  ignore(term)
  abort("InferCheck.infer: UnsupportedOperationException")
}

///|
/// 依类型检查。对应 Java 版 `InferCheck.check`（Java 版仍抛
/// `UnsupportedOperationException`，此处保持一致）。
pub fn ic_check(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
  ty : CoreTerm,
) -> Unit raise @exc.TypeError {
  ignore(ctx)
  ignore(mctx)
  ignore(term)
  ignore(ty)
  abort("InferCheck.check: UnsupportedOperationException")
}

///|
/// 定义相等。对应 Java 版 `InferCheck.defEq`（显式栈，不支持 η 转换）。
pub fn ic_def_eq(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term1 : CoreTerm,
  term2 : CoreTerm,
) -> Bool {
  let closed1 = is_locally_closed(term1)
  let closed2 = is_locally_closed(term2)
  if !closed1 || !closed2 {
    abort("InferCheck.defEq: 项并非局部闭合")
  }

  let stack : Array[(CoreTerm, CoreTerm)] = [(term1, term2)]

  while !stack.is_empty() {
    let pair = stack.pop().unwrap()
    let t1 = pair.0
    let t2 = pair.1
    if physical_equal(t1, t2) || congruent_by_identity(t1, t2) {
      continue
    }

    let w1 = ic_whnf(ctx, mctx, t1)
    let w2 = ic_whnf(ctx, mctx, t2)
    if physical_equal(w1, w2) {
      continue
    }

    match (w1, w2) {
      (Univ(_), Univ(_)) => ()
      // 未解元变量按对象身份判等（`MetaData.id` 全局唯一）
      (Meta(m1), Meta(m2)) => if m1.id != m2.id { return false }
      (Var(Free(f1), _), Var(Free(f2), _)) => if f1.id != f2.id { return false }
      (Pi(dom1, cod1, name1, _, _, _), Pi(dom2, cod2, name2, _, _, _)) => {
        if !physical_equal(cod1, cod2) {
          let free = make_free(name1.unwrap_or(name2.unwrap_or("x")))
          stack.push((open(cod1, free), open(cod2, free)))
        }
        stack.push((dom1, dom2))
      }
      (Lam(name1, body1, _, _, _), Lam(_, body2, _, _, _)) =>
        if !physical_equal(body1, body2) {
          let free = make_free(name1)
          stack.push((open(body1, free), open(body2, free)))
        }
      // whnf 之后首项已是刚性的，故两应用相等当且仅当首项与各实参逐一相等
      (App(func1, spine1, _, _), App(func2, spine2, _, _)) => {
        if spine1.length() != spine2.length() {
          return false
        }
        let head1_is_var = func1 is Var(_, _)
        let head2_is_var = func2 is Var(_, _)
        let heads_are_plain_vars = head1_is_var && head2_is_var
        if heads_are_plain_vars && !same_free_var(func1, func2) {
          return false
        }

        for i = spine1.length() - 1; i >= 0; i = i - 1 {
          stack.push((spine1[i], spine2[i]))
        }
        if !heads_are_plain_vars {
          stack.push((func1, func2))
        }
      }
      // TODO: Not supporting eta-conversion for now
      _ => return false
    }
  }

  return true
}

///|
/// 首项相同且实参逐一引用相同时，按合流性直接判等，无需规约。
/// 对应 Java 版 `InferCheck.congruentByIdentity`。
fn congruent_by_identity(t1 : CoreTerm, t2 : CoreTerm) -> Bool {
  match (t1, t2) {
    (App(func1, spine1, _, _), App(func2, spine2, _, _)) => {
      if !physical_equal(func1, func2) && !same_free_var(func1, func2) {
        return false
      }
      if physical_equal(spine1, spine2) {
        return true
      }
      if spine1.length() != spine2.length() {
        return false
      }
      for i in 0..<spine1.length() {
        if !physical_equal(spine1[i], spine2[i]) {
          return false
        }
      }
      true
    }
    _ => false
  }
}

///|
fn same_free_var(t1 : CoreTerm, t2 : CoreTerm) -> Bool {
  match (t1, t2) {
    (Var(Free(f1), _), Var(Free(f2), _)) => f1.id == f2.id
    _ => false
  }
}

///|
/// 剥离至多 `max_k` 层直接嵌套的 λ，返回 `(最内层体, 实际层数)`。
fn peel_lams(body : CoreTerm, max_k : Int32) -> (CoreTerm, Int32) {
  let mut current = body
  let mut k = 1
  while k < max_k {
    match current {
      Lam(_, inner, _, _, _) => {
        current = inner
        k = k + 1
      }
      _ => break
    }
  }
  (current, k)
}

///|
/// 弱首范式。对应 Java 版 `InferCheck.whnf`。
pub fn ic_whnf(
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm {
  if !is_locally_closed(term) {
    abort("InferCheck.whnf: 项并非局部闭合: \{to_string(term)}")
  }

  match term {
    Lam(_, _, _, _, _) | Pi(_, _, _, _, _, _) | Univ(_) => return term
    _ => ()
  }

  let mut focus = term
  // 待消费实参逆序存放，下一个要消费的位于末尾
  let args : Array[CoreTerm] = Array::new()
  let mut reduced = false

  while true {
    match focus {
      Ann(inner, _, _, _, _) => {
        reduced = true
        focus = inner
      }
      App(func, spine, _, _) => {
        for i = spine.length() - 1; i >= 0; i = i - 1 {
          args.push(spine[i])
        }
        focus = func
      }
      Lam(_, body0, _, _, _) => {
        if args.is_empty() {
          break
        }

        // 一趟代换尽可能多地消费直接嵌套的 λ
        let (body, k) = peel_lams(body0, args.length())

        if k == 1 {
          focus = inst(body, args.pop().unwrap())
        } else {
          let taken = take_range(args, args.length() - k, k)
          for i = 0; i < k; i = i + 1 {
            ignore(args.pop())
          }
          focus = inst_n(body, taken)
        }
        reduced = true
      }
      Var(Free(free), _) =>
        match ctx.lookup(free) {
          Some(entry) =>
            match entry.value {
              Some(v) => {
                reduced = true
                focus = v
              }
              None => break
            }
          None => break
        }
      Meta(m) => {
        let entry = expect_meta(mctx, m)
        match entry.value {
          Some(v) => {
            reduced = true
            focus = v
          }
          None => break
        }
      }
      Pi(_, _, _, _, _, _) | Univ(_) => break
      Var(Bound(_), _) =>
        abort("InferCheck.whnf: 此处不应出现绑定变量")
    }
  }

  if !reduced {
    return term
  }

  if args.is_empty() {
    return focus
  }

  app_spine(focus, reversed(args))
}

///|
/// 让 `InferCheck` 满足 `ITypeChecker`。
pub impl ITypeChecker for InferCheck with fn infer(
  self : InferCheck,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm raise @exc.TypeError {
  ic_infer(ctx, mctx, term)
}

///|
pub impl ITypeChecker for InferCheck with fn check(
  self : InferCheck,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
  ty : CoreTerm,
) -> Unit raise @exc.TypeError {
  ic_check(ctx, mctx, term, ty)
}

///|
pub impl ITypeChecker for InferCheck with fn whnf(
  self : InferCheck,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term : CoreTerm,
) -> CoreTerm {
  ic_whnf(ctx, mctx, term)
}

///|
pub impl ITypeChecker for InferCheck with fn def_eq(
  self : InferCheck,
  ctx : LocalContext,
  mctx : &IMetaContextRead,
  term1 : CoreTerm,
  term2 : CoreTerm,
) -> Bool {
  ic_def_eq(ctx, mctx, term1, term2)
}
