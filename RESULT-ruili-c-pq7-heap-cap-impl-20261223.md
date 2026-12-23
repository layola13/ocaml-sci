# RESULT ruili-c PQ7 heap 帽实施（2026-12-23）

依据 muse relay 86022「裁:1217文案growvec out of
memory,neg/max panic1216,扩帽1GiB+16MiB。——muse」，
实施 PQ7 评估段（头 450240e，RESULT-ruili-c-pq7-
heap-cap-20261223.md）三项推荐。基线
28cb4ab8d8cea7e60283d8c11c5e4221a619a4d1（TLS FQ
收口，已推回读，suite1534/0，登记 28/0/13，
change_log37），分支 ruili-c-panic-residual-design，
开工现读 HEAD/分支一致、tracked 干净。动态扩容
不在本段。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB）、SQ5、PQ8。禁用 --run-file；ASM 面 native
build-asm→as→ld。

**结论：三件全落地。1217 整行文 `PANIC: code=1217
growvec out of memory` 三端 exact（rc193 不变）+
OOM 守卫消静默；neg/max/i63 三端 panic1216
`growvec reservation overflow`（rc192）；静态扩帽
heap_cap=1090519040（1GiB+16MiB）常量化 40 处，
单块 fork 全消、累积 fork 推迟到 >1GiB+16MiB。
probe 29 形 before match9/fork20 → after
match25/fork4，静默 0；pin 17/17；suite
1541/0。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 28cb4ab | TLS FQ 收口（已推回读） |
| probe | c4cbe75 | PROBE + 证据 before 29 行，match9/fork20 |
| 实施1 | dffcd7b | 1217 补文+三端 OOM 守卫+neg/max panic1216 |
| 实施2 | 87d2669 | 扩帽 heap_cap 常量化 40 处，证据 after 追加 |
| pin | 17264d2 | pq7 pin 10→17 名，单独跑 17/17 |
| 登记 | 9d1140d | KF-NBR-01 gaps/shapes，change_log38，U6 锚 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- 1217：ASM p1217 改跳 .Lsa_panic_dyn 带 rodata
  文（21 字节），mmap 失败判 rax∈[-4095,-1]
  （cmp -4095, jae）入 p1217，头 arena 满同入；
  emit_c gv_new malloc/calloc null 查 →
  sa_panic(1217)（表补 case）；interp 数据
  Bytes.make 捕获 Out_of_memory/
  Invalid_argument → Panic_exn(1217, 同文)，
  捕获面只限该点。stdout 前缀保留、rc193 不变。
- neg/max：gv_new 入口 elem<0 或 max<0（i63
  归一后；ASM 补 shl/sar i63 归一对齐
  interp/C）→ panic1216 既有文；zero elem/
  zero max 维持 ok；ASM push cap 比 jae→jge
  有符号（对齐 panic1215，neg max 已在 new
  拒、push 形不可达，守卫对齐）。
- 扩帽：emit_asm 命名常量 heap_cap=1090519040
  /heap_cap_s，16777216 字面 50 处分账——heap
  相关 40 处（Alloc、malloc/realloc 桩、
  json_alloc、unicode scratch、gv alloc_raw、
  dtls sess 区间校验、.bss .skip 等，±8 行内
  有 sa_heap 判据）常量化同移；无关 10 处不动
  逐名：http req max 默认、http resp_send_v2/
  stream_write_v2 too-large、ws server read
  clamp×2、ws server write too-large、tls
  server ctx cert/key len 帽×2、ws client recv
  max、mysql lenenc 2^24 阈值。grep 字面清零
  核：16777216 只剩该 10 处，heap_cap_s 40 处。

## 读数

- probe 29 形（旧 21 + 新 8：累积精确填满/
  超帽/头1217/i63×2/1217-pre/64MiB/churn64）
  三端 rc/stdout/stderr 逐字节，证据
  known-fork-registry-pq7impl-evidence-
  20261223.jsonl 58 行（before29+after29）
  11157 字节 md5 db74655f95b0a3d25aa5ef334a9efad2。
  重形（1GiB 级 h08/n01/n02/n03）跳 interp
  （Bytes.make 触全页，探时 VM 可用内存约
  346MiB），证据 interp=null 明示；emit_c
  calloc 懒页、ASM .bss 懒页照跑。
  before match9/fork20（1217 无文 g02/g03、
  静默 g04 emit_c、g10/n06 emit_c+ASM、
  neg g06/g07/g12 三端 rc0、g13 ASM 写穿、
  n04 ASM 静默、帽界 16777208 精确/16777209
  起 ASM panic107）。
  after match25/fork4，静默 0：fork 四形全
  响亮/真可用登记——g04/g05 ASM 8TiB
  NORESERVE 真预留 rc0（interp/C panic1217）、
  n02 累积超帽（1GiB+16777200）ASM panic107
  rc235 整行文（C rc0，累积残差）、n03 精确
  填满后 gv_new ASM panic1217 整行文+pre
  前缀（C rc0 pre）。精确界 n01 累积填满
  1GiB+16777192 C/ASM 同 rc66；h03/h04/h06/
  h07/h08/n07/n08 旧 fork 全翻 match；
  g10/g11/n06 三端 panic1217 exact；
  g06/g07/g12/g13/n04/n05 三端 panic1216
  exact；g08/g09 zero 三端 ok。
