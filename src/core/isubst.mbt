///|
/// 代换接口。对应 Java 版 `ISubst`。
///
/// MoonBit 的 trait 目前不支持任意默认方法体（只支持 `= _` 委托），
/// 故 Java 版接口的默认方法（`inst`/`instN`/`open`/`close`/`subst(body, free, image)`）
/// 在此改写为带 `ISubst` 约束的泛型函数（`isubst_*` 前缀），语义与 Java 版
/// 的默认实现一致：均组合核心方法 `subst(body, pred, gen)`。
pub trait ISubst {
  ///| 通用代换：`pred(var, depth)` 判定变量是否命中，`gen(var, depth)` 产出替换项。
  fn subst(
    Self,
    body : CoreTerm,
    pred : (CoreTerm, Int32) -> Bool,
    gen : (CoreTerm, Int32) -> CoreTerm,
  ) -> CoreTerm
}

///|
/// `Bound(dbi)` 是否等于 `depth`。
fn hit_dbi_eq(v : CoreTerm, depth : Int32) -> Bool {
  match v {
    Var(Bound(dbi), _) => dbi == depth
    _ => false
  }
}

///|
/// 自由名命中判定（按 `id`，与 Java 版引用相等对应）。
fn hit_free(v : CoreTerm, free : FreeName) -> Bool {
  match v {
    Var(Free(f), _) => f.id == free.id
    _ => false
  }
}

///|
/// 接口语义的实例化。对应 Java 版 `ISubst.inst`。
pub fn[ST : ISubst] isubst_inst(
  st : ST,
  body : CoreTerm,
  image : CoreTerm,
) -> CoreTerm {
  st.subst(body, fn(v, depth) { hit_dbi_eq(v, depth) }, fn(_, _) { image })
}

///|
/// 接口语义的多元实例化。对应 Java 版 `ISubst.instN`。
pub fn[ST : ISubst] isubst_inst_n(
  st : ST,
  body : CoreTerm,
  images : Array[CoreTerm],
) -> CoreTerm {
  let k = images.length()
  if k == 0 {
    return body
  }
  st.subst(
    body,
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
  )
}

///|
/// 接口语义的打开。对应 Java 版 `ISubst.open`。
pub fn[ST : ISubst] isubst_open(
  st : ST,
  body : CoreTerm,
  free : FreeName,
) -> CoreTerm {
  st.subst(body, fn(v, depth) { hit_dbi_eq(v, depth) }, fn(v, _) {
    Var(Free(free), v.loc())
  })
}

///|
/// 接口语义的关闭。对应 Java 版 `ISubst.close`。
pub fn[ST : ISubst] isubst_close(
  st : ST,
  body : CoreTerm,
  free : FreeName,
) -> CoreTerm {
  st.subst(body, fn(v, _) { hit_free(v, free) }, fn(v, depth) {
    var_dbi(depth, v.loc())
  })
}

///|
/// 接口语义的自由名代换。
/// 对应 Java 版 `ISubst.subst(body, free, image)`。
pub fn[ST : ISubst] isubst_subst_free(
  st : ST,
  body : CoreTerm,
  free : FreeName,
  image : CoreTerm,
) -> CoreTerm {
  st.subst(body, fn(v, _) { hit_free(v, free) }, fn(_, _) { image })
}
