# DESIGN ruili-c 段124 分TU/流式立项 probe+设计 + 三 weak stub 真实现探查（2026-12-28）

依据 muse relay 102728「裁定：段123完后分TU/流式
立项优先于下一extern批；试拼冻结面不让路，等BEAR
结论。L_SET等komodo修、三weak stub你补。——muse」
基线 a33063d79f742d74b52afb204b9df63d91d85a39
（段123头，开工现读复核 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design。背景读数引
~/workspace/komodo-c-chain-20261228/
RESULT-komodo-c-chain-20261228.md（主会话 as-is）：
hello rc1 卡 weak stub sa_sigprocmask，另
sa_thr_create/sa_thr_join 无真实现；ococ194 SA
161854771B/5447755行/extern130，emit_c 触发
64MiB cap，抬cap探针 854s 未完峰值 4141MB 无 C
产物。komodo 仓库/对接本段不碰。held/SAB/47类型
差不碰；BEAR 试拼冻结 emit_c 接口与 build-c 接线
（bin/ 与 lib/compile.ml 零 diff）；不合并 ruili-c；
不推送/不发 relay/不改水位/memory（watch 核推）。

本段是立项段，不是切默认段：分TU/流式只 probe+
设计+待裁，不改默认输出形状；三 stub 能内部真补
且不改冻结接口则真补带 pin，语义不明处登记待裁、
不猜。

## 一、三 weak stub 现状（现读）

- 三名在本树 lib/ 全无：emit_c/interp/emit_asm/
  referee 均无 sa_sigprocmask/sa_thr_create/
  sa_thr_join（grep 0 命中），是 komodo 前端新
  extern，无 pin 语义可镜像。未知 extern 走 weak
  stub 发射点（emit_c.ml:13923 fprintf+exit(1)），
  hello.c 三 stub 逐字核（SA_WEAK，签名由声明
  生成）。
- 声明（hello.sa:22-24，ococ-asm.sa:90/94/95 同）：
  sa_sigprocmask(how: i32, set: u64, &old: ptr)
  -> i32；sa_thr_create(*entry: ptr, arg: u64,
  stack_bytes: u64, &out: ptr) -> i32；
  sa_thr_join(handle: u64, &out: ptr) -> i32。
- 调用点语义证据（hello.sa ocaml_main_bootstrap/
  ocaml_main_entry/ocaml_main_create_os，ococ 同
  形 9 处）：bootstrap 先 sa_sigprocmask(0, -1,
  &blk) 屏蔽全部并把旧 mask 存 blk+0，spawn
  512MiB 级栈线程跑 ocaml_main_entry(&blk)，join
  后以 entry 返回码 sys_exit；entry 内
  sa_sigprocmask(2, saved, &out) 恢复；create
  失败 c!=0 时打印 "errno " + (-c) 并在继承栈
  继续跑。即 how 0/2 与 POSIX SIG_BLOCK/
  SIG_SETMASK 值合，create 失败返回 -errno，
  join 的 &out 收 entry 返回码，entry 形为
  u64(*)(u64)（hello.c sa_ocaml_main_entry
  static uint64_t (uint64_t)，VT 表存其地址）。
- 近邻先例：thr 家族（tls/mutex/cond/fd_write/
  last_errno/signal_pending，komodo 67800 签名
  67894 nails）已是 core extern + thr chunk
  helper（emit_c.ml:239 core_externs、14154
  thr_present、53843 emit_core 臂、13586
  core_batch_refs 段120 批）；pthread 家族
  （sa_pthread_join 等）自声明 pthread_create/
  join over unsigned long pthread_t 形
  （38779），build-c 不带 -lpthread（bin/
  compile.ml 现读无），glibc>=2.34 pthread 在
  libc 内、旧 glibc/musl 需 -lpthread 是既有
  暴露面，本段不扩大口径、登记在案。

### 真补方案（内部，不改冻结接口）

