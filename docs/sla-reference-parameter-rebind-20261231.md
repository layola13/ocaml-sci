# SLA 引用参数重绑定（epoch147）

## 根因与修复

接续工作树中已有的未提交补丁，并独立复验。compat aggregate 引用参数此前直接用传入的 pointer register 作为绑定；`mut e: &E` 中 `e = child` 没有独立的 non-owning binding，赋值路径因而覆盖原 enum/struct pointee。bob 缓存 Expr 的 Call 变成 Num 属于此类，引用计数稳定不能排除此损坏。

`lower_func_body` 为 compat `pref` aggregate 参数生成独立 `ptr_add ..., 0` register 并标记 `borrow_regs`，复用已有引用重绑定路径。显式 `*a = value` 仍写原对象，旧 alias 保留原来源；native 分支不变。未修改 bob、SA、堆大小、释放策略、Vec<u8> 降级或 c-float 默认值。

## 本次独立验证

- 干净 3051258 epoch146 构建，六个新回归 2 通过/4 失败；失败包含 enum 原值被覆盖、struct alias、mutable receiver 写错对象及 Rc pressure。
- 当前树重新构建，六个新回归加四个相邻回归，默认和 SLA_MOVE=0 各 10/10。native match 拒绝及 BorrowConflict 负例仍拒绝。
- unchanged bob pin 689603988d84789473f795b675bbe93106859ee0 冷编 exit0，单次 10.091s（非性能中位数），默认 fn-size 阈值；fallback1 仅既有 fsin。
- 原版 pivot/instance/draw/version-help 与三个 default-look tests 共 31/31。
- 原版 test_batch.test_frame_collision 两种顺序的四个 check 全通过，FAILS 为空；未仅按函数无异常判成功。
- 六模型 GLB/OBJ 真实几何及 decoded emissive PNG 共 7/7。
- 原样双帧 32x16 脚本组合 GLB+PNG exit0、ok:true、有效 GLB、两个可解码 PNG；GLB 与对应预编译 STD oracle 字节一致。

证据：仓外 `/tmp/opencode/sla-audit-20261230/rebind-independent-147/report.json` 与 `geometry/report.json`；独立 bob 二进制 `bob-147-independent`。oracle 使用已对应版本构建的 `oracle-bob-prebuilt-std`，不查证明。

## 未闭合

两个双帧 PNG 与 oracle 的 decoded pixels 均不完全相等，不算像素验收。移动动画、骨骼 GLB JSON、读取/资源清理及完整 bob sweep 的剩余失败仍须逐节修复；不能宣称全部 bob 已通。全量编译器及 unchanged bob sweep 由提交后的 GHA 验证。
