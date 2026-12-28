# DESIGN ruili-c 段131 流式 runtime 唯一发射 + inits/segments 链接序（shadow，2026-12-28）

依据 muse relay 103535 流式+separate 裁定、103652
「段129入账7441f09,段130流式继续。」段130 头
2b4aeb3b：SA_EMIT_C_STREAM130=1 逐 chunk
parse+verify+emit 逐 TU 释放，ococ194 units
373 chunk 墙钟 282.03s 峰值 RSS 291276KB，
C 549030805B。段130 登记待裁 (e) 每 chunk
runtime/helper 静态面重复发射（static 单例
分裂）、(f) inits/segments 链接序透传不解释；
本段在 shadow 内把这两项做成可核形状，不切
默认，env/入口/manifest 字段仍待裁。

## probe：重复面构成（盘上段130产物只读）

合成 3 chunk（runtime/mid/main）：C 52234B，
top-level 精确重复 13062B（25.0%）：pp
17588/唯一 9505、type 9277/4337、decl
438/401；static_func 21034 全在 main 一份
（shrink 只保留可达 helper，runtime/mid 各
约 8.2KB 几乎全是 preamble/type 面）。
ococ194 373 chunk 主文件（不含 _tu shard
408770256B 与 shard 头 13911024B）：合计
126247575B，top-level 精确重复 18120015B
（14.4% 主文件、3.3% 全部 C 549064100B）：
pp 3009140/唯一 103781、type 1621865/
10756、decl 6244575/3760881、static_func
85513886/79452633（大头是单 TU chunk 的
user 函数，非 runtime）、static_var
8673975/7969101、weak_func 52712/23530、
extern_func 10927076/7312721、var/const
10203835/9494133。即字节重复不是主矛盾
（user 函数体占绝对大头），主矛盾是 static
单例分裂：registry/glock/shadow/TLS 状态
每 TU 一份，跨 chunk 语义不通。

同名异文：原始 206 名，归一（剥 static/
SA_INLINE 后）只剩 13 名：TLS 三变体
（sa_reg_memo_size/gen、sa_reg_frame_n/cap、
sa_stage_cap/next，同一文件内 #if/#elif/
#else 三分支，非真冲突）、sa_reg_init
（340 变体，chunk 专属 const 注册表，真
chunk 面）、其余 helper 归一后同文。结论：
generic runtime 定义按名唯一成立，chunk
专属面只有 const 数组/sa_reg_init/
sa_const_fill 族/main wrapper。

## 定刀（env 门控 shadow，默认零变化）

- 新门 SA_EMIT_C_STREAM131=1（待裁）：build-c
  输入须 chunk 目录，定序/foreign/export
  链接面沿段130；单 chunk 目录回退段130
  路径逐字节（hello md5 不变）。lib 新入口
  emit_c_stream131_dir（待裁）。
- 逐 chunk parse（cap 逐 chunk 不抬）+verify+
  emit_c_prepare+shadow127 分区（256 函数/
  1MiB，pre-constpool 源同段128 口径）：
  user 函数进 <stem>_tu_NNNN.c shard（头
  不变，声明面已外链）；runtime 面 top-level
  piece 分类——pp/type/decl 进 common 头
  union（sa_stream131_common.h，按 pp 上下文
  +原文去重，上下文转换重开条件区）；
  generic 定义（helper/core weak/weak stub/
  全局/TLS/宏调用定义）进 runtime union
  （按名+归一文去重，同名异文保首份并登记
  冲突名）；chunk 专属（sa_const_* 定义、
  sa_const_fill/filled/ctor、main wrapper）
  留 chunk 文件；sa_reg_init 改名
  sa_reg_init__<stem> 外链 hook 留 chunk
  文件（const 注册仍在本 chunk）。
- runtime carrier：stem=runtime 的 chunk，
  无则首 chunk（待裁）；其 <stem>.c 最后写：
  common 头 + 本 chunk 专属面 + runtime
  union 全部定义 + 生成 sa_reg_init
  dispatcher（按链接序调各 hook）。其余
  chunk <stem>.c 只含 common 头 include +
  专属面（引用/声明面）。union 只驻留
  runtime 面（有界于 helper 面，非程序
  规模），chunk 逐个释放不变。
- inits/segments：manifest.json 解析两名单
  （字符串数组）。segments 全匹配 chunk
  stem 时链接序按 segments（carrier 在前，
  每 chunk 后跟其 shard），否则 chunk 序
  并登记未匹配；inits 全匹配 stem/hook 名
  时 dispatcher 按 inits 序（余者 chunk 序
  补尾），否则 chunk 序并登记原文。产物
  stream131_manifest.json（segment131/
  relay103535/chunk 表/union 统计/冲突/
  inits/segments/link_order/hooks/VmHWM）
  + stream131_link_order.txt（逐行 compile
  文件，核对存在性与计数）。
- 等价核：合成 3 chunk cc 链接运行 rc0
  stdout 同段130；hello 单 chunk md5 同
  段130 ea68f57d；478 四模式 md5 同段130
  （默认路径零变化证）；units 量测 C 体积
  变化（全量或抽样，跑不完如实报）+
  抽样 cc -c 核链接面。
- pin、registry change_log170、RESULT、
  suite 分段+478 同段130 口径。接口待裁
  清单更新：env131 名/入口/common 头名/
  carrier 规则/hook 命名/dispatcher 形状/
  manifest131 字段/link_order 文件/inits-
  segments 匹配规则/单 chunk 回退。held/
  SAB/47 类型差不碰；不合并 ruili-c；
  不推送不发 relay 不改水位/memory。
