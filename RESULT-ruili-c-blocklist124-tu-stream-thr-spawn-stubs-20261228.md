# RESULT ruili-c 段124 分TU/流式立项 probe+设计 + 三 weak stub 真实现（2026-12-28）

依据 muse relay 102728「裁定：段123完后分TU/流式
立项优先于下一extern批；试拼冻结面不让路，等BEAR
结论。L_SET等komodo修、三weak stub你补。——muse」
与 102793 续段124。基线
a33063d79f742d74b52afb204b9df63d91d85a39
（段123头，开工现读复核 branch/HEAD 合、tracked
干净，仅既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
背景读数引 komodo C 链 RESULT（主会话 as-is）：
hello rc1 卡 weak stub sa_sigprocmask，另
sa_thr_create/sa_thr_join 无真实现；ococ194 SA
161854771B/5447755行/extern130，emit_c 触发
64MiB cap，抬cap探针 854s 未完峰值 4141MB 无 C
产物。komodo 仓库/对接本段未碰。held 项
（resweep99 收尾、residual11/21/24/25、
inventory166/169、ococ hello 等）、SAB、47 类型
差（待 BEAR）一律未碰；刀五删文本解析未做；
BEAR 试拼期冻结 emit_c 接口与 build-c 接线，
本段只做内部登记与内部真补（bin/ 与
lib/compile.ml 对基线 diff 0 行现读核）；
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不合并 ruili-c。

**结论：分TU/流式立项 probe+设计落盘
（DESIGN 206行），三 weak stub 真实现闭合且
切默认，默认输出与段123逐字节等价，闸过。**
本段是立项段不是切默认段：分TU/流式只
probe+设计+待裁，零默认输出形状变化；
三 stub 内部真补不改冻结接口，语义不明处
登记待裁不猜。语料无一例声明三名，
fam_aligned/uncovered 94361/245 不变，
478 mismatch 0 不变。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a33063d | 段123头 |
| checkpoint | 8da1fbe | DESIGN 206行：三 stub 现状/真补方案、分TU合成缩放 probe、分相、A/B/C 设计、待裁四项（标 unproven 先落盘） |
| shadow | be3541b | core_externs 增三名 + emit_core 三臂 + 条件 chunk thr_spawn_decl + core_batch_refs 三臂，extern_core_thr_spawn_cut=false，shadow 双跑零差 |
| 切默认 | 6cee52f | 翻 extern_core_thr_spawn_cut，三体 verdict/refs/span 读声明，逐条目守卫回退 |
| pin | 3239089 | blocklist124 pin 7 名 |
| 登记+证据 | 4703945 | change_log163、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

前四提交由前任 worker 落盘后超时中断，
本轮只做收口：复核 HEAD 3239089/分支/
tracked 干净与 watch 现读一致，读 DESIGN
全文与四提交 diff 核三 stub 与 pin 口径，
未发现真缺陷，未重做已落部分；定版验证、
registry 与本 RESULT 为本轮补齐。

## 三 weak stub 真实现

- 现状（现读）：三名在本树 lib/ 全无
  （emit_c/interp/emit_asm/referee grep 0
  命中），是 komodo 前端新 extern，无 pin
  语义可镜像，未知 extern 走 weak stub
  发射点。声明 sa_sigprocmask(how: i32,
  set: u64, &old: ptr) -> i32；
  sa_thr_create(*entry: ptr, arg: u64,
  stack_bytes: u64, &out: ptr) -> i32；
  sa_thr_join(handle: u64, &out: ptr)
  -> i32。调用点语义证据（hello.sa
  bootstrap/entry/create_os）：先
  sigprocmask(0,-1,&blk) 屏蔽全部存旧
  mask，spawn 大栈线程跑 entry(&blk)，
  join 后以 entry 返回码 sys_exit；entry
  内 sigprocmask(2,saved,&out) 恢复；
  create 失败 c!=0 打印 "errno "+(-c)。
  即 how 0/2 与 POSIX SIG_BLOCK/
  SIG_SETMASK 值合，create 失败 -errno，
  join &out 收 entry 返回码，entry 形
  u64(*)(u64)。
