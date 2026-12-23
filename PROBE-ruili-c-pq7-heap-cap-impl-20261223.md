# PROBE ruili-c PQ7 heap 帽实施（2026-12-23）

依据 muse relay 86022「裁:1217文案growvec out of
memory,neg/max panic1216,扩帽1GiB+16MiB。——muse」，
实施 PQ7 评估段（RESULT-ruili-c-pq7-heap-cap-
20261223.md，头 450240e）三项推荐：1217 补文+
三端 OOM 守卫、neg/max panic1216、静态扩帽
1GiB+16MiB（1090519040）。动态扩容不在本段。
基线 28cb4ab8d8cea7e60283d8c11c5e4221a619a4d1
（TLS FQ 收口，已推回读，suite1534/0，登记
28/0/13，change_log37），分支
ruili-c-panic-residual-design，开工现读 HEAD/分支
一致、tracked 干净（既有 .tmp/、sa_c_*.txt 等
scratch 未动未入仓）。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB）、SQ5、PQ8。禁用 --run-file；ASM 面 native
build-asm→as→ld。

## 设计面（现读代码）

- 1216 既有文案三端 exact `growvec reservation
  overflow`（interp Panic_exn / emit_c sa_panic
  表 / ASM .Lsa_panic_msg_gv_new，rc192）。
  neg/max 本体：gv_new 入口 elem<0 或 max<0
  （i63 归一后，interp/C 现形口径；ASM 补 i63
  归一对齐，见 n04/n05 fail-before 叉）→
  panic1216 同文。zero elem/zero max 维持 ok。
  ASM push cap 比 jae→jge 有符号（对齐
  interp/C panic1215；neg max 已在 new 拒，
  push 形不可达，守卫对齐）。
- 1217 文案 exact `growvec out of memory`
  （21 字节，整行 `PANIC: code=1217 growvec
  out of memory`，rc193 不变）：ASM p1217 改
  跳 .Lsa_panic_dyn 带 rodata 文（helper 发射
  条件已含 sa_growvec_new）；ASM mmap 失败判
  rax∈[-4095,-1]（cmp -4095, jae）入 p1217，
  头 arena 满同入；emit_c gv_new malloc/calloc
  null 查 → sa_panic(1217)（表补 case）；
  interp gv_new 数据 Bytes.make 捕获
  Out_of_memory/Invalid_argument →
  Panic_exn(1217, 同文)，捕获面只限该点。
- 扩帽：emit_asm 命名常量 heap_cap=
  1090519040（1GiB+16MiB），16777216 字面
  50 处分账：heap 相关 40 处（±8 行内有
  sa_heap：Alloc、malloc/realloc 桩、json_alloc、
  unicode scratch、gv alloc_raw、dtls sess 区间
  校验、.skip 等）常量化同移；无关 10 处不动
  （http req max 默认、http resp_send_v2/
  stream_write_v2 too-large、ws server read
  clamp×2、ws server write too-large、tls
  server ctx cert/key len 帽×2、ws client recv
  max、mysql lenenc 2^24 阈值）。新精确界：
  单块守卫仍 [0,1GiB]，cursor=1073741840
  （floor16(1GiB+23)）后余 16777200，累积
  精确填满第二块 16777192、16777200 起
  ASM panic107（登记残差，累积 >帽）。
  .bss NOBITS 文件字节/RSS 页懒分配实测披露，
  RLIMIT_AS 紧限形补测。

## fail-before（29 形，旧 21 形 + 新 8 形）

同源 SA 三端（interp `sa run` / emit_c
build-c+cc -std=c99 -O1 / ASM build-asm+as+ld
native），rc/stdout/stderr 逐字节，单形单端
timeout 30s。重形（h08/n01/n02/n03，1GiB 级）
跳 interp（Bytes.make 触全页，探时 VM 可用
内存约 346MiB，防 OOM 污染读数；emit_c calloc
懒页、ASM .bss 懒页照跑），证据 interp=null
明示。证据 known-fork-registry-pq7impl-
evidence-20261223.jsonl（before 29 行，after
同形追加）。

读数 match9 / fork20：

- heap 帽：h03 over1（16777209）/h04 17MiB/
  h06 累积 over16m/h07 churn20/h08 1GiB/
  n07 64MiB/n08 churn64/n01 累积精确填满
  （1GiB+16777192）ASM 全 panic107 rc235
  整行文，interp/C rc0（n01 C rc66）——登记
  fork 响亮；h02 精确 16777208 三端 65、
  h05 累积精确三端 66（旧界内 ok）。
  n02 累积超新帽形 ASM 同 panic107（实施后
  仍 fork107，残差锁）；n03 填满+gv_new
  ASM 先撞 alloc panic107（1217 头形未达）。
- 1217 无文/静默：g02/g03 头 arena 满 ASM
  rc193 stderr 空（pre 前缀保留）；g04
  gv_new(8,2^40) interp Fatal rc2、emit_c
  rc0 静默（calloc null）、ASM rc0（8TiB
  NORESERVE 真预留可用，非静默）；g05 加
  push emit_c SIGSEGV、ASM rc0 写成；
  g10 gv_new(8,2^55) interp Fatal rc2、
  emit_c+ASM 双 rc0 静默（null/-errno 当
  data）；g11 加 push 双 SIGSEGV；n06 同
  g10 带 pre 前缀三端同形叉。
- neg/max 现形：g06 neg elem/g07 neg max/
  g12 neg elem push 三端同 rc0（裁后属应拒
  静默）；g13 neg max push interp/C panic1215
  rc191 整行文、ASM rc0 静默叉（无符号比）；
  n04 i63 elem（2^62）interp Fatal rc2、
  emit_c panic1216 rc192、ASM rc0 静默
  （mmap -errno 落穿）；n05 i63 max（2^62）
  interp/C rc0、ASM panic1216 rc192（imul
  jo）——i63 归一+neg 拒后三端同 1216。
  g08 zero elem/g09 zero max 三端 rc0 ok。
- 体积基线（h01 小程序 ASM）：文件 22656
  字节，.bss NOBITS size 0x12bb020=19640352
  （含 16MiB heap + 其他 .bss），
  wait4 maxrss 7236KiB，ulimit -v 256MiB
  下 rc42 正常。

静默口径（裁后目标形）：应拒/应失败形 rc0
宣称成功记静默——fail-before 静默形
g02/g03（ASM 无文 rc193 属响亮无文，单列）、
g04 emit_c、g10/n06 emit_c+ASM、g06/g07/g12
三端、g13 ASM、n04 ASM。实施后闸：静默 0
（g04/g05 ASM NORESERVE 真可用 rc0 除外，
登记 fork；n02 累积超帽 fork107 响亮残差）。
