///|
/// 燃料化代换。对应 Java 版 `Subst`：递归深度 ≤ `fuel` 时直接递归，
/// 超限时切换显式堆上栈（见 `subst_stack`）。
///
/// **剪枝约定**：通用 `subst` 的 `pred` 可能匹配自由名或内层绑定变量，
/// 故不启用 `looseBound` 剪枝；仅当 `pred` 只对满足 `dbi >= depth` 的
/// `Bound` 变量返回 `true` 时（`inst`/`instN`/`open`），内部才将
/// `prune` 设为 `true`。
#derive(@debug.Debug)
pub struct Subst {
  fuel : Int32
}

///|
/// 切换至显式堆上栈之前允许的最大递归调用深度（按嵌套层数计，而非节点总数）。
pub let default_fuel : Int32 = 128

///|
/// 全局默认实例。对应 Java 版 `Subst.Subst = new Subst(DEFAULT_FUEL)`。
pub let the_subst : Subst = { fuel: default_fuel, }

///|
pub fn Subst::fuel(self : Subst) -> Int32 {
  self.fuel
}

///|
pub fn make_subst(fuel : Int32) -> Subst {
  if fuel < 0 {
    abort("栈深度预算不能为负数: \{fuel}")
  }
  { fuel, }
}

///|
/// 实例化（燃料版）。对应 Java 版 `Subst.inst`。
pub fn inst(body : CoreTerm, image : CoreTerm) -> CoreTerm {
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) {
      match v {
        Var(Bound(dbi), _) => dbi == depth
        _ => false
      }
    },
    fn(_, _) { image },
    the_subst.fuel,
  )
}

///|
/// 多元实例化（燃料版）。对应 Java 版 `Subst.instN`。
pub fn inst_n(body : CoreTerm, images : Array[CoreTerm]) -> CoreTerm {
  let k = images.length()
  if k == 0 {
    return body
  }
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) {
      match v {
        Var(Bound(dbi), _) => dbi >= depth && dbi - depth < k
        _ => false
      }
    },
    fn(v, depth) {
      if v is Var(Bound(dbi), _) {
        images[dbi - depth]
      } else {
        abort("instN: pred 与 gen 不一致（内部错误）")
      }
    },
    the_subst.fuel,
  )
}

///|
/// 打开（燃料版）。对应 Java 版 `Subst.open`。
pub fn open(body : CoreTerm, free : FreeName) -> CoreTerm {
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) {
      match v {
        Var(Bound(dbi), _) => dbi == depth
        _ => false
      }
    },
    fn(v, _) { Var(Free(free), v.loc()) },
    the_subst.fuel,
  )
}

///|
/// 关闭（默认燃料版）。对应 Java 版 `Subst.close`。
pub fn subst_close_default(body : CoreTerm, free : FreeName) -> CoreTerm {
  subst_rec(
    body,
    0,
    false,
    fn(v, _) { hit_free(v, free) },
    fn(v, depth) { var_dbi(depth, v.loc()) },
    the_subst.fuel,
  )
}

///|
/// 自由名代换（燃料版）。
/// 对应 Java 版 `Subst.subst(body, free, image)`（经接口默认实现落到此通用路径）。
pub fn subst_free(
  body : CoreTerm,
  free : FreeName,
  image : CoreTerm,
) -> CoreTerm {
  subst_rec(
    body,
    0,
    false,
    fn(v, _) { hit_free(v, free) },
    fn(_, _) { image },
    the_subst.fuel,
  )
}

///|
/// 通用代换（燃料版）。对应 Java 版 `Subst.subst(body, pred, gen)`。
pub fn subst(
  body : CoreTerm,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  subst_rec(body, 0, false, pred, gen, the_subst.fuel)
}

