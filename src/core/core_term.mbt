///|
/// 核心项。对应 Java 版 `CoreTerm`。
///
/// Java record 缓存的 `looseBound`/`hasMeta` 在此作为变体构造器的字段保存，
/// 只能经下方的智能构造器（`ann`/`var`/`meta`/`lam`/`app`/`pi`/`univ`）创建
/// `Ann`/`Lam`/`App`/`Pi` 变体。
#derive(@debug.Debug)
pub enum CoreTerm {
  /// (term, type, loc, looseBound, hasMeta)
  Ann(CoreTerm, CoreTerm, @source.SourceLoc, Int32, Bool)
  /// (name, loc)
  Var(Name, @source.SourceLoc)
  /// 元变量（对象身份）；包装于 `MetaData`
  Meta(MetaData)
  /// (varName, body, loc, looseBound, hasMeta)
  Lam(String, CoreTerm, @source.SourceLoc, Int32, Bool)
  /// (func, spine, looseBound, hasMeta)；`func` 不是 `App`，`spine` 非空且不可变
  App(CoreTerm, ReadOnlyArray[CoreTerm], Int32, Bool)
  /// (dom, cod, varName, loc, looseBound, hasMeta)
  Pi(CoreTerm, CoreTerm, String?, @source.SourceLoc, Int32, Bool)
  /// (loc)
  Univ(@source.SourceLoc)
}

///|
/// 元变量数据。对应 Java 版 `CoreTerm.Meta`（`@ObjectIdentity`）：以全局单调
/// 计数器 `id` 替代对象身份。打印为 `?{name}` 加下标 `n`。
#derive(@debug.Debug)
pub struct MetaData {
  id : Int32
  name : String
  n : Int32
  loc : @source.SourceLoc
}

///|
/// 全局单调计数器。
let meta_counter : Ref[Int32] = { val: 0, }

///|
pub fn MetaData::name(self : MetaData) -> String {
  self.name
}

///|
pub fn MetaData::n(self : MetaData) -> Int32 {
  self.n
}

///|
pub fn MetaData::id(self : MetaData) -> Int32 {
  self.id
}

///|
pub fn MetaData::loc(self : MetaData) -> @source.SourceLoc {
  self.loc
}

///|
/// 元变量按 `id` 判等与哈希（对象身份语义）。
pub impl Eq for MetaData with fn equal(a : MetaData, b : MetaData) -> Bool {
  a.id == b.id
}

///|
pub impl Hash for MetaData with fn hash_combine(
  self : MetaData,
  hasher : Hasher,
) -> Unit {
  hasher.combine_int(self.id)
}

///|
/// 与 Java 版一致：打印 `?{name}` 加下标 `n`。
pub impl Show for MetaData with fn to_string(self : MetaData) -> String {
  @util.subscript_num("?\{self.name}", self.n)
}

///|
pub extend MetaData with Show::{to_string}

///|
/// 最外层未绑定变量的个数。对应 Java 版 `looseBound()`。
pub fn CoreTerm::loose_bound(self : CoreTerm) -> Int32 {
  match self {
    Ann(_, _, _, bound, _) => bound
    Var(name, _) =>
      match name {
        Bound(dbi) => dbi + 1
        Free(_) => 0
      }
    Meta(_) => 0
    Lam(_, _, _, bound, _) => bound
    App(_, _, bound, _) => bound
    Pi(_, _, _, _, bound, _) => bound
    Univ(_) => 0
  }
}

///|
/// 是否含元变量。对应 Java 版 `hasMeta()`。
pub fn CoreTerm::has_meta(self : CoreTerm) -> Bool {
  match self {
    Ann(_, _, _, _, hasMeta) => hasMeta
    Var(_, _) => false
    Meta(_) => true
    Lam(_, _, _, _, hasMeta) => hasMeta
    App(_, _, _, hasMeta) => hasMeta
    Pi(_, _, _, _, _, hasMeta) => hasMeta
    Univ(_) => false
  }
}

///|
/// 常量项 `Type`（位于 `SourceLoc::nil`）。对应 Java 版 `CoreTerm.UNIV`。
pub let univ_nil : CoreTerm = Univ(@source.nil_sentinel())

