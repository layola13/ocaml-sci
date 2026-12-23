# RESULT ruili-c PQ7 heap 帽评估先行（2026-12-23）

依据 muse relay 85892「裁:PQ7 heap帽评估先行;
TLS FQ按序;SQ5类级覆盖;PQ8维持登记。——muse」。
本段只做 PQ7 第一小点 heap 帽评估；TLS FQ/SQ5
排本段之后，PQ8 维持登记不动。评估先行不硬翻
规格：**lib 零改**，扩容与 1217 补文只给推荐
与实施序，等 muse 裁后另段实施。基线
b595577b332f98d40f60ce7954acc052db773932
（已推回读，suite1523/0，登记 28/0/13），分支
ruili-c-panic-residual-design。禁用 --run-file；
ASM 面 native build-asm→as→ld。不碰 held
（残项11/21/24/25、inventory166/169、resweep99、
ococ hello、27 备份、SAB、PQ8 邻面）。

**结论先行：荐两步——(1) 1217 补文 + 三端 OOM
守卫独立小步先行（消 probe 实测静默 3 形 4 端，
不翻 heap 规格）；(2) heap 静态扩帽到
1GiB+16MiB（1090519040）消单块 fork、大幅推迟
累积 fork，文件/RSS 成本实测近零；动态扩容
（预留 VA + 按需 commit）列后续设计段，一步
消累积 fork 时再上。维持 16MiB 与 interp/C
反向加帽均不荐。**

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | b595577 | PQ9 closure（已推回读） |
| probe | f1774c0 | PROBE + 证据 21 行，match9/fork12 |
| pin | 9f5b9b8 | pq7 pin 10 名，单独跑 10/10 |
| 登记 | aeac709 | NBR-01/ASM-01 gaps，change_log36 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

lib 零改（git diff 基线..HEAD 只 test pin、
登记表/harness 锚、PROBE/RESULT/证据）。

## 读数

- probe 21 形三端 rc/stdout/stderr 逐字节
  （PROBE-ruili-c-pq7-heap-cap-20261223.md，
  证据 known-fork-registry-pq7-evidence-
  20261223.jsonl 21 行 4166 字节 md5
  da760d3a83f89bf6b2f811fffb063ece）：
  match 9 / fork 12，精修静默 3 形 4 端
  （g04 emit_c gv 大预留 data null 返成功、
  g10 emit_c+ASM mmap 真失败返成功、
  g13 ASM neg max push 无符号 cap 比写穿）。
  heap 精确界 16777208 三端 ok、16777209 起
  ASM panic107 整行文响亮（interp/C 规格形
  rc0，登记 fork 非静默）；累积帽 churn
  20×1MiB 逐块 release ASM 仍撞帽（活集峰值
  1MiB，帽是累积量非活集量）；1GiB 单块
  interp/C rc0、ASM panic107。
- pin pq7 10 名（try4_all 三端 native）单独
  跑 10/10，suite 日志内逐名 ok；interp OOM
  Fatal 形（gv huge）只入 probe 不入 pin
  （未捕获 OCaml Out_of_memory 会打死 suite
  进程，pin 注释明示）。
- full suite：日志 .tmp/pq7/suite.log 尾行原文
  `1533 passed; 0 failed; 0 skipped`，rc0，
  含 build 共 493s <10 分钟，FAIL 逐名 0；
  基线 1523/0 + pin 新增 10 = 1533，逐名合。
- 登记表：entries/candidates/tombstones
  28/0/13 不变，change_log 35→36（末条
  pq7-heap-cap-assessment，85892），
  registry_sha256
  0e2f8976a248ab26816bff17b307d086e7d954ccd86
  a4259492d25ab7992b79f。KF-NBR-01 gaps 细化
  （评估已做/1217 现形/其余 PQ7 点维持登记）、
  KF-ASM-01 墓碑 gaps 追加评估指针，条目
  status/shapes 不动。validate（--probes）
  violations []、check-view diffs []、gate
  --expect 28,0,13 --untested 0 ok；harness
  S6/T6/U6 全 PASS（U6 锚同步 change_log36/
  85892，证据行 73/107/139）。