///|
fn subst_rec(
  term : CoreTerm,
  depth : Int32,
  prune : Bool,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
  fuel : Int32,
) -> CoreTerm {
  if prune && term.loose_bound() <= depth {
    return term
  }

  match term {
    Var(_, _) => if pred(term, depth) { gen(term, depth) } else { term }
    Univ(_) => term
    Meta(_) => term
    _ if fuel <= 0 => subst_stack(term, depth, prune, pred, gen)
    Ann(term1, type1, loc, _, _) => {
      let new_term = subst_rec(term1, depth, prune, pred, gen, fuel - 1)
      let new_type = subst_rec(type1, depth, prune, pred, gen, fuel - 1)
      if physical_equal(new_term, term1) && physical_equal(new_type, type1) {
        term
      } else {
        ann(new_term, new_type, loc)
      }
    }
    Lam(var_name, body, loc, _, _) => {
      let new_body = subst_rec(body, depth + 1, prune, pred, gen, fuel - 1)
      if physical_equal(new_body, body) {
        term
      } else {
        lam(var_name, new_body, loc)
      }
    }
    App(func, spine, _, _) => {
      let new_func = subst_rec(func, depth, prune, pred, gen, fuel - 1)
      let mut new_args : Array[CoreTerm]? = None
      let mut i = 0
      for arg in spine {
        let new_arg = subst_rec(arg, depth, prune, pred, gen, fuel - 1)
        match new_args {
          Some(arr) => arr.push(new_arg)
          None =>
            if !physical_equal(new_arg, arg) {
              let arr : Array[CoreTerm] = Array::new(capacity=spine.length())
              for j in 0..<i {
                arr.push(spine[j])
              }
              arr.push(new_arg)
              new_args = Some(arr)
            }
        }
        i = i + 1
      }
      match new_args {
        None =>
          if physical_equal(new_func, func) {
            term
          } else {
            app_readonly_spine(new_func, spine)
          }
        Some(arr) => app_spine(new_func, arr)
      }
    }
    Pi(dom, cod, var_name, loc, _, _) => {
      let new_dom = subst_rec(dom, depth, prune, pred, gen, fuel - 1)
      let new_cod = subst_rec(cod, depth + 1, prune, pred, gen, fuel - 1)
      if physical_equal(new_dom, dom) && physical_equal(new_cod, cod) {
        term
      } else {
        pi(new_dom, new_cod, var_name, loc)
      }
    }
  }
}

///|
/// 显式栈版代换。对应 Java 版 `Subst.substStack`：
/// `enter` 帧下探子项，`exit` 帧合并结果；`results` 栈收集。
enum Cont {
  Enter(CoreTerm, Int32)
  Exit(CoreTerm, Int32)
}

///|
fn subst_stack(
  root : CoreTerm,
  initial_depth : Int32,
  prune : Bool,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  let stack : Array[Cont] = []
  let results : Array[CoreTerm] = []
  stack.push(Enter(root, initial_depth))

  while !stack.is_empty() {
    let cont = stack.pop().unwrap()
    let depth = match cont {
      Enter(_, d) | Exit(_, d) => d
    }

    match cont {
      Enter(term, _) if prune && term.loose_bound() <= depth =>
        results.push(term)
      Enter(term, depth) =>
        match term {
          Var(_, _) =>
            results.push(
              if pred(term, depth) {
                gen(term, depth)
              } else {
                term
              },
            )
          Univ(_) => results.push(term)
          Meta(_) => results.push(term)
          Ann(t1, ty, _, _, _) => {
            stack.push(Exit(term, depth))
            stack.push(Enter(ty, depth))
            stack.push(Enter(t1, depth))
          }
          Lam(_, body, _, _, _) => {
            stack.push(Exit(term, depth))
            stack.push(Enter(body, depth + 1))
          }
          App(func, spine, _, _) => {
            stack.push(Exit(term, depth))
            for j = spine.length() - 1; j >= 0; j = j - 1 {
              stack.push(Enter(spine[j], depth))
            }
            stack.push(Enter(func, depth))
          }
          Pi(dom, cod, _, _, _, _) => {
            stack.push(Exit(term, depth))
            stack.push(Enter(cod, depth + 1))
            stack.push(Enter(dom, depth))
          }
        }
      Exit(term, _) =>
        match term {
          Ann(_, _, loc, _, _) => {
            let new_type = results.pop().unwrap()
            let new_term = results.pop().unwrap()
            let (term1, type1) = match term {
              Ann(t1, ty, _, _, _) => (t1, ty)
              _ => abort("unreachable")
            }
            let same_term = physical_equal(new_term, term1)
            let same_type = physical_equal(new_type, type1)
            results.push(
              if same_term && same_type {
                term
              } else {
                ann(new_term, new_type, loc)
              },
            )
          }
          Lam(var_name, _, loc, _, _) => {
            let new_body = results.pop().unwrap()
            let body = match term {
              Lam(_, b, _, _, _) => b
              _ => abort("unreachable")
            }
            results.push(
              if physical_equal(new_body, body) {
                term
              } else {
                lam(var_name, new_body, loc)
              },
            )
          }
          App(_, spine, _, _) => {
            // results 栈顶为最后一个实参的结果，故逆序弹出并按原位写回
            let spine_size = spine.length()
            let mut arguments_changed = false
            let new_args : Array[CoreTerm] = Array::make(spine_size, univ_nil)
            for j = spine_size - 1; j >= 0; j = j - 1 {
              let item = results.pop().unwrap()
              if !physical_equal(item, spine[j]) {
                arguments_changed = true
              }
              new_args[j] = item
            }

            let new_func = results.pop().unwrap()
            let func = match term {
              App(f, _, _, _) => f
              _ => abort("unreachable")
            }
            // 实参未变时复用原 spine（结构共享）
            results.push(
              if physical_equal(new_func, func) && !arguments_changed {
                term
              } else if arguments_changed {
                app_spine(new_func, new_args)
              } else {
                app_readonly_spine(new_func, spine)
              },
            )
          }
          Pi(_, _, var_name, loc, _, _) => {
            let new_cod = results.pop().unwrap()
            let new_dom = results.pop().unwrap()
            let (dom, cod) = match term {
              Pi(d, c, _, _, _, _) => (d, c)
              _ => abort("unreachable")
            }
            let same_dom = physical_equal(new_dom, dom)
            let same_cod = physical_equal(new_cod, cod)
            results.push(
              if same_dom && same_cod {
                term
              } else {
                pi(new_dom, new_cod, var_name, loc)
              },
            )
          }
          Var(_, _) | Univ(_) | Meta(_) => abort("unreachable")
        }
    }
  }

  if results.length() != 1 {
    abort("substStack: results.size() != 1")
  }
  return results.pop().unwrap()
}