- 实施面（lib/emit_c.ml 内部，接口与
  build-c 接线未动）：core_externs 增三名；
  emit_core 三臂（arity 守卫 n>=3/4/2，
  守卫下仍 weak stub 登记）；
  core_batch_refs 三臂 + 独立 cut 标记
  extern_core_thr_spawn_cut（段116-123
  批 shadow 期保持 cut）；helper 独立条件
  chunk thr_spawn_decl（仅声明三名之一时
  发，不进 thr chunk 本体，免存量 thr
  程序字节变；pp/原型前导 unnamed root，
  sa_cx_sigprocmask/sa_cx_thr_trampoline/
  sa_cx_thr_create/sa_cx_thr_join 四定义
  droppable 逐名著录 refs，spawn_box
  unnamed refs）。
- 语义取舍（登记待 muse/komodo 裁，
  hello 只依赖全1 mask + old 回环 +
  -errno，三者任一口径下 hello 都通）：
  1. mask 位序取内核 rt_sigprocmask
     sigset 原形 bit=signo-1，how 0/1/2
     直通 SIG_BLOCK/UNBLOCK/SETMASK，
     old 非空才写，成功 0 失败 -errno
     （linux syscall 14/135，x86_64/
     aarch64/riscv，其余 -38）。备选
     bit=signo 与 sa_signal_pending 约定
     对齐——前端别处构造单信号 mask 时
     两口径差一位，须裁。
  2. thr_create：entry/out 空 -> -22
     不创建（待裁）；stack_bytes>=16384
     才 pthread_attr_setstacksize，0/小值
     走默认栈；handle=pthread_t 原值写
     *out；失败 -errno(pthread rc)；
     trampoline box malloc/free，entry
     返回码经 pthread_join 回收。
  3. thr_join：pthread_join 后 *out=
     entry 返回码（out 空不写）；无效/
     重复 join 返回 -errno 由 pthread 给。
  4. 非 linux：sigprocmask 走
     pthread_sigmask + sigset_t 逐位构造
     （自声明原型）；windows 三者 -38
     (ENOSYS) 登记降级。pthread 原型自
     声明 over unsigned long pthread_t 形
     （residual17 先例），build-c 不带
     -lpthread（冻结接线），glibc>=2.34
     pthread 在 libc 内、旧 glibc/musl
     需 -lpthread 是既有暴露面，登记
     不扩大口径。
  5. interp 无三名：478 语料无此三名
     不受影响；pin 用 build-c+cc 真跑，
     不冒充 interp 差分。interp 补三名
     属 BEAR/pin 面，登记待裁不自扩。
- pin blocklist124 7 名：family_covers
  （三体 extern_core 声明逐字核
  root_names/refs（SA_CORE_LINK+自名+
  helper+每参 sa_p<i>）/piece 1/ws
  [2,1,1]、aligned 257/uncovered 1
  （aes_gcm core 残差）/named 174/
  unnamed 83/families 15/declared 158、
  span 257 exact、fine_anchored 258/
  derived 0、closure_extra 0）、
  decl_conditional、synthetic_shadow_
  uncut、verdict_eq_text、accounting、
  escapes_independent、report_fields_
  byte_eq。A4 定版含 7 名全 ok。
- trio 真跑（.tmp/blocklist124/trio.sa，
  本轮 build-c+cc 重建复跑）：sigprocmask
  全1屏蔽+old 回环、8MiB 栈 create、
  worker tls_set+arg+35、join 收 42、
  SETMASK 恢复，rc0；生成 C 与前任
  trio.c md5 同（a7609581），三名无
  weak stub 体（SA_WEAK 仅宏定义行）。

## 分TU/流式 probe（合成缩放，可复现）

探针 .tmp/blocklist124/gen.py 合成 N 个函数
（每函数 34 指令、1/7 跨函数 call）+ main，
基线二进制 build-c 默认（shrink+constpool
开），墙钟/峰值 RSS。单次上限内，未跑 ococ
全量，N=64000/44MB 一档人工停未取数不冒充。

| N函数 | SA字节 | 墙钟 | 峰值RSS | C字节(默认) |
|---|---|---|---|---|
| 2000 | 1371140 | 1.27s | 153.2MB | 17813 |
| 4000 | 2744570 | 2.87s | 284.0MB | 17813 |
| 8000 | 5491425 | 6.98s | 541.7MB | 17813 |
| 16000 | 10997997 | 20.12s | 1059.6MB | 17813 |
| 32000 | 22019713 | 62.34s | 2094.0MB | 17813 |

C 恒 17813：shrink 只留 main 可达链；未
shrink C 在 N=16000 为 52653658B = SA 的
4.8 倍。墙钟每翻倍 ×2.26/2.43/2.88/3.10，
指数 1.17→1.63 且上升（趋向二次）；RSS
线性但常数巨大，约 95MB RSS / 1MB SA。
外推 ococ 162MB：墙钟量级 10^3s、RSS 量级
10^4MB，与 as-is 抬cap 854s 未完/4141MB
同量级（合成函数密度高于 ococ，不作精确
预测）。

