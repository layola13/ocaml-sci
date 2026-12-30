# SLA packed slice 调用临时借用（基线 7106e92）

## 根因与处理

`vec_slice_pair` 将窄 primitive Vec 的 8-byte slots 复制为 packed
slice；compat 参数整数宽度 repack 也分配新缓冲。`lower_arg` 从
`packed_slice_copies` 领取本参数新建的 copies，用 fake Vec home
登记到调用后 `arg_temp_releases`。返回 slice/Str 即使声明来源为
仍存活的 Vec，也实际指向将立即释放的 copy。

最小反例：`test/slafix/packed_slice_return_reject.sla`。
`view(&v)[0]` 并非安全的“立即消费”：view 调用 cleanup 先于索引。

新增纯 OCaml helper `lib/sla/sla_packed_borrow.ml`：只要参数领取了
packed copy，返回类型或借用输出类型可能携带地址/借用就响亮报
`error.BorrowEscape`；未知 prototype 也保守拒绝。遍历 struct、enum、
Vec/array/Box/RefCell/Rc 等嵌套类型；scalar 和仅复制 scalar 的容器允许。
普通函数、method/associated 共用 `lower_user_call`，dyn indirect 调用
也检查。没有改变 buffer 分配、领取和释放次序，没有延长生命周期。

## 范围与风险

- `sla_lower.ml` 只改 `lower_arg`、新增 `check_packed_call`、
  `lower_user_call` 和 `lower_call` 的 dyn invoke 小段。与 borrow worker
  的冲突窗口是上述调用函数；不修改通用来源/summary/return 校验函数。
- 不信任 owner annotation 或不完整 return summary 来放行。
  返回独立 Str、owned String 或别的参数 view 也可能拒绝：这是有意的
  保守限制，改用稳定 packed array/slice 或在 callee 内复制元素。
- 本补丁覆盖**本调用领取并将在 cleanup 释放**的 packed copies。
  let-bound/mutable packed views 的整体生命周期、copy-back、全语言
  FFI 任意地址逃逸不是本补丁的证明范围，不宣称解决所有借用问题。
- SA、bob/Rattle 源码、proofs、compiler_version.ml 不改；不推送/合主线。

## 小批验证

```sh
dune build --root /mnt/e/projects/ococ/.sla-swarm/packed-borrow -j1 bin/main.exe test/test_sla.exe
_build/default/test/test_sla.exe --only-packed-borrow
_build/default/test/test_sla.exe --only-views
```

packed 分组覆盖 native、compat、Vec<i32> -> &[u8] repack；direct slice、
retained Str、forward、struct/Vec/enum container、借用 output、未知 extern
负例，以及 scalar/forward/copied container/stable array/repeated cleanup
正例。既有 views 小批 59 项通过；不运行全量或 bob 全构建。