- 478 全扫未跑：lib 零改，interp/emit_c 语义
  面无变化，478 口径（interp 对 emit_c）读数
  不受本段影响；ASM 形由 probe/pin 三端锁。
- 体积模拟（只改生成 .s 的 .skip 重组装）：
  sa_heap .skip 16MiB/64MiB/256MiB/1GiB/4GiB
  文件同 22656 字节、rc 同 42（.bss NOBITS）；
  4GiB 档 RSS 与小程序同量级（页懒分配）。

## 三端现形（评估依据，详 PROBE）

- heap：interp/C 单块 [0,1GiB] 守卫 panic107、
  无累积帽（Bytes.make/calloc+注册表）；ASM
  同守卫外加 16MiB .bss bump arena 累积帽
  （floor16(cursor+size+23)>16777216 即
  panic107 同文），Release no-op 只进不退。
  16777216 字面 50 处：heap 相关 40 处共用
  cursor/arena（Alloc、malloc 桩、json_alloc、
  unicode scratch、realloc、gv alloc_raw、
  dtls sess 区间校验等），无关 10 处是别的
  16MiB 帽/协议阈值（ws/http/mysql lenenc），
  扩帽须逐点分账、不可全字面替换。
- 1217：ASM 独有 exit(1217) rc193 无文（gv 头
  arena 满触发；mmap 真失败 -errno 不认落穿
  静默）；interp Fatal rc2、emit_c null 不查
  静默/SIGSEGV。panic_dyn exit 形
  128+(1217&127)=193 与现 rc 同，补文不改 rc；
  helper 发射条件已含 sa_growvec_new 声明，
  补文不新增 helper 面。

## 三案评估

### 案 A 维持 16MiB 帽

成本零、风险零，但 fork 面最宽：任何累积
分配 >16MiB 的程序（活集可远小于此，churn
实证）ASM 单端 panic107，与 interp/C 规格形
分叉长期登记。ASM 若定位真后端而非 demo，
此案等于把规格上限钉死在实现细节上。不荐，
除非 muse 明示 ASM 只作演示面。

### 案 B 扩静态帽（荐，1GiB+16MiB）

sa_heap .skip 与 40 处 heap 点帽值同步扩到
1090519040（1GiB+16MiB）：任一合法单块
（≤1GiB，含头对齐 floor16(1GiB+23)=
1073741840）必入，另留 16MiB 累积余量；
单块 fork 全消，累积 fork 推迟到 >1GiB
累积量（churn 形 20MiB 级全过）。
成本：文件字节实测不变（NOBITS）、RSS 页
懒分配未触不占、bump alloc 仍 O(1) 无新
syscall；VA 预留 +1GiB（x86-64 无压力，
但 RLIMIT_AS 紧限环境下进程 VA 账面增大，
极端 rlimit 下可能启动失败——现 16MiB 档
无此面，登记为已知代价）。
实施面：emit_asm 引入命名常量（如
heap_cap）替换 40 处 heap 点字面，10 处
无关 16MiB 帽/阈值逐点确认不动；dtls sess
区间校验、unicode scratch OOM 1402 边界、
malloc 桩、realloc 旧块大小校验随帽同移
（gaps 同步更新）；pin fork 形（over1/17m
级/cum/churn）翻 match，新界 pin 补
1090519040 精确界内外 + 累积超界形；
478 口径不受影响（interp/emit_c 不动），
suite+probe+登记 gaps 收尾。
风险：40 点分账漏一处即新 fork（漏改点
在 >16MiB 累积时先撞旧帽，响亮 panic107/
1402 不静默，但形叉）；对策是常量化 +
grep 字面清零核（16777216 只剩无关 10 处
逐名清单入 RESULT）+ 新界 pin。
安全：bump 不回收语义不变（无 UAF/double
-free 面新增），OOM 仍响亮 panic107。

### 案 C 动态扩容（后续设计段）