分相（N=16000，11MB SA/544003 指令）：
check（parse+verify）4.76s/231.0MB；
build-c 默认 20.12s/1059.6MB；
SA_EMIT_C_SHRINK=0 19.31s/1058.8MB；
SA_EMIT_C_CONSTPOOL=0 20.17s/1059.6MB；
SA_EMIT_C_BLOCKLIST=0 13.20s/612.1MB。
即 blocklist 分析+shrink+constpool 记账约
6.9s/448MB，emit 本体约 8.4s（check 之上），
parse+verify 本身亦超线性嫌疑。热点面：
emit_c_full_blocks_pieces 全文 string +
blocks/families/piece_groups 全量驻留；
blocklist/shrink/constpool 在全文上做分类/
引用闭包；64MiB cap 在 lib/util.ml:137
max_source_bytes（SA_MAX_SOURCE_BYTES 可
抬），flattener 读入即拒。

## 分TU/流式设计（待裁，不切默认）

切分单位候选（按改动面从小到大）：
A. 函数级分 TU：emit 按函数分片输出多 .c，
   共享头（extern 声明/const/helper chunk
   声明去重进 common 头，helper 定义只进
   一个 runtime TU 或 SA_CORE_LINK weak
   每 TU 一份靠链接去重——现 SA_CORE_LINK
   已是 weak，static helper 须改 weak 或
   集中定义，这是主要语义面）；跨 TU 函数
   现为 static，须改外部符号（sa_ 前缀已
   全局唯一形）或生成声明头。cc 并行/
   增量天然。
B. 流式单 TU：emit 边生成边写 channel，
   不驻留全文；但 shrink/constpool/
   blocklist 记账是全文分析，流式须先做
   可达性预分析（函数级引用图，声明面）
   再流式发保留块——等于把 shrink 从文本
   后处理前移为发射前决策，刀五方向。
   内存降、墙钟超线性未必解（parse+
   verify+分析仍全量）。
C. 前端分片（komodo separate 304 units
   已有 .units 产物）：每 unit 一 .sa
   分别 build-c 再链接——emit_c 几乎不动，
   但跨 unit 符号/extern 去重/const 池
   跨 TU、build-c 接线（冻结面）与前端
   接口差须 BEAR/komodo 裁。

与冻结面关系：A/B 都改 emit_c 输出形状
（多文件或字节序），build-c 接线单文件 -o
属冻结面，BEAR 试拼结论前不切默认；C 改
接线更甚。BEAR 结论前可先行：probe/设计/
合成基准、函数级引用图预分析 shadow（与
现 shrink 判定对账、零输出变化）、流式
写出字节等价 shadow——但整串仍驻留时流式
写出不省内存，只证等价不宣称收益。

待裁清单（muse/BEAR/komodo，只登记不自裁）：
1. 三 stub 语义四问（mask 位序、out 空、
   stack 0、interp 补名归属）+ windows
   降级与 -lpthread 暴露面。
2. 分TU 选 A/B/C 与切分粒度（函数数/字节
   上限一 TU）。
3. cap 政策（分TU后 cap 按片还是总量）与
   符号面（static 改外部是否接受、helper
   weak 每 TU vs runtime TU）。
4. 试拼结论前 shadow 预分析/流式等价是否
   先行，还是等结论一并做。

## 测量读数与等价证据（零字节变化）

- 改前基线现读复核（a33063d）：十一形
  四模式默认总量 427630、语料 fam_aligned
  94361/uncovered 245，与段123 final 合。
- shadow（be3541b）/final 复跑：十一形
  四模式 44 份 md5 与基线逐份同（默认
  427630）；语料 363 例（478 中有 C 者）
  四模式 1452 份 md5 与基线逐份同（总量
  逃生 32390255/shrink_only 17620004/
  pool_only 32385693/默认 17616826），
  dual deltas 全 0。逃生
  SA_EMIT_C_BLOCKLIST=0：十一形四模式
  md5 亦与基线逐份同。三逃生独立不变。
- 族/引用/锚定（语料 363 例）不变：
  fam_aligned 94361/94606（99.7%），
  fam_uncovered 245，named 59023，unnamed
  35338，declared 54854，families 5677，
  fine_anchored 94606，fine_derived 0，
  ref_closure_extra_entry 1031，
  ref_fallback 0，ref_edges_source 455734、
  text_sa 279678，span_covered=span_exact
  =94361，span_piece_covered 0，ws 差 0。
  constpool 候选 10456/fine 10456/coarse
  0/gap 0/入池 53 全不变。
