# process::exit status preservation（epoch133）

## 根因与修复

原版bob的`test_draw.Drawing.test_convert_and_errors`最后要求空场景返回1。
编译器compat把`std::process::exit(1)`改成打印`process::exit`的panic，
实际exit229并污染stdout；最小`exit(42)`也exit229而不是42。

- compat helper改为既有SA runtime `sys_exit(code)`，注册i32→void extern。
  既有runtime执行Linux exit_group，无新增/修改SA后端。
- never-returning分析认识sys_exit，保持终止调用、无尾表达式的wrapper、
  词法嵌套退出与条件分支的控制流；普通可能返回的分支不删活代码。
- `process::exit`短名同样触发runtime注入；native保持响亮拒绝，不再
  把不支持的native语法先误改成不存在的helper。
- 删除两个已不真实的“退出码不保留”降级warning，其他warning不变。

## 验收

8新增case：退出42/0/-1/300（Linux低8位为42/0/255/44）、短名、
无尾wrapper、条件/嵌套控制流、不调用局部Drop以及native拒绝。
成功例要求stdout/stderr都为空，另断言旧降级warning消失。

- 8新增+5邻接例，默认和SLA_MOVE=0各 **13/13**；证据
  `/tmp/opencode/sla-audit-20261230/process-exit-133-{default,move0}.log`。
- dune build bin/main.exe test/test_sla.exe、diff --check通过。
- unchanged bob pin689603988d84789473f795b675bbe93106859ee0；冷编exit0，
  单次9.74s不是性能benchmark，fallback1仅既有fsin；bob-133-run。
- 原版ply/off/amf/dae/names/round-outline/occlusion/convert-errors **8/8**。
  convert-errors已包含exit1断言，且不再输出panic字符串。
- 六模型6命令exit0、完整JSON ok:true及非空watertight parts，12份新
  GLB/OBJ真实几何通过；证据`/mnt/e/projects/bob-models-20261230/`
  commands-133.json、geometry-validation-133.json。

## 上游对照与未闭

用已有对应版本Rattle及其原版STD，通过`build --unproved --threads 2`
独立编译未改bob为oracle-bob-133；没有执行证明。上游原版SVG四项测试
全部通过。pocket原版JSON两边同为faces14/volume22，但SLA OBJ引入额外
共线顶点，SVG前视顶边变0..30、30..90、90..120，上视还出现额外分段；
上游是完整外框边加独立pocket rim。根因应继续沿通用网格/float/迭代
语义隔离，不能在bob或绘制字符串中合并段来掩盖。

历史Option.as_ref().copied布局报告暂未复现：本轮u32、char、None、
as_mut、nested Option、返回tail和discard小例compile0/run42；不是本节
修复，也不能据此宣称完整支持。SVG pocket、全入口/语料GHA sweep、
PNG像素oracle及完整Result<char>/type-alias组合仍未闭。