///|
/// 智能构造器。对应 Java 版 `CoreTerm.ann(term, type, loc)`。
pub fn ann(
  term : CoreTerm,
  type__ : CoreTerm,
  loc : @source.SourceLoc,
) -> CoreTerm {
  let looseBound = if term.loose_bound() > type__.loose_bound() {
    term.loose_bound()
  } else {
    type__.loose_bound()
  }
  Ann(term, type__, loc, looseBound, term.has_meta() || type__.has_meta())
}

///|
/// 智能构造器。对应 Java 版 `CoreTerm.var(name, loc)`。
pub fn var_of(name : Name, loc : @source.SourceLoc) -> CoreTerm {
  Var(name, loc)
}

///|
/// 智能构造器。对应 Java 版 `CoreTerm.var(dbi, loc)`。
pub fn var_dbi(dbi : Int32, loc : @source.SourceLoc) -> CoreTerm {
  Var(make_bound(dbi), loc)
}

///|
/// 分配新的元变量数据（对象身份 fresher，全局单调 `id`）。
pub fn new_meta_data(
  name : String,
  n : Int32,
  loc : @source.SourceLoc,
) -> MetaData {
  let id = meta_counter.val
  meta_counter.val = id + 1
  { id, name, n, loc, }
}

///|
/// 构造元变量。对应 Java 版 `CoreTerm.meta(name, n, loc)`（对象身份 fresher）。
pub fn meta(name : String, n : Int32, loc : @source.SourceLoc) -> CoreTerm {
  Meta(new_meta_data(name, n, loc))
}

///|
/// 由既有 `MetaData` 构造元变量项。
/// `CoreTerm` 的构造器对包外只读，故繁饰器等跨包调用方经此工厂构造。
pub fn meta_of(m : MetaData) -> CoreTerm {
  Meta(m)
}

///|
/// 智能构造器。对应 Java 版 `CoreTerm.lam(varName, body, loc)`。
pub fn lam(
  var_name : String,
  body : CoreTerm,
  loc : @source.SourceLoc,
) -> CoreTerm {
  let body_bound = if body.loose_bound() - 1 > 0 {
    body.loose_bound() - 1
  } else {
    0
  }
  Lam(var_name, body, loc, body_bound, body.has_meta())
}

///|
/// 二元智能构造器。对应 Java 版 `CoreTerm.app(func, arg)`。
pub fn app(func : CoreTerm, arg : CoreTerm) -> CoreTerm {
  match func {
    App(func1, spine, bound, hasMeta) => {
      let len = spine.length()
      let new_spine = ReadOnlyArray::makei(len + 1, i => {
        if i < len {
          spine[i]
        } else {
          arg
        }
      })
      let newBound = if bound > arg.loose_bound() {
        bound
      } else {
        arg.loose_bound()
      }
      App(func1, new_spine, newBound, hasMeta || arg.has_meta())
    }
    _ =>
      App(
        func,
        [arg],
        if func.loose_bound() > arg.loose_bound() {
          func.loose_bound()
        } else {
          arg.loose_bound()
        },
        func.has_meta() || arg.has_meta(),
      )
  }
}

///|
/// 多元智能构造器。复制实参以隔离调用方的后续修改，实参为空则原样返回。
pub fn app_spine(func : CoreTerm, spine : Array[CoreTerm]) -> CoreTerm {
  if spine.is_empty() {
    return func
  }
  app_readonly_spine(func, ReadOnlyArray::from_array(spine[:]))
}

///|
/// 复用已保存的不可变实参序列，首项也是应用时将两组实参合并。
fn app_readonly_spine(
  func : CoreTerm,
  spine : ReadOnlyArray[CoreTerm],
) -> CoreTerm {
  if spine.is_empty() {
    return func
  }

  let (func, spine) = match func {
    App(head, prefix, _, _) => {
      let len = prefix.length()
      let merged = ReadOnlyArray::makei(len + spine.length(), i => {
        if i < len {
          prefix[i]
        } else {
          spine[i - len]
        }
      })
      (head, merged)
    }
    _ => (func, spine)
  }

  let mut spine_bound = 0
  let mut has_meta = func.has_meta()
  for a in spine {
    if a.loose_bound() > spine_bound {
      spine_bound = a.loose_bound()
    }
    if a.has_meta() {
      has_meta = true
    }
  }

  let func_bound = func.loose_bound()
  App(
    func,
    spine,
    if func_bound > spine_bound {
      func_bound
    } else {
      spine_bound
    },
    has_meta,
  )
}

