# String reference pair homes（epoch132）

## 根因与通用修复

局部 `&mut String` 原来只在下一次调用后刷新一次缓存的 `(ptr,len)`。
同一个别名再次写入后，原绑定仍读旧指针/长度，释放也可能选旧buffer。
最小例连续append两次，原compile0/run1；修后run42，实际字节为
`head-tail-tail`、长度14。不改bob、SA后端、堆大小或释放策略。

- String引用使用一个权威pair home，每次读取/重绑定/cleanup从home取值。
- 分支、短路RHS、空循环及词法退出之前建立home，避免首次引用所在
  路径未执行时加载未定义地址。已有引用槽不再次包装。
- move检查仍使用原绑定寄存器，不把从home加载的新寄存器误当owner；
  常量保留原有非局部绑定处理。
- 两个函数lowering入口都清空str_pair_homes，防止同名参数跨函数串扰。
- native借用冲突仍拒绝；compat原有借用liveness降级warning保留，
  回归同时检查warning和实际字符串内容，不把降级伪装成严格检查。

## 验收

16新增例覆盖native/compat重复别名写入、分支/短路/空循环、continue/
遮蔽、Unicode truncate/clear、百万append释放压力、重绑定、move负例、
借用冲突与同名参数隔离。

- 相关子集默认 **30/30**、`SLA_MOVE=0` **30/30**；日志
  `/tmp/opencode/sla-audit-20261230/string-pair-132-{default,move0}.log`。
- owner-container runtime相关子集 **32/32**。
- `dune build -j 1 bin/main.exe test/test_sla.exe`、`git diff --check`通过。
- unchanged bob pin `689603988d84789473f795b675bbe93106859ee0`、status空；
  最终冷编exit0、单次9.50s（不是性能benchmark）；fallback1仅既有fsin。
  二进制 `/tmp/opencode/sla-audit-20261230/bob-132-run`。
- 原版test_ply/test_off/test_amf/test_dae/test_names_that_are_no_identifiers/
  test_round_sides_have_no_lines_but_their_outline **6/6**，日志bob-132-formats.log。
- 六模型cube/cylinder/sphere/torus/boolean/assembly，6命令exit0且完整
  `eval --scene --json`输出ok:true、parts非空watertight；12份新GLB/OBJ
  验证真实index、finite、bbox、normal、area、volume，assembly保留base/ball。
  证据 `/mnt/e/projects/bob-models-20261230/commands-132.json`及
  `geometry-validation-132.json`；未复用旧epoch产物。
- epoch131完整GHA52881541552已独立回读completed/success，head c59e9a1。
  本节完整suite由修复分支push触发GHA，本地未跑全量。

## 未闭

原版SVG pocket测试仍失败：顶边实际为0..30与90..120两段，期望0..120
完整边；本节明确未修复，证据bob-132-pocket.log。Option.as_ref().copied()
布局缺口、Result<char>/完整类型别名组合、全入口/语料sweep及PNG逐像素
oracle仍待修复/验证。不称bob全部跑通。

native/compat隔离、显式降级warning、bounded Vec<u8> retain+warning与
c-float默认off保留；不扩堆、不停释放、不全局关闭借用检查。