///|
/// 让 `Subst` 满足 `ISubst`。对应 Java 版 `record Subst implements ISubst`。
pub impl ISubst for Subst with fn subst(
  self : Subst,
  body : CoreTerm,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  subst_rec(body, 0, false, pred, gen, self.fuel)
}

///|
/// 参数化燃料的实例化（启用 `looseBound` 剪枝）。
/// 对应 Java 版 `Subst#inst`（各 `fuel` 预算共用同一实现）。
pub fn subst_inst(s : Subst, body : CoreTerm, image : CoreTerm) -> CoreTerm {
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) { hit_dbi_eq(v, depth) },
    fn(_, _) { image },
    s.fuel,
  )
}

///|
/// 参数化燃料的多元实例化（启用 `looseBound` 剪枝）。
/// 对应 Java 版 `Subst#instN`。
pub fn subst_inst_n(
  s : Subst,
  body : CoreTerm,
  images : Array[CoreTerm],
) -> CoreTerm {
  let k = images.length()
  if k == 0 {
    return body
  }
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) {
      match v {
        Var(Bound(dbi), _) => dbi >= depth && dbi - depth < k
        _ => false
      }
    },
    fn(v, depth) {
      if v is Var(Bound(dbi), _) {
        images[dbi - depth]
      } else {
        abort("instN: pred 与 gen 不一致（内部错误）")
      }
    },
    s.fuel,
  )
}

///|
/// 参数化燃料的打开（启用 `looseBound` 剪枝）。对应 Java 版 `Subst#open`。
pub fn subst_open(s : Subst, body : CoreTerm, free : FreeName) -> CoreTerm {
  subst_rec(
    body,
    0,
    true,
    fn(v, depth) { hit_dbi_eq(v, depth) },
    fn(v, _) { Var(Free(free), v.loc()) },
    s.fuel,
  )
}

///|
/// 参数化燃料的关闭（不剪枝）。对应 Java 版 `Subst#close`。
pub fn subst_close(s : Subst, body : CoreTerm, free : FreeName) -> CoreTerm {
  subst_rec(
    body,
    0,
    false,
    fn(v, _) { hit_free(v, free) },
    fn(v, depth) { var_dbi(depth, v.loc()) },
    s.fuel,
  )
}

///|
/// 参数化燃料的自由名代换（不剪枝）。
/// 对应 Java 版 `Subst#subst(body, free, image)`。
pub fn subst_free_image(
  s : Subst,
  body : CoreTerm,
  free : FreeName,
  image : CoreTerm,
) -> CoreTerm {
  subst_rec(
    body,
    0,
    false,
    fn(v, _) { hit_free(v, free) },
    fn(_, _) { image },
    s.fuel,
  )
}

///|
/// 参数化燃料的通用代换（不剪枝）。对应 Java 版 `Subst#subst(body, pred, gen)`。
pub fn subst_with(
  s : Subst,
  body : CoreTerm,
  pred : (CoreTerm, Int32) -> Bool,
  gen : (CoreTerm, Int32) -> CoreTerm,
) -> CoreTerm {
  subst_rec(body, 0, false, pred, gen, s.fuel)
}