///|
/// 智能构造器。对应 Java 版 `CoreTerm.pi(domain, codomain, varName, loc)`。
pub fn pi(
  domain : CoreTerm,
  codomain : CoreTerm,
  var_name : String?,
  loc : @source.SourceLoc,
) -> CoreTerm {
  let cod_bound = if codomain.loose_bound() - 1 > 0 {
    codomain.loose_bound() - 1
  } else {
    0
  }
  let dom_bound = domain.loose_bound()
  Pi(
    domain,
    codomain,
    var_name,
    loc,
    if dom_bound > cod_bound {
      dom_bound
    } else {
      cod_bound
    },
    domain.has_meta() || codomain.has_meta(),
  )
}

///|
/// 构造器。对应 Java 版 `CoreTerm.univ(loc)`。
pub fn univ(loc : @source.SourceLoc) -> CoreTerm {
  Univ(loc)
}

///|
/// 源位置。对应 Java 版各 record 的 `loc()`；`App` 取首项位置。
pub fn CoreTerm::loc(self : CoreTerm) -> @source.SourceLoc {
  match self {
    Var(_, loc) => loc
    Meta(m) => m.loc
    Univ(loc) => loc
    Ann(_, _, loc, _, _) => loc
    Lam(_, _, loc, _, _) => loc
    App(func, _, _, _) => func.loc()
    Pi(_, _, _, loc, _, _) => loc
  }
}

///|

///|
/// 是否局部闭合（不出现越界的绑定变量）。对应 Java 版 `CoreTerm.isLocallyClosed`，
/// 显式栈替代递归。
pub fn is_locally_closed(term : CoreTerm) -> Bool {
  /// (term, depth)
  let stack : Array[(CoreTerm, Int32)] = [(term, 0)]

  while !stack.is_empty() {
    let (this_term, depth) = stack.pop().unwrap()
    match this_term {
      Var(name, _) =>
        match name {
          Bound(dbi) => if dbi >= depth { return false }
          Free(_) => ()
        }
      Ann(t, ty, _, _, _) => {
        stack.push((t, depth))
        stack.push((ty, depth))
      }
      Lam(_, body, _, _, _) => stack.push((body, depth + 1))
      App(func, spine, _, _) => {
        stack.push((func, depth))
        for arg in spine {
          stack.push((arg, depth))
        }
      }
      Pi(dom, cod, _, _, _, _) => {
        stack.push((dom, depth))
        stack.push((cod, depth + 1))
      }
      Univ(_) | Meta(_) => ()
    }
  }

  return true
}

///|
/// 结构相等（元变量按身份，即 `id`）。对应 Java 版 `CoreTerm.equals(term1, obj)`，
/// 显式栈替代递归。
pub impl Eq for CoreTerm with fn equal(term1 : CoreTerm, term2 : CoreTerm) -> Bool {
  if physical_equal(term1, term2) {
    return true
  }
  let lbneq = term1.loose_bound() != term2.loose_bound()
  let hmneq = term1.has_meta() != term2.has_meta()
  if lbneq || hmneq {
    return false
  }
  match term1 {
    Univ(_) =>
      match term2 {
        Univ(_) => return true
        _ => return false
      }
    Var(n1, _) =>
      match term2 {
        Var(n2, _) => if n1 != n2 { return false } else { return true }
        _ => return false
      }
    _ => ()
  }

  let stack : Array[CoreTerm] = [term1, term2]