- core_externs 增三名；emit_core 增三臂（arity
  守卫 n>=3/4/2，守卫下仍 weak stub）；
  core_batch_refs 增三臂 + 独立 cut 标记
  extern_core_thr_spawn_cut，shadow 双跑零差
  后切（语料无一例声明三名，预期语料/十一形
  逐字节不变、fam 读数不变）。
- helper 独立条件 chunk（仅声明三名之一时发，
  不进 thr chunk 本体，免存量 thr 程序字节变）：
  sa_cx_sigprocmask / sa_cx_thr_create /
  sa_cx_thr_join + trampoline，family 登记
  thr_spawn_decl（droppable 名/refs 逐名著录）。
- 语义取舍（登记待 muse/komodo 裁，hello 只
  依赖全1 mask + old 回环 + -errno，三者任一
  口径下 hello 都通）：
  1. mask 位序：取内核 rt_sigprocmask sigset
     原形 bit=(signo-1)，how 0/1/2 直通
     SIG_BLOCK/UNBLOCK/SETMASK，old 非空才写，
     成功 0、失败 -errno。备选 bit=signo（与
     sa_signal_pending 的 bit=signo 约定对齐）
     ——若前端别处构造单信号 mask（如 1<<2
     屏 SIGINT），两口径差一位，须裁。
  2. thr_create：entry 空 -> -22(EINVAL)；
     stack_bytes>=16384 才 pthread_attr_
     setstacksize（0/小值走默认栈）；handle=
     pthread_t 原值写 *out（out 空则不写但
     仍创建？取 out 空 -> -22 不创建，待裁）；
     失败 -errno(pthread rc)。
  3. thr_join：pthread_join 后 *out=entry
     返回码（out 空不写）；无效/重复 join
     返回 -errno(ESRCH/EINVAL 由 pthread 给)。
  4. 非 linux：sigprocmask 走 pthread_sigmask
     + sigset_t 逐位构造（自声明）；windows
     三者返回 -38(ENOSYS) 登记降级（thr chunk
     windows TLS 亦 plain static 先例）。
- interp 无三名：478 语料无此三名不受影响；
  pin 用 build-c+cc 真跑（create/join 往返、
  sigprocmask block/restore 往返、失败码），
  不冒充 interp 差分。interp 补三名属 BEAR/
  pin 面，登记待裁不自扩。

## 二、分TU/流式 probe（合成缩放，可复现）

探针：.tmp/blocklist124/gen.py 合成 N 个函数
（每函数 34 指令、1/7 跨函数 call）+ main，
基线二进制 build-c 默认（shrink+constpool 开），
python timed.py 墙钟/峰值 RSS（RUSAGE_CHILDREN
ru_maxrss）。单次上限内，未跑 ococ 全量。

| N函数 | SA字节 | 墙钟 | 峰值RSS | C字节(默认) |
|---|---|---|---|---|
| 2000 | 1371140 | 1.27s | 153.2MB | 17813 |
| 4000 | 2744570 | 2.87s | 284.0MB | 17813 |
| 8000 | 5491425 | 6.98s | 541.7MB | 17813 |
| 16000 | 10997997 | 20.12s | 1059.6MB | 17813 |
| 32000 | 22019713 | 62.34s | 2094.0MB | 17813 |

（C 恒 17813：shrink 只留 main 可达链；未 shrink
C 在 N=16000 为 52653658B = SA 的 4.8 倍。
N=64000/44MB 一档人工停，未取数不冒充。）
读数：墙钟每翻倍 ×2.26/2.43/2.88/3.10，指数
1.17→1.63 且上升（趋向二次）；RSS 线性但常数
巨大，约 95MB RSS / 1MB SA。外推 ococ 162MB：
墙钟量级 10^3s、RSS 量级 10^4MB，与 as-is 抬cap
854s 未完/4141MB 同量级（合成函数密度高于
ococ，不作精确预测）。

