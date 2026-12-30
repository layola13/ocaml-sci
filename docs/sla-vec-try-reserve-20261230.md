# Vec fallible reserve（epoch116）

`try_reserve` / `try_reserve_exact` 以前生成致命 `alloc`，并把大请求
截到32MiB后仍返回Ok。bob `render::crew` 的 best-effort 请求因此
成为错误的 exit235。

现在使用 SA 已有的 nullable `malloc`（不改 SA 后端）：
- 加法溢出、slot/packed-view 额外空间超过 isize 上限返回Err。
- OOM 返回Err；不释放旧缓冲，不修改 len/capacity/content。
- 成功真实满足容量，不再截断；TryReserveError仍降级为u64 payload。
- 非fallible reserve_exact的既有32MiB边界未在本次扩大范围。

验证：成功/大于旧bound、overflow/Rc、256MiB默认堆压力回归及邻接
共默认6/6、SLA_MOVE=0 6/6。dune build、diff check通过。原版压力
最小例exit235、overflow例exit1；修后均exit42。

压力诊断同时发现独立 SA_MEM2REG 优化组问题：部分短路合并布局
会损坏读值/容量，SA_MEM2REG=0消失。新增回归逐项检查两个失败
返回后的内容/容量，默认优化亦通过；未改后端，也未禁用优化作为
bob验收配置，该独立问题未宣称修复。

unchanged bob默认阈值build0/fallback1；fast16x16仍exit235，失败
请求从37748744变为589841。诊断副本已运行paint y=15；真正的Rows
live集/转移与深释放仍待修。bob源码、SA后端、堆大小均未修改。
274 crates/1042 tests完整执行证据另账，不能以本次回归或GHA代替。
