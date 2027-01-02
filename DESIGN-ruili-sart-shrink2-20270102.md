# DESIGN ruili-sart 移植段2：定义级判定 + registry 对账

承 shrink1（85a595c）：shard 级闭包 hello 3903B，但 wsprobe
493851B（保留 28/29 shard）。本段细化到定义级，并与 OCaml
registry 臂对账。OCaml 树只读（头 b0c908d，登记臂 1098/
残余 119）。

## 盘点：shard 内定义粒度

- 29 shard 拼成的生成 C 共 986 个顶层块（wsprobe 全量
  495408B 实测切分）：函数定义、typedef（76）、static 全局
  （约 112）、#define（11）、原型、#include/#if/#endif 行。
  shard 内无生成函数的宏（#define 均为常量/属性宏），
  定义名都在文本中。
- token 引用形态：sa_/SA_ 标识符（shrink1 同口径）。
  字符串/注释中的 token 保守计入引用（多保不多删）。
- typedef 块以 `} name;` 收尾，切分须把尾名并入本块；
  函数指针 typedef `typedef void *(*name)(...)` 名在括号内。
- 无可识别定义名的块（#include/#if/#endif/注释/匿名块）
  约 69 块 7.8KB，一律保留：预处理配对不破，代价小。

## 实现：定义级闭包（替代 shard 级判定）

- 每 shard 文本切顶层块：花括号深度（字符串/字符/注释
  感知）归零且尾随 `;`/typedef 尾名并入后切；深度 0 的
  `;` 切原型/全局声明；# 行与空行单独成块。
  切分恒等：块拼接 == 原 shard 文本（逃逸 byte-identical
  由此 + shrink 关全发原序保证）。
- 块定义名提取（仅 sa_/SA_ 命名空间）：
  函数/原型 = 首个 `(` 前最后一个 sa token（`=` 在前则非
  函数）；全局 = `=`/`;`/`[` 前最后一个 sa token；
  typedef = 末 `}` 后 token + struct/enum 标签；
  #define = 其后 token。无名块恒保留。
- 判定：种子 = rest token - head token（shrink1 同）；
  块定义名 ∈ needed 才保留（无名恒保留）；保留块的
  token（除 head）并入 needed，迭代不动点。
  原型块与定义块同名：被引用名 needed 时原型保留，
  跨块前向引用不破。
- 风险登记：宏拼接生成符号名不在文本中时可能漏保
  （shard 内已盘无此形态）；语料 478/541 未随附，
  以 hello/fib/vtable/wsprobe cc+运行兜底，不冒认。

## registry 臂对账（盘点读数，脚本提取）

- OCaml：core_externs 1195 名 + core_batch_refs 登记臂
  1098 名（其中 22 名不在 core_externs），残余 119 名，
  宇宙 1217 名，与段234 RESULT 一致。
- sart：ec_body_* 684 臂覆盖 717 个 extern 名
  （intern 常量已解析）；与 core 交 670、与登记臂交
  574、与残余交 105；core 中 525 名 sart 无 extern
  body（登记臂中 524 名、残余中 14 名），sart 独有
  47 名（多为 libc/ee/hash 等非 core 名）。
- 缺口大族：sa_std_net 153、sa_std_process 46、
  sa_fs_metadata 38、sa_std_fs 23、sa_http_server 18。
  即 sart build-c 是核心子集，net/process/fs 全面覆盖
  是后续移植主量；定义级判定解决的是已覆盖部分的
  生成 C 体积，不冒认覆盖。
- 对账表与缺口清单落 RESULT；后续段按族移植 extern
  body 时以此表为清单，逐族对 OCaml 臂的 helper 引用。

## 门

- --shrink=0/SA_EMIT_C_SHRINK=0 与基线 byte-identical。
- hello/fib/vtable/wsprobe：shrink 开字节数 + cc + 运行。
- rattle+.rti 冷编 17/17。
