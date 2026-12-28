# RESULT ruili-c 段131 流式 runtime 唯一发射 + inits/segments 链接序（2026-12-28）

依据 muse relay 103535 流式+separate 裁定、
103751「段130入账2b4aeb3b峰值291MB约1/14,
段131续runtime唯一发射。」基线段130头
2b4aeb3b，DESIGN checkpoint 6d5ce79，
实现 e7ac5f9，pin 9096bd3，修复 8057dbd，
registry 28c2578。

## probe：重复面构成（段130产物只读）

合成 3 chunk：C 52234B，top-level 精确重复
13062B（25.0%）。ococ194 373 chunk 主文件
126247575B，精确重复 18120015B（14.4%
主文件、3.3% 全部 C 549064100B）。字节重复
不是主矛盾（user 函数体占大头），主矛盾是
static 单例分裂：registry/glock/shadow/TLS
状态每 TU 一份，跨 chunk 语义不通。同名异文
206 名归一（剥 static/SA_INLINE）后剩 13 名：
TLS 三变体同文件条件分支非真冲突，
sa_reg_init 340 变体为 chunk 专属 const
注册表，其余 helper 归一后同文。generic
runtime 定义按名唯一成立。

## 实施（env 门控 shadow，默认零变化）

- SA_EMIT_C_STREAM131=1 时 build-c 输入须
  chunk 目录，定序/foreign/export 链接面沿
  段130；单 chunk 目录回退段130 路径逐字节。
  lib 新入口 emit_c_stream131_dir。
- 逐 chunk parse（cap 逐 chunk 不抬）+verify+
  emit_c_prepare+shadow127 分区（256 函数/
  1MiB）：user 函数进 <stem>_tu_NNNN.c shard
  不变；pp/type/decl 进 common 头 union
  sa_stream131_common.h（按 pp 上下文+原文
  去重，上下文转换重开条件区，chunk 专属
  sa_const extern 不入头）；generic 定义
  （helper/core weak/weak stub/全局/TLS/
  宏调用定义）进 runtime union（按名+归一文
  去重，同名异文保首份并登记冲突名）；
  chunk 专属（sa_const_* 定义、sa_const_fill
  族、main wrapper）留 chunk 文件；
  sa_reg_init 改名 sa_reg_init__<stem> 外链
  hook 留 chunk 文件。
- carrier：stem=runtime 的 chunk，无则首
  chunk；其 <stem>.c 最后写（common 头+
  本 chunk 专属面+runtime union 全部定义+
  生成 sa_reg_init dispatcher 按链接序调各
  hook）。其余 chunk 只含 common 头 include+
  专属面。union 只驻留 runtime 面，有界于
  helper 面，chunk 逐个释放不变。
- inits/segments：manifest.json 解析两名单。
  segments 全匹配 chunk stem 时链接序按
  segments（carrier 在前，每 chunk 后跟其
  shard），否则 chunk 序并登记未匹配；inits
  全匹配 stem/hook 名时 dispatcher 按 inits
  序（余者 chunk 序补尾），否则 chunk 序并
  登记原文。产物 stream131_manifest.json
  （segment131/relay103535/chunk 表/union
  统计/冲突/inits/segments/link_order/hooks/
  VmHWM）+ stream131_link_order.txt（逐行
  compile 文件）。

## 修复：吞片重切（8057dbd）

units 首跑 carrier cc 失败：sa_cx_guard_loud/
wild 重定义。根因 shadow127_split_top 对
brace-initializer declarator 续扫至 depth-0
分号，吞掉后续函数定义（8474B 一片，头名
sa_cx_overlap，内携 guard 两名），union 按名
去重失效。新增 stream131_split_piece 按真
top-level 边界重切：函数体闭 brace 切片，
declarator 尾（initializer/typedef/struct/
union/enum）续至分号。修后 conflicts 空，
carrier cc rc0，合成/hello 复核不变。

## 等价核

- 合成 3 chunk（runtime/mid/main，manifest
  inits=[main,mid]、segments 全匹配）：cc 按
  stream131_link_order.txt 链接运行 rc0，
  stdout「mid\nok\n」同段130；sa_panic 定义
  仅 carrier 一份；dispatcher 按 inits 序
  main 后 mid。manifest：c_bytes 45610、
  header 7850、union 85 定义/27313B、
  deduped 232、conflicts 空。
- hello 单 chunk 回退 md5
  ea68f57de6283bccf0d2b0566e85b9b8 = 段130。
- 语料 478 四模式 1452 份 md5 + dual 逐例
  同段130 final（默认零变化证）；fam_aligned
  94388/94606，uncovered 218；默认
  17616826、逃生 32390255、shrink_only
  17620004、pool_only 32385693。

## 量测（ococ194 units 全量）

373 chunk，源 166895318B，insts 5289363，
C 534100554B（较段130 549030805B 减
14930251B，约 2.7%；生成 C 字节，非二进制
体积），header 3584226B，union 490 定义/
188818B，deduped 110331，conflicts 空，
hooks 371，link_order 1085 且文件缺失 0，
产物 1800 文件，墙钟 285.27s，峰值 RSS
380860KB（段130 291276KB，union+header
驻留代价，如实登记）。units 无 manifest，
inits/segments 未匹配，登记原文、chunk 序。
抽样 cc -c：runtime.c、runtime-prelude.c、
List.c、List_tu_0000.c、Catalog_marshal.c
全 rc0。units 全量链接运行未验（只抽样
编译），明说。

## pin / suite / 478 / registry

- pin stream131 3 名
  （runtime_unique_link_order /
  inits_dispatcher_order /
  single_chunk_fallback），A4 含 3 名全 ok。
- suite 分段 2657/0/0 非 full
  （A450+450+450+868=2218/0，B426/0，
  尾13/0，67 调用恰覆盖一次，stdin</dev/null；
  A1/A2/A3/B/尾日志 md5 同段130
  9d453a81/1ffaca1d/234c347d/c6cf2b7d/
  e8e34230，A4 d90e66bf；test_sci.ml 还原
  pin 版 md5 78267435。A 链首跑外层 570s
  timeout 中断于 A3 中途，test_sci.ml 暂留
  门控版已 git checkout 还原，A3 孤儿进程
  跑完 450/0，A4 单独重跑定版）。
- 478 全扫 match345/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout10，silent0；timeout 中 3 例单跑
  30s interp/C rc0 stdout 同（acfa451075/
  ad9bab9cfa/e4bc24474d），有效口径
  match348/timeout7，同段130 有效口径。
- registry entries/candidates/tombstones
  23/0/18 不变，change_log 169->170 末条
  stream131-runtime-unique-link-order
  ruling103751；evidence 12 行；validate
  violations 空、generate 后 check-view
  diffs 空、gate ok，registry_sha256
  4dc818cb5cdfd587c6c03dada5b048fcac982f89
  466d514565dd1c3afe06633d。

## 接口待裁清单

env131 名 SA_EMIT_C_STREAM131、lib 入口
emit_c_stream131_dir、common 头名
sa_stream131_common.h、carrier 规则
（runtime 优先否则首 chunk）、hook 命名
sa_reg_init__<stem>、dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；
47 pin 类型差待 BEAR；流式未切默认（接口
待裁如上）；header 3.58MB 与峰值升至
380860KB 登记；units 全量链接运行未验；
held（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
