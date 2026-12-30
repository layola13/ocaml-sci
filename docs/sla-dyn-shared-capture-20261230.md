# 显式借用 dyn 闭包共享捕获（epoch114）

## 修复

`crew(&|| next.fetch_add(..))` 原来每次调用复制捕获的 AtomicUsize，
输出 `0,0,0`，外部 next 仍为0，native exit1。显式 `&closure` 现在
把局部捕获存为借用 home，调用者与 helper 共享状态，输出 `0,1,2`、
exit42；Mutex 输出容器和递归生成的内层普通闭包同样共享。

未显式借用的 owned dyn 保持原有复制语义。本次不扩展 native &mut
返回、不修改 SA 后端或 bob 源码、不扩堆。

捕获来源扫描剥离 Ref/Ref_mut/Borrow 包装以追踪真实 place，不能把
本帧 owned local 的借用放行到返回。生成 helper 的 &str capture let
保留字段的 non-owning pair 类型，避免顶层 &str ABI 归一化成 owned。
外层绑定逃逸诊断增加函数、binding、capture，保留拒绝规则。

## 验证

- `dune build -j 1 bin/main.exe test/test_sla.exe` exit0。
- 新增5例＋邻接11例：16 passed / 0 failed。
- `SLA_MOVE=0` 新增5例＋owned/drop邻接3例：8 passed / 0 failed。
- `ocaml -I +unix unix.cma tools/slafix_mutret_regressions.ml`：28/28。
- unchanged bob 默认阈值 build0、fallback=1 (`fsin`)。
- fast16x16仍exit235；诊断副本map索引为0,3,...,54（19次），不再
  从0重复第二批。首次19个map完成后仍OOM，需继续审输出大容器复制。
- 前一笔 b1e5dd6 的 GHA 已成功：
  https://github.com/layola13/ocaml-sci/actions/runs/52728091658。
- 本笔全量GHA随push触发；274 crates/1042 tests执行证据仍单独未闭合。
