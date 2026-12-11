///|
/// 语境测试。对应 Java 版 `ContextTest`。
///
/// Java 版以 `assertThrows(AssertionError.class, ...)` 验证的断言路径
/// （重复绑定、非栈顶解绑、全局声明含元变量）在 MoonBit 中均为 `abort`，
/// 运行时不可捕获，故此处只移植合法流程与隔离性断言。

///|
test "context lctx isolation telescope and global persistence" {
  let nat = make_free("Nat")
  let zero = make_free("zero")
  let one = make_free("one")
  let xOuter = make_free("x")
  let xInner = make_free("x")
  let localId = make_free("localId")
  let exported = make_free("exported")

  let ctx = make_context_default()
  ignore(ctx.bind(nat, univ_nil, None))
  ignore(ctx.bind(zero, vf(nat), None))
  ignore(ctx.bind(one, vf(nat), None))
  assert_true(ctx.name() == "<global>")

  let outer = ctx.enter("outer")
  assert_true(outer.name() == "outer")
  ignore(outer.bind(xOuter, vf(nat), Some(vf(zero))))
  assert_true(outer.local_names() == @util.SnocList::from([xOuter]))
  // 局部绑定不污染全局 Context，且 isLocal / isGlobal 严格分离
  assert_true(ctx.lookup(xOuter) is None)
  assert_true(outer.is_local(xOuter))
  assert_true(!outer.is_global(xOuter))
  assert_true(outer.is_global(nat))
  assert_true(!outer.is_local(nat))
  assert_true(ic_whnf(outer, reject_meta, vf(xOuter)) == vf(zero))

  let inner = ctx.enter("inner")
  let id = tl("v", tvd(0))
  ignore(inner.bind(localId, tp(vf(nat), vf(nat)), Some(id)))
  // 同名但不同对象身份的 Name.Free 互不冲突
  ignore(inner.bind(xInner, vf(nat), Some(vf(one))))
  // 在局部上下文存活期间直接向 Context 注册的全局声明立即可见且持续保留
  ignore(ctx.bind(exported, vf(nat), Some(vf(one))))

  assert_true(inner.local_names() == @util.SnocList::from([localId, xInner]))
  assert_true(!(inner.lookup(nat) is None))
  assert_true(!(inner.lookup(exported) is None))
  assert_true(inner.is_global(exported))
  assert_true(ctx.lookup(localId) is None)
  assert_true(ctx.lookup(xInner) is None)
  assert_true(
    ic_whnf(inner, reject_meta, app(vf(localId), vf(xInner))) == vf(one),
  )
  assert_true(
    naive_infer_or_abort(inner, app(vf(localId), vf(xInner))) == vf(nat),
  )
  // 类型检查器内部临时 bind/unbind 不得污染局部望远镜
  naive_check_or_abort(inner, id, tp(vf(nat), vf(nat)))
  assert_true(inner.local_names() == @util.SnocList::from([localId, xInner]))

  // 解绑内层局部绑定不影响其他 LocalContext 中的同名异实例绑定
  ignore(inner.unbind(xInner))
  assert_true(inner.local_names() == @util.SnocList::from([localId]))
  assert_true(inner.lookup(xInner) is None)
  assert_true(ic_whnf(outer, reject_meta, vf(xOuter)) == vf(zero))

  assert_true(ctx.lookup(localId) is None)
  assert_true(!(ctx.lookup(exported) is None))
  assert_true(outer.local_names() == @util.SnocList::from([xOuter]))
  assert_true(ic_whnf(outer, reject_meta, vf(xOuter)) == vf(zero))
  assert_true(ctx.lookup(xOuter) is None)
}

///|
test "context stack discipline unbind n and fork isolation" {
  let globalKeep = make_free("globalKeep")
  let ctx = make_context("test")
  ignore(ctx.bind(globalKeep, univ_nil, None))

  // 全局 Context 的类型与值均不得含元变量，局部语境则允许
  let withMeta = make_free("withMeta")
  let m = tmeta("m")
  let metaLocal = ctx.enter("meta")
  ignore(metaLocal.bind(withMeta, m, Some(m)))
  assert_true(!(metaLocal.lookup(withMeta) is None))
  ignore(metaLocal.unbind(withMeta))

  let a = make_free("a")
  let b = make_free("b")
  let c = make_free("c")
  let d = make_free("d")
  let e = make_free("e")
  let lctx = ctx.enter("lctx")
  ignore(lctx.bind_type(a, univ_nil))
  ignore(lctx.bind_type(b, univ_nil))
  assert_true(lctx.local_names() == @util.SnocList::from([a, b]))

  // unbindN 接收正序绑定列表并按逆序退栈
  ignore(lctx.bind_type(c, univ_nil))
  ignore(lctx.bind_type(d, univ_nil))
  assert_true(lctx.local_names() == @util.SnocList::from([a, b, c, d]))
  ignore(lctx.unbind_n([c, d]))
  assert_true(lctx.lookup(c) is None)
  assert_true(lctx.lookup(d) is None)
  assert_true(lctx.local_names() == @util.SnocList::from([a, b]))

  // fork 支持 O(1) 派生独立局部环境：可用于变量回退（cur = backup）及推迟约束捕获
  let backup = lctx.fork()
  ignore(lctx.bind_type(c, univ_nil))
  ignore(lctx.bind_type(d, univ_nil))
  let capturedForConstraint = lctx.fork()

  // backup 不受原上下文后续 bind 影响；以 backup 覆盖引用即可完成回退
  assert_true(backup.lookup(c) is None)
  assert_true(backup.lookup(d) is None)
  assert_true(backup.local_names() == @util.SnocList::from([a, b]))
  let cur = backup
  assert_true(cur.local_names() == @util.SnocList::from([a, b]))

  // 推迟约束捕获的副本保留深层绑定，且重试前二次 fork 修改不污染存档副本
  assert_true(
    capturedForConstraint.local_names() == @util.SnocList::from([a, b, c, d]),
  )
  let retryAttempt = capturedForConstraint.fork()
  ignore(retryAttempt.bind_type(e, univ_nil))
  assert_true(!(retryAttempt.lookup(e) is None))
  assert_true(capturedForConstraint.lookup(e) is None)
  assert_true(
    capturedForConstraint.local_names() == @util.SnocList::from([a, b, c, d]),
  )

  // 在副本上退栈也不影响回退后的主上下文
  ignore(capturedForConstraint.unbind(d))
  ignore(capturedForConstraint.unbind(c))
  assert_true(
    capturedForConstraint.local_names() == @util.SnocList::from([a, b]),
  )
  ignore(cur.unbind(b))
  assert_true(cur.local_names() == @util.SnocList::from([a]))
  assert_true(!(capturedForConstraint.lookup(b) is None))
}