  while !stack.is_empty() {
    let t2 = stack.pop().unwrap()
    let t1 = stack.pop().unwrap()
    if physical_equal(t1, t2) {
      continue
    }
    if t1.loose_bound() != t2.loose_bound() || t1.has_meta() != t2.has_meta() {
      return false
    }

    match t1 {
      Univ(_) =>
        match t2 {
          Univ(_) => ()
          _ => return false
        }
      Var(n1, _) =>
        match t2 {
          Var(n2, _) => if n1 != n2 { return false }
          _ => return false
        }
      Meta(m1) =>
        match t2 {
          Meta(m2) => if m1 != m2 { return false }
          _ => return false
        }
      Ann(term11, type1, _, _, _) =>
        match t2 {
          Ann(term12, type2, _, _, _) => {
            stack.push(type1)
            stack.push(type2)
            stack.push(term11)
            stack.push(term12)
          }
          _ => return false
        }
      Lam(name1, body1, _, _, _) =>
        match t2 {
          Lam(name2, body2, _, _, _) => {
            if name1 != name2 {
              return false
            }
            stack.push(body1)
            stack.push(body2)
          }
          _ => return false
        }
      App(func1, spine11, _, _) =>
        match t2 {
          App(func2, spine22, _, _) => {
            if !physical_equal(spine11, spine22) {
              if spine11.length() != spine22.length() {
                return false
              }
              for i in 0..<spine11.length() {
                stack.push(spine11[i])
                stack.push(spine22[i])
              }
            }
            stack.push(func1)
            stack.push(func2)
          }
          _ => return false
        }
      Pi(dom1, cod1, name1, _, _, _) =>
        match t2 {
          Pi(dom2, cod2, name2, _, _, _) => {
            if name1 != name2 {
              return false
            }
            stack.push(cod1)
            stack.push(cod2)
            stack.push(dom1)
            stack.push(dom2)
          }
          _ => return false
        }
    }
  }

  return true
}

///|
/// 哈希。对应 Java 版 `CoreTerm.hashCode(term)`（元变量以 `id` 替代
/// `System.identityHashCode`），显式栈替代递归。
pub impl Hash for CoreTerm with fn hash_combine(
  term : CoreTerm,
  hasher : Hasher,
) -> Unit {
  hasher.combine_int(core_term_hash(term))
}

///|
fn core_term_hash(term : CoreTerm) -> Int32 {
  match term {
    Univ(_) => return 31 + 1
    Var(name, _) => return 31 * (31 + 2) + hash_name(name)
    _ => ()
  }

  let mut hash = 1
  let stack : Array[CoreTerm] = [term]

  while !stack.is_empty() {
    match stack.pop().unwrap() {
      Univ(_) => hash = 31 * hash + 1
      Var(name, _) => {
        hash = 31 * hash + 2
        hash = 31 * hash + hash_name(name)
      }
      Meta(m) => {
        hash = 31 * hash + 7
        hash = 31 * hash + m.id
      }
      Ann(term_a, ty_a, _, bound, _) => {
        hash = 31 * hash + 3
        hash = 31 * hash + bound
        stack.push(ty_a)
        stack.push(term_a)
      }
      Lam(var_name, body, _, bound, _) => {
        hash = 31 * hash + 4
        hash = 31 * hash + java_string_hash(var_name)
        hash = 31 * hash + bound
        stack.push(body)
      }
      App(func, spine, bound, _) => {
        hash = 31 * hash + 5
        hash = 31 * hash + spine.length()
        hash = 31 * hash + bound
        for i = spine.length() - 1; i >= 0; i = i - 1 {
          stack.push(spine[i])
        }
        stack.push(func)
      }
      Pi(dom, cod, var_name, _, bound, _) => {
        let vh = match var_name {
          Some(n) => java_string_hash(n)
          None => 0
        }
        hash = 31 * hash + 6
        hash = 31 * hash + vh
        hash = 31 * hash + bound
        stack.push(cod)
        stack.push(dom)
      }
    }
  }

  return hash
}

///|
/// 与 `java.lang.String.hashCode` 一致的哈希（`s[0]*31^(n-1) + … + s[n-1]`），
/// 使核心项的哈希值与 Java 版可预测断言对齐。
fn java_string_hash(s : String) -> Int32 {
  let mut hash = 0
  for i = 0; i < s.length(); i = i + 1 {
    hash = 31 * hash + UInt16::to_int(s[i])
  }
  hash
}

///|
fn hash_name(name : Name) -> Int32 {
  match name {
    Free(f) => f.id
    Bound(dbi) => dbi
  }
}

