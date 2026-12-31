# Computed borrow call homes（epoch134）

## 根因与通用修复

原版 bob 的 SVG pocket 测试失败不是 writer 分段问题：交叉 convert 表明
SLA 读 oracle OBJ 正确，而 oracle 读 SLA OBJ 同样出现额外分段。
直接 `csg::boolean_once` 对照为 oracle 16 vertices / 14 faces，SLA
16 vertices / 10 faces；顶部 face_region 丢失，正式 boolean fallback
才产生 20 vertices / 14 faces 的网格。

最小 trait `Put::put` 条件 receiver 编译成功但两个原 Vec 都为空，
同样的 builtin push 对照正确。lower_arg 的 compat temporary fallback
把计算得到的借用按 owned Vec/aggregate materialise，vcopy 后修改临时
副本，丢失原 home 上的写入。

- lower_arg 识别借用值并直接传递原 home；仍经过借用分支 lowering，
  不跳过 native mutable-branch 拒绝或 compat file:line 降级 warning。
- call_borrow_ty 专用于调用点，保留 written mutability、块内别名与
  分支/match 的共同类型。不能全局改变 static_ty 的 Ref_mut 规范化：
  该尝试会破坏 unchanged bob 的 tuple/array 推断，已撤销。
- mono block_tail_ty 同时处理 Let 和 Let_const；否则 plain immutable
  alias 无法推断 receiver，trait 调用误落入 builtin 路径。
- ref_value_addr 和 ref_place_addr 在源 Ident binding register 上检查
  String move，不能用权威 pair home 或新借用 register 代替源身份。
  原先 consume(a) 后 conditional &a 仍编译成功，现在 UseAfterMove。

不改 bob、SA backend、堆大小、释放策略；readonly-to-mut 拒绝、native
mutable return/storage 门、compat warnings、bounded Vec<u8> retain+warning
和默认关闭的 c-float 均保留。

## 验收

- 15 新例：primitive/pair trait、普通 &mut Vec 参数、块内 alias 与 owned
  shadow/cleanup、match、struct、Rc 300 轮计数/cleanup、native readonly
  正例、native mutable branch 门、readonly/mixed 拒绝、native/compat
  consumed String、直接借用、已有 String pair home 后再移动。
- 新例及相邻借用/String/ownership 子集：默认和 SLA_MOVE=0 各 **31/31**。
  日志 `/tmp/opencode/sla-audit-20261230/computed-borrow-134-{default,move0}.log`。
- owner-container runtime **32/32**；dune build bin/main.exe test/test_sla.exe
  和 git diff --check 通过，临时 BTENTRY/BTDBG 全部移除。
- unchanged bob pin `689603988d84789473f795b675bbe93106859ee0`，工作树干净；
  冷编 exit0，单次 9.42s（不是性能 benchmark），fallback1 仅既有 fsin。
  最终二进制 `/tmp/opencode/sla-audit-20261230/bob-134-run`。
- 原版 test_draw.Drawing **4/4**（包括 pocket），加原版
  ply/off/amf/dae/names/round-outline 共 **10/10**，没有修改断言。
- 最终 direct boolean_once 探针 exit0，16 vertices / 14 faces，全部顶点
  与面输出和对应原版 STD oracle **逐字一致**。oracle 仅 --unproved，
  没有执行证明；探针是独立诊断 root，不是改正式 bob 源码。
- 六模型六命令 exit0，完整 stdout JSON ok:true、非空 watertight parts；
  **12** 份新 GLB/OBJ 实际几何有效。证据
  `/mnt/e/projects/bob-models-20261230/commands-134.json` 和
  `geometry-validation-134.json`。
- 新例已注册默认全量 GHA 及 move0 ownership 子集；完整 CI 单独回读，
  本地相关子集不能冒充完整 CI。

## 未闭

全 bob 入口/语料 sweep 应在 GHA 执行，PNG 像素 oracle 及完整
Result<char>/type-alias 字符身份组合仍需验证。本节只关闭 computed
borrow home 根因和原版 SVG pocket 缺口，不宣称全部 bob 已正确。