- pin pq7 17 名（try4_all 三端 native 16 +
  cap 文本 check 1）单独跑 17/17，suite 日志
  内逐名 ok。精确累积界/超帽/头1217 重形
  probe 锁 + cap 值文本锁（.skip/cmp
  1090519040 各 1、16777216 计数 0），不入
  suite pin（interp 在 suite 进程内触 1GiB）；
  g04/g05 NORESERVE fork probe-only。
- full suite：首跑 /tmp tmpfs 被既往 suite
  scratch（ocaml_sci_c/asm 目录约 291MiB）占满，
  627 ok 处 No space left 中断（非代码 FAIL，
  sweep_combo_resweep41 cc failed 随之）；清
  stale scratch 后 TMPDIR 指向工作区重跑，
  日志 .tmp/pq7impl/logs/suite2.log 尾行原文
  `1541 passed; 0 failed; 0 skipped`，rc0，
  478s <10 分钟，FAIL 逐名 0。名集差：基线
  1534 + pin 净增 7（10→17，含 fork 形翻
  ok/panic1216 改名）= 1541，逐名合。
- 登记表：entries/candidates/tombstones
  28/0/13 不变，change_log 37→38（末条
  pq7-heap-cap-impl，86022），registry_sha256
  ce216d8bc46f535a3e695445c5b2f1bb761ad7a06d6d003be09ddfead57c33ca。
  KF-NBR-01 gaps/shapes/last_seen 更新（实施
  落地/累积残差/NORESERVE fork/RLIMIT_AS
  代价），KF-ASM-01 墓碑 gaps 追加指针，
  条目 status 不动。generate 重生成视图后
  validate（--probes）violations []、check-view
  diffs []、gate --expect 28,0,13 --untested 0
  ok；harness S6/T6/U6 全 PASS（U6 锚同步
  change_log38/86022，证据行 73/107/139）。
- 478 全扫未跑，口径：478 是 interp 对 emit_c
  语料口径；本段 interp/emit_c 改动只在
  gv_new neg（两端同 panic1216）与 OOM 失败
  路径（两端同 panic1217 整行文），等价性由
  两端同改 + probe exact 锁，ASM 帽不在 478
  口径内。语料若含 neg/OOM 形，读数只会同形
  移动不产生新 mismatch；未跑不冒认读数。

## 安全 / 性能 / 体积

- 体积（h01 小程序 ASM，前后同形）：文件
  22656 字节不变（.bss NOBITS）；.bss size
  19640352 → 1093382176（+1073741824 恰
  1GiB）；wait4 maxrss 7236 → 7304 KiB
  （同量级，页懒分配未触不占）。
- 性能：bump alloc 仍 O(1)、无新 syscall；
  neg/OOM 守卫 O(1) 常数检查；扩帽不改
  热路径指令数（cmp 立即数同形）。
- 安全：bump 不回收语义不变（无 UAF/double-
  free 面新增）；OOM/neg 由静默/无文改响亮
  panic 整行文；mmap -errno 落穿面关闭。
  代价：VA 预留 +1GiB——ulimit -v 256MiB 下
  ASM 小程序启动 segfault rc139（.bss 映射超
  VA 限），ulimit -v 2GiB 下 rc42 正常；紧
  RLIMIT_AS 环境登记为已知代价（gaps 已记）。

## 未做 / 未验

- 动态扩容（预留 VA + 按需 commit）未做，
  后续设计段；累积 >1090519040 fork107、
  NORESERVE 大预留 fork、unicode len 帽/
  null-OOB SIGSEGV/malloc 负维持登记；
  SQ5/PQ8 未动。
- 重形 interp 端未跑（h08/n01/n02/n03，
  内存因，证据 null 明示）；精确界 suite pin
  以文本锁代（理由见上）；unicode scratch
  OOM 边界、dtls sess 区间校验、malloc 桩/
  realloc 旧块校验随帽同移未专项探（suite
  覆盖 + 常量化分账）；多线程 cursor 竞态
  未探（既有面）；RLIMIT_AS 只测 256MiB/2GiB
  两点；478 未跑（口径见上）。
- 未推送、未发 relay、未改水位，待 watch 核
  推回读并汇报 muse。自有 scratch
  .tmp/pq7impl/（probe 脚本/pin_only/suite 与
  harness 日志/work）保留未清，关键读数已落
  本文件与仓内证据；既有 .tmp/ 与 sa_c_*.txt
  scratch 未动、未入仓；/tmp 既往 suite
  scratch 大目录已清（ephemeral 测试产物）。