///|
/// 打印。对应 Java 版 `CoreTerm.toString(term)`（默认燃料 256）。
pub fn to_string(term : CoreTerm) -> String {
  to_string_with_fuel(term, 256)
}

///|
/// 带燃料上限的打印。对应 Java 版 `CoreTerm.toString(term, fuel)`。
pub fn to_string_with_fuel(term : CoreTerm, fuel : Int32) -> String {
  let sb = StringBuilder()
  let var_names : Array[String?] = []
  pp(term, sb, var_names, fuel)
  sb.to_string()
}

///|
fn pp(
  term : CoreTerm,
  sb : StringBuilder,
  var_names : Array[String?],
  fuel : Int32,
) -> Unit {
  match term {
    Univ(_) => sb.write_string("Type")
    Meta(m) => sb.write_string(m.to_string())
    Var(Free(free), _) => sb.write_string(free.name)
    Var(Bound(dbi), _) =>
      if dbi < var_names.length() {
        let name = var_names[var_names.length() - 1 - dbi]
        match name {
          Some(n) => sb.write_string(n)
          None => sb.write_string(@util.subscript_num("\u{1D43B}", dbi))
        }
      } else {
        sb.write_string(@util.subscript_num("\u{1D43B}", dbi))
      }
    Lam(_, _, _, _, _)
    | App(_, _, _, _)
    | Pi(_, _, _, _, _, _)
    | Ann(_, _, _, _, _) if fuel <= 0 => sb.write_char('…')
    Lam(varName, body, _, _, _) => {
      sb.write_char('λ')
      sb.write_string(varName)
      sb.write_string(". ")
      var_names.push(Some(varName))
      pp(body, sb, var_names, fuel - 1)
      let _ = var_names.pop()
    }
    App(func, spine, _, _) => {
      let paren_func = is_lam_pi_ann(func)
      pp_paren(func, paren_func, sb, var_names, fuel - 1)
      for arg in spine {
        sb.write_char(' ')
        let paren_arg = is_arg_needs_paren(arg)
        pp_paren(arg, paren_arg, sb, var_names, fuel - 1)
      }
    }
    Pi(dom, cod, varName, _, _, _) => {
      let has_name = varName is Some(_)
      let is_domain_pp = is_lam_pi_ann(dom)
      let paren_domain = !has_name && is_domain_pp
      if has_name {
        sb.write_char('(')
        sb.write_string(varName.unwrap())
        sb.write_string(" : ")
      } else if paren_domain {
        sb.write_char('(')
      }
      pp(dom, sb, var_names, fuel - 1)
      sb.write_string(if has_name || paren_domain { ") → " } else { " → " })

      var_names.push(varName)
      pp(cod, sb, var_names, fuel - 1)
      let _ = var_names.pop()
    }
    Ann(term1, type1, _, _, _) => {
      let paren_term = is_lam_pi_ann(term1)
      let paren_type = match type1 {
        Ann(_, _, _, _, _) => true
        _ => false
      }
      pp_paren(term1, paren_term, sb, var_names, fuel - 1)
      sb.write_string(" : ")
      pp_paren(type1, paren_type, sb, var_names, fuel - 1)
    }
  }
}

///|
/// λ/Pi/Ann 是否需要括号包裹
fn is_lam_pi_ann(t : CoreTerm) -> Bool {
  match t {
    Lam(_, _, _, _, _) | Pi(_, _, _, _, _, _) | Ann(_, _, _, _, _) => true
    _ => false
  }
}

///|
/// 复合实参（App/Lam/Pi/Ann）是否需要括号包裹
fn is_arg_needs_paren(t : CoreTerm) -> Bool {
  match t {
    App(_, _, _, _) => true
    _ => is_lam_pi_ann(t)
  }
}

///|
fn pp_paren(
  term : CoreTerm,
  paren : Bool,
  sb : StringBuilder,
  var_names : Array[String?],
  fuel : Int32,
) -> Unit {
  if paren {
    sb.write_char('(')
  }
  pp(term, sb, var_names, fuel)
  if paren {
    sb.write_char(')')
  }
}

///|
pub impl Show for CoreTerm with fn to_string(self : CoreTerm) -> String {
  to_string(self)
}

///|
pub extend CoreTerm with Show::{to_string}