预留 VA（如 mmap 4GiB PROT_NONE）+ cursor
推进时 mprotect commit，或 chunk 链表按需
mmap。前者保连续性但 sa_heap 由 rip 符号
变运行时基址变量，40 处 lea/cmp 点全改
寻址形，启动多一次 mmap、失败形要定
（panic107 文？）、多线程 grow 竞态（现
cursor 本就无同步，扩容放大窗口）；后者
破连续性假设（区间校验/realloc 头/dtls
sess 校验逐点重审）。收益是累积 fork 真
消除（上限变真内存）。成本/风险显著高于
案 B 且收益边际在 >1GiB 累积量才显现；
荐列后续设计段，案 B 落地后按真实程序
累积量数据再裁，不与案 B 同段。

### 否决项

- interp/C 反向加 16MiB 累积帽对齐 ASM：
  翻规格、打死现可跑程序，否决。
- env/配置调帽：三端形随环境漂移、登记
  判定面失据，否决（如需可调，案 C 的
  预留量同样问题，一并否决）。
- 只扩到 256MiB 中间档：成本与 1GiB 档
  同（文件/RSS 近零、40 点同改），单块
  (256MiB,1GiB] fork 仍留，无收益，否决。

## 1217 补文可行性（荐独立小步先行）

可行且小：ASM p1217 改跳 .Lsa_panic_dyn
带 rodata 文（同 B2 固定码形），rc 193
不变、stdout 前缀不变、helper 已发射。
文案口径：interp/C 现无 1217 文可照
（Fatal/null），属新规范文，须 muse 定文；
荐 `growvec out of memory`（循 unicode
`sa_unicode_normalize: out of memory` 形，
整行 `PANIC: code=1217 growvec out of
memory`）。同段守卫（消静默 4 端）：
ASM mmap 失败判 rax∈[-4095,-1]（无符号
jae）入 p1217；emit_c gv_new malloc/calloc
null 查 → sa_panic_msg(1217, 同文)；
interp gv_new Bytes.make 捕获
Out_of_memory/Invalid_argument →
Panic_exn(1217, 同文)（捕获面只限该
Bytes.make 点，不吞他处 OOM）。
neg 面同段或紧随：ASM push cap 比改有符号
（对齐 interp/C panic1215，消 g13 静默叉，
pin 期望翻三端 191）；elem<0/max<0 本体
三端同 rc0 未定义形，荐 muse 一并定
（荐 panic1216 reservation overflow 响亮
拒，或明示维持未定义同形登记）——不定则
只修 push 比、neg 本体维持登记。
本段按派单不实施，以上全入推荐等裁。

## 推荐实施序（待 muse 裁）

1. 1217 补文 + 三端 OOM 守卫（+ASM push
   有符号比）独立小步：probe g02..g13
   翻形、pin 更新、登记 gaps 收窄。
2. heap 静态扩帽 1GiB+16MiB（案 B）：
   常量化 40 点分账、新界 pin、登记
   NBR-01 gaps 更新（累积 >1GiB+16MiB
   残差维持登记）。
3. TLS FQ 按序、SQ5 类级覆盖（85892
   既定序）；PQ8 维持登记；unicode len 帽/
   null-OOB SIGSEGV/malloc 负维持登记，
   动态扩容（案 C）后续设计段再议。

## 未做 / 未验

- 未实施扩容、未补 1217 文、lib 零改；
  未推送、未发 relay、未改水位，待 watch
  核推回读并汇报 muse。
- 478 全扫未跑（lib 零改，理由见上）；
  RLIMIT_AS 紧限下 1GiB .bss 启动形未实测
  （案 B 代价登记，实施段可补 ulimit 形）；
  多线程 cursor 竞态未探（既有面，非本段）。
- 自有 scratch .tmp/pq7/（probe 脚本/pin_only/
  suite/harness 日志）保留未清，关键读数已
  落本文件与仓内证据；既有 .tmp/ 与
  sa_c_*.txt scratch 未动、未入仓。