分相（N=16000，11MB SA/544003 指令）：
check（parse+verify）4.76s/231.0MB；build-c
默认 20.12s/1059.6MB；SA_EMIT_C_SHRINK=0
19.31s/1058.8MB；SA_EMIT_C_CONSTPOOL=0
20.17s/1059.6MB；SA_EMIT_C_BLOCKLIST=0
13.20s/612.1MB。即 blocklist 分析+shrink+
constpool 记账约 6.9s/448MB，emit 本体约
8.4s（check 之上），parse+verify 本身亦超线性
嫌疑（4.76s 对 11MB）。热点面：emit_c_full_
blocks_pieces 全文 string + blocks/families/
piece_groups 全量驻留（emit_c_opt:64955 返回
整串，bin write_file 一次写）；blocklist_
analyze_families（63089）/shrink_c_blocklist_
map_fine_families（64430）/constpool（64831）
在全文上做分类/引用闭包；64MiB cap 在
lib/util.ml:137 max_source_bytes（SA_MAX_
SOURCE_BYTES 可抬），flattener 读入即拒
（flattener.ml:67 hint split/raise）。

## 三、分TU/流式设计（待裁，不切默认）

切分单位候选（按改动面从小到大）：
A. 函数级分 TU：emit 按函数分片输出多 .c，
   共享头（extern 声明/const/helper chunk 声明
   去重进 common 头，helper 定义只进一个
   runtime TU 或 SA_CORE_LINK weak 每 TU 一份
   靠链接去重——现 SA_CORE_LINK 已是 weak，
   static helper 须改 weak 或集中定义，这是
   主要语义面）；跨 TU 函数现为 static，须改
   外部符号（sa_ 前缀已全局唯一形）或生成
   声明头。cc 并行/增量天然。
B. 流式单 TU：emit 边生成边写 channel，不驻留
   全文；但 shrink/constpool/blocklist 记账是
   全文分析，流式须先做可达性预分析（函数级
   引用图，声明面）再流式发保留块——等于把
   shrink 从文本后处理前移为发射前决策，刀五
   方向。内存降、墙钟超线性未必解（parse+
   verify+分析仍全量）。
C. 前端分片（komodo separate 304 units 已有
   .units 产物）：每 unit 一 .sa 分别 build-c
   再链接——emit_c 几乎不动，但跨 unit 符号/
   extern 去重/const 池跨 TU、build-c 接线
   （冻结面）与前端接口差（--runtime 开关）
   须 BEAR/komodo 裁。

与冻结面关系：A/B 都改 emit_c 输出形状（多文件
或字节序），build-c 接线（bin/main.ml:249
do_build_c 单文件 -o）属冻结面，BEAR 试拼结论
前不切默认；C 改接线更甚。BEAR 结论前可先行：
probe/设计/合成基准、函数级引用图预分析的
shadow（与现 shrink 判定对账、零输出变化）、
流式写出的字节等价 shadow（同一串分段写、
md5 等价）——但整串仍驻留时流式写出不省内存，
只证等价不宣称收益。必须等裁：切分单位选
A/B/C、cap 政策（分TU后 cap 按片还是总量）、
static->外部符号的符号面、helper 定义归属、
cc 并行调度归 build-c 还是外部驱动。

待裁清单（muse/BEAR/komodo）：
1. 三 stub 语义四问（mask 位序、out 空、
   stack 0、interp 补名归属）。
2. 分TU 选 A/B/C 与切分粒度（函数数/字节
   上限一 TU）。
3. cap 政策与符号面（static 改外部是否
   接受、helper weak 每 TU vs runtime TU）。
4. 试拼结论前 shadow 预分析/流式等价是否
   先行，还是等结论一并做。

预期：本段三 stub 真补后语料 fam_aligned/
uncovered 不变（94361/245，语料无三名）、
478 mismatch 0 不变、十一形/语料生成 C 逐
字节不变；pin 新增三名真跑证据。分TU 本段
零默认输出变化。