- 双跑报告 final：blocks 4083、units
  97677、chunks 97681、coarse_chunks
  94606、gap_bytes 0、text_only 0/
  list_only 0、name_mismatch 1 例
  （const_fill constructor 文本名
  __attribute__ 伪影，段79登记延续）、
  drop_mismatch 0、ambig 403 chunk/10694
  字节不变。十一形逐形 aligned/uncovered
  与基线同（std uncovered 1、th1 8、
  ta1 17、detach 1 为其它 core 名）。

## 测试与门禁口径

- suite：**分段定版** 2623/0/0，非 full
  一次定版，如实披露。口径同段123
  （A=main 首段 33 调用计数门控四段、
  B=31、尾=3，67 调用恰覆盖一次，
  stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  eb783c03）：A 450+450+450+834=2184/0
  （段123 A2177 + pin 净增 7；A4 含
  blocklist124 7 名全 ok，日志 631/631/
  631/1015 行 md5 9d453a81/1ffaca1d/
  234c347d/8432ce50，A2/A3 与段123
  逐字节同）；B 426/0/0（428 行 md5
  c6cf2b7d 与段123同）；尾 13/0/0
  （15 行 md5 e8e34230 与段123同）。
  A2 首轮 449/1，唯一失败 emit_c
  core_http_client_sse（loopback 例）
  抖动，单独复跑 450/0 定版，首轮日志
  保留 suite-a2of4-first.log；生成 C 与
  基线逐字节同，非本段回归。A 段首轮
  外层 timeout 590 在 A3 中途截断，
  test_sci.ml 暂留门控版，已 git checkout
  还原并核 md5 eb783c03，A3 单独重跑
  450/0，A4 单独重跑 834/0（前任 A4
  834/0 日志保留 suite-a4of4-prior.log）。
  TMPDIR 全程落 .tmp/blocklist124/tmpdir。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3
  并发，TMPDIR=.tmp/blocklist124/tmpdir）：
  match345/mismatch0/emit_reject115/
  match_stub5/stub_surface3/timeout10，
  silent 0，与段123定版逐例分类差 0、
  timeout 10 例逐例同。生成 C 与基线
  逐字节同，非本段回归。
- 登记表：entries/candidates/tombstones
  23/0/18 不变（无守卫面变更，不退役），
  change_log 162->163（末条 blocklist124-
  tu-stream-thr-spawn-stubs，102728，
  type 改，entry_id -），layers A24/B12/C5
  不变，registry_sha256
  96bc818f6be4195f05699ade68ebcefc0efc
  655da6e04b1dd23c8ec819f716ba。
  validate（--probes known-fork-registry-
  negative-probes.json）violations []、
  generate 视图后 check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行
  73/96/138，锚同步 change_log163/末条
  102728，segment 1/2/3 证据文件已还原
  未入仓）。
- 证据：known-fork-registry-blocklist124-
  evidence-20261228.jsonl 12 行（十一形
  双跑含 fam/ref/span/cp 字段+语料汇总含
  probe124 缩放/pin124 读数与 sweep
  定版）md5 1f3d50703cd7eadeee8aa2eef5c
  5f1d2。原始基线/shadow/final/逃生、
  语料双跑、suite 日志、合成探针在
  .tmp/blocklist124/（scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量不变：
  fam_uncovered 245 条的名/判定/引用、
  未覆盖 span 245 条细条目（extern
  core-link root 245 唯一残差，weak/
  header/other 清零，fine_derived 清零）。
  47 类型差待 BEAR。下一批建议待 muse 裁
  （不自派）：分TU shadow 预分析/流式
  等价先行（待裁4）或 core 分批续（同
  形状单 helper 臂组逐批扩 core_batch_
  refs 表，每批 shadow 零差再切）或刀五
  障碍清单逐项核销。
- 族登记维护纪律：三臂 value/helper/
  arity 守卫与 thr_spawn chunk 改体须
  同步 core_batch_refs/thr_spawn_decl；
  漂移时 group/closure/span 计数先报
  （REPORT 字段+pin），条目自动回退
  分类器不静默错剪。ws_prefix 实测依赖
  前置空白 run 与 pp 扣除规则。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C
  字节与二进制体积口径分开；分TU probe
  读数是合成缩放，不作 ococ 精确预测。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留
  一版，刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
