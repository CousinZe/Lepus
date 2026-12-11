///|
/// 朴素代换（参照实现）。对应 Java 版 `NaiveSubst`：无剪枝、无燃料直接递归，
/// 总是重建结点。与 `Subst` 在同一用例集上应产出相等结果（结构性）。

///|
pub enum NaiveSubst {
  Naive
}

///|
/// 全局唯一实例。对应 Java 版 `enum NaiveSubst { NaiveSubst }`。
pub let naive_subst_instance : NaiveSubst = Naive

///|
/// 通用代换。对应 Java 版 `NaiveSubst.subst`。
pub fn naive_subst(
  body : CoreTerm,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  naive_subst_rec(body, 0, pred, gen)
}

///|
fn naive_subst_rec(
  term : CoreTerm,
  depth : Int32,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  match term {
    Var(_, _) => if pred(term, depth) { gen(term, depth) } else { term }
    Univ(_) => term
    Meta(_) => term
    Ann(term1, type1, loc, _, _) =>
      ann(
        naive_subst_rec(term1, depth, pred, gen),
        naive_subst_rec(type1, depth, pred, gen),
        loc,
      )
    Lam(var_name, body, loc, _, _) =>
      lam(var_name, naive_subst_rec(body, depth + 1, pred, gen), loc)
    App(func, spine, _, _) => {
      let new_func = naive_subst_rec(func, depth, pred, gen)
      let new_spine : Array[CoreTerm] = Array::new(capacity=spine.length())
      for a in spine {
        new_spine.push(naive_subst_rec(a, depth, pred, gen))
      }
      app_spine(new_func, new_spine)
    }
    Pi(dom, cod, var_name, loc, _, _) =>
      pi(
        naive_subst_rec(dom, depth, pred, gen),
        naive_subst_rec(cod, depth + 1, pred, gen),
        var_name,
        loc,
      )
  }
}

///|
/// 让 `NaiveSubst` 满足 `ISubst`。
pub impl ISubst for NaiveSubst with fn subst(
  self : NaiveSubst,
  body : CoreTerm,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  naive_subst(body, pred, gen)
}

///|
/// 朴素打开。对应 Java 版 `NaiveSubst.open(body, free)`。
pub fn naive_open(body : CoreTerm, free : FreeName) -> CoreTerm {
  isubst_open(naive_subst_instance, body, free)
}

///|
/// 朴素实例化。对应 Java 版 `NaiveSubst.inst(body, image)`。
pub fn naive_inst(body : CoreTerm, image : CoreTerm) -> CoreTerm {
  isubst_inst(naive_subst_instance, body, image)
}

///|
/// 朴素多元实例化。对应 Java 版 `NaiveSubst.instN(body, images)`。
pub fn naive_inst_n(body : CoreTerm, images : Array[CoreTerm]) -> CoreTerm {
  isubst_inst_n(naive_subst_instance, body, images)
}
