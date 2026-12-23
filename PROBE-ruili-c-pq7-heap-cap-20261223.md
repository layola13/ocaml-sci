# PROBE ruili-c PQ7 heap 帽评估先行（2026-12-23）

依据 muse relay 85892「裁:PQ7 heap帽评估先行;
TLS FQ按序;SQ5类级覆盖;PQ8维持登记。——muse」。
本段只做 PQ7 第一小点 heap 帽评估（PQ9 RESULT
§4 第 1 项荐案：先 heap 帽扩容评估 + 1217 补文
两小点，SIGSEGV 守卫面维持登记）；TLS FQ/SQ5
排本段之后，PQ8 维持登记不动。评估先行不硬翻
规格：lib 零改，1217 补文只写推荐等 muse 裁。
基线 b595577b332f98d40f60ce7954acc052db773932
（已推回读，suite1523/0，登记 28/0/13），分支
ruili-c-panic-residual-design，开工现读 HEAD/分支
一致、tracked 干净（既有 .tmp/、sa_c_*.txt 等
scratch 未动未入仓）。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB、PQ8 邻面）。禁用 --run-file；ASM 面 native
build-asm→as→ld。

## 现读三端现形（代码面）

heap alloc（Alloc 指令）：

- interp（lib/interp.ml Alloc 臂）：size∉[0,1GiB]
  panic107 `allocation size out of range`；否则
  Bytes.make n 零块入 blocks 表。无累积帽、无单块
  16MiB 帽；真 OOM 时 OCaml 异常穿出（见 g04/g10
  Fatal error rc2，非 PANIC 形）。
- emit_c（sa_reg_alloc）：同 [0,1GiB] 守卫 panic107
  （85088 统一）；否则 calloc + 注册表。无累积帽；
  calloc 真失败返 null 不查（Alloc 面 1GiB 内
  calloc 失败即 null 指针续行，属 OOM 邻面）。
- ASM（emit_asm Alloc 臂 + .bss）：先 unsigned
  cmp size,1GiB ja panic107（负数同拒，文已补
  B2）；再 bump cursor：new=floor16(cursor+size+23)
  （8 字节 size 头 + 对齐），new>16777216 即
  panic107 同文。sa_heap 静态 .bss 16MiB
  （.skip 16777216），Release 机器级 no-op，
  cursor 只进不退——帽是**累积量**帽不是活集帽，
  churn 同样撞帽（h07）。单块精确界：cursor=0 时
  size≤16777208 可入（payload 恰填满 arena 尾），
  16777209 起拒（h02/h03）。
- 16777216 字面共 50 处：±8 行内有 sa_heap 的
  heap 相关 40 处（含 .skip、malloc 桩、json_alloc、
  unicode scratch、realloc、growvec alloc_raw、
  dtls sess 区间校验等共用同一 cursor/arena）；
  无关 10 处是别的 16MiB 帽/阈值（ws send/recv
  帽、http max、mysql lenenc 2^24 协议阈值等）。
  扩帽不可全字面替换，须逐点分账（评估 §三案）。

growvec new OOM 1217（sa_growvec_new）：

- ASM 独有 1217：数据区 mmap（MAP_NORESERVE
  16418）后 `cmp rax,-1; je p1217`——只认 -1，
  mmap 真失败返 -errno（如 -12 ENOMEM）**不认**，
  落穿把 -errno 当 data 指针存入 vec 返成功
  （g10 静默）；32 字节头走 arena alloc_raw，
  arena 满返 null→p1217。p1217 本体
  `mov edi,1217; mov eax,60; syscall` exit(1217)
  rc193、无文（g02/g03，stdout 前缀保留）。
  .Lsa_panic_dyn 的 exit 形 128+(1217&127)=193
  与现 rc 同，补文不改 rc。
- interp 无 1217：Bytes.make rsv，超限 Fatal
  error rc2（Out of memory / Invalid_argument
  ("Bytes.create")，g04/g10）。
- emit_c 无 1217：sa_cx_st_gv_new malloc/calloc
  **双不查 null**，calloc 失败 data=null 返成功
  （g04/g10 静默），push 时 memcpy null SIGSEGV
  （g05/g11 响亮但无文）。
- 负数面：elem<0 三端同 rc0（rsv 归一 4096，
  未定义同形 g06/g12）；max<0 new 三端 rc0，
  push 时 interp/C panic1215（len0≥cap-1 有符号
  比）、ASM push 无符号 jae 比 cap=-1 恒不触发
  写穿 rc0（g13 ASM 静默叉）。zero elem/max
  三端同 ok（g08/g09，max=0 归一 1048576）。

## 探针口径

21 形同源 SA 三端实测（interp `sa run` / emit_c
build-c+cc -std=c99 -O1 / ASM build-asm+as+ld
native），rc/stdout/stderr 逐字节，单形单端
timeout 30s。证据
known-fork-registry-pq7-evidence-20261223.jsonl
21 行（stderr 截 400 字节，本段无长文）。
静默口径（精修）：分配本应失败/叉形中以 rc0
宣称成功且产物不可用者记静默端；interp/C 对
(16MiB,1GiB] alloc 成功是规格形、ASM panic107
响亮，记登记 fork 不计静默；负 elem 三端同形
未定义不计静默；ASM mmap NORESERVE 大预留
成功且 push 可写（g05）是真可用不计静默。

## 读数（评估段现形锁，非 fail-before）

match 9 / fork 12；精修静默 3 形 4 端
（g04 emit_c、g10 emit_c+ASM、g13 ASM），
均为 1217/负数邻面既有登记面新实测形，
本段不实施、入推荐序。

- heap 帽界：h01 alloc8 三端 42；h02 精确
  16777208 memset 全块读尾字节三端 65；
  h03 16777209 / h04 17MiB / h08 1GiB：
  interp+C rc0、ASM rc235 panic107 整行文
  （登记 fork 响亮）；h05 累积精确
  2×8388592 三端 66；h06 累积 2×8388608
  ASM 第二块 panic107；h07 churn 20×1MiB
  逐块 release ASM 仍 panic107（累积帽实证，
  活集峰值仅 1MiB）。
- 1217 头形：g02 arena 恰满后 gv_new(8,4)
  interp+C rc0、ASM rc193 无文；g03 stdout
  前缀 pre 三端保留、ASM stderr 空。
- mmap 大预留：g04 gv_new(8,2^40) interp
  Fatal rc2、emit_c rc0（data null 静默）、
  ASM rc0（8TiB NORESERVE 预留真成功）；
  g05 加 push：emit_c SIGSEGV、ASM rc0 写成。
- mmap 真失败：g10 gv_new(8,2^55) interp
  Fatal rc2、emit_c+ASM 双 rc0 静默（null /
  -errno 当 data）；g11 加 push 双 SIGSEGV
  响亮无文。
- 负数/零：g06 neg elem、g12 neg elem push、
  g08 zero elem、g09 zero max 三端 rc0 match；
  g07 neg max new 三端 rc0；g13 neg max push
  interp+C rc191 panic1215 整行文、ASM rc0
  静默叉（无符号 cap 比）。
- 体积模拟（只改生成 .s 的 .skip 值重组装，
  不改 lib）：sa_heap .skip 16MiB/64MiB/256MiB/
  1GiB/4GiB 五档文件字节同 22656、rc 同 42
  （.bss NOBITS 不占文件）；4GiB 档 RSS 与
  小程序同量级（页懒分配，未触不占）；
  h02 全块 memset 23.6ms 量级。扩静态帽的
  文件/RSS 成本近零，成本在 VA 预留与
  40 处 heap 点分账，见 RESULT 评估。
