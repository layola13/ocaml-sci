# Numeric String truncate length（epoch126）

固定原版 bob `689603988d84789473f795b675bbe93106859ee0`，源码零改动。
epoch125 STEP/SVG 都 exit235：申请11572793/11567267字节。
字符串追加探针发现 SVG Fill::line 的列表 old len=11567239，
对应 rodata 地址0xb08087，而非合法几何数据所需的字符串长度。

硬件 watchpoint 监视 Fill allocation 的 lists 两个长度槽。
new 返回时长度均0；第一次异常写来自 Fill::fresh 的 clear()：
机器码 lea sa_text_4 后 store 到 pair+8。生成 SA 使用无类型
`select lt, 0, cur`，在 flatten 后把数字选择操作数变成字符串
常量地址。STEP、SVG 同一根因，不是需要扩大默认堆。

SLA String truncate 现在先以明确 u64 store 保存原长度，仅在
n<cur 分支以 u64 store 写入n，合流显式 load 后写回pair+8。
clear 仍复用 truncate(0)，capacity/bytes 不变；相等/更长请求
保留原长，字段/数组引用仍原位。SA 后端、堆、优化开关均不改。

小例 string-clear-array/string-truncate-field 原均 exit1，修后42。
新增 String数组字段重复clear再追加、动态truncate小于/大于/
等于/零边界、相邻字段不变、native clear拒绝，加前笔owner
String、tuple、SIMD邻接：默认11/11，SLA_MOVE=0 11/11。
dune build通过，epoch126 unchanged bob冷编exit0/fallback1（fsin）。

STEP/SVG现都exit0、ok:true：cube-126.step 5788bytes，合法头尾、
155实体、6 ADVANCED_FACE、1 MANIFOLD_SOLID_BREP；cube-126.svg
1353bytes，XML解析通过，10 path/7非空。此为内容检查，不是
完整STEP标准一致性或SVG逐像素oracle证明。

六模型最新12份GLB/OBJ，六命令均exit0/ok:true/parts非空，
12份几何校验通过，assembly保留base/ball；convert GLB→OBJ
exit0、几何通过。cube fast/trace16×16 spp1 exit0/ok:true，
RGB100–215/52–207，各256非黑像素、有不同颜色。
证据 `/mnt/e/projects/bob-models-20261230/` 的
`step-svg-validation-126.json`、`geometry-validation-126.json`、
`render-validation-126.json` 及 `*-126`产物/日志。

前笔75bb143 GHA52769866457已确认全绿。本笔完整CI另触发；
其他入口/全部有效spec topics与crates/tests sweep仍未闭。
主线摘取不可覆盖其Vec<u8> bounded retain+warning契约。
