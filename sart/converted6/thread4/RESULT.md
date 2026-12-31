# sart 第六轮 线程4/8 数据流余 1037 行全转（2026-12-31）

帮助对象：我自己后端。结论：**数据流余量清零**——
compute_out_cov 2068-2112（45）+ move_elide 2155-2474（320，
含 on/dbg/me_stats/me_why）+ tmp_color 2893-3039（147）+
cse_copy 3040-3198（159）+ mirror_copy 3199-3450（252）+
index_disp 3451-3564（114）= **1037 行全转**
src/dataflow2.rt（2326 行，含复用依赖约 364 行），探针
**64/64 exit 42**，首编 0 错误。产出只在本目录，未 push，
未改 sart-wt（git status 空，头 7d89e3b），bob/sci 未碰。
默认不可变 + let mut（仅 ref/Hashtbl/计数器对应处）。
至此 emit_asm 1837-3564 数据流段全转完（round4
collect/reads_writes/cov/scan_reload + round5 mem2reg/coalesce
+ 本轮 1037），头部 pass 管线六个变换 + move_elide 俱全，
emit_function 头部恒等 STUB 可换真调用。

## 各块要点（源 lib/emit_asm.ml，行号同 baf3c71）

- **compute_out_cov**：zero_elide_on/out_cov 全局随迁
  （LazyLock env 门 SA_ZERO_ELIDE≠0 且 SA_REGALLOC=1 或
  SA_ZERO_ELIDE=1；Mutex 表 + snapshot 访问器）。候选 =
  has_body、重名排除、非 variadic、首参 Ptr；≤6 轮单调
  fixpoint，cap 512，budget 20000，callee_mode。
- **move_elide**：全规则照源——直段 barrier、t/tset 单 def
  与外提及、d 三形（Ptr 参数 / 本地 alloc 根 / 区间内
  ptr_add 且基在 alloc 前）、classify Local/Int/Other、
  fw 首写界、drange disjoint、dlocal、cov 证明 +
  ZFILL 显式零词、d ptr_add 仅 move 读时一并删、重启扫描
  多 move。门控在调用点（move_elide_on && SA_REGALLOC=1），
  pass 本体无门，同源；FW/DLOCAL/ZFILL 每候选读 env，同源；
  me_stats 统计与 good_head 区间的 stats 保存/恢复照源。
- **tmp_color**：单 def 整数 Op 临时（≤3 Op 操作数 use、
  直段 ≤64、compare/float 排除、非 Op 读失格、Release/Move
  不失格）重染 sa_tmpN 色池，最旧色优先、use 在 def 指令
  处可复用（读先于写）、名字碰撞加 `#`。门 mem2reg_on /
  SA_TMP_COLOR=0 / 32..4096（>4096 须有分支）。
- **cse_copy**：纯整数 Op 可用表达式（meet 交集、操作数/
  首 dst 写杀、Try/Panic/Return 出口），float/div/rem/
  const_ref 排除，Native/Va_op bail，≤62 表达式。
  门 mem2reg_on / SA_CSE=0 / ≥8。
- **mirror_copy**：可用拷贝数据流，#m2r/参数源拷贝 +
  #m2r store 拷贝两形，status 后缀排除；Op/Assign/Br/
  Br_null/Call/Call_indirect/Store/Atomic/Cmpxchg/Rmw/
  Ptr_add/Load/Alloc/Return/Panic/Panic_msg/Memcpy/
  Memmove/Memset/Assert_pred 全形代入（move-store 只代
  base）；拷贝删除须无未代入值读可达（borrow 等未代入形
  保 assign），store 拷贝永不删。门 mem2reg_on / ≥8 / ≤62。
- **index_disp**：add/sub imm + mul/shl scale + ptr_add +
  load/store 四指令折 disp±imm*scale，idx 有界 CFG 死性
  （≤2048、Native 阻断、Release/Move 不算读、重定义截断），
  imm/disp 界照源。门 mem2reg_on / ≥8。

## 拼接与偏差（明示）

- 依赖原样复用不重复计数（tools/splice_deps.py 机械抽取）：
  inst_reads_writes（cons 逆序版）+ mem2reg_on 自 round5
  thread5，cov_* 自 round5 thread4；sa_types/syntax 原样
  拷贝（md5 与 round5 一致）。
- cov_analysis 取 out_cov 表参（round5 thread4 形）：
  compute_out_cov/move_elide 传 snapshot，单次分析内源
  全局无写，等价。
- OCaml at_exit 打印 me_stats：rattle 无 at_exit，改
  me_stats_dump() 公开函数供组装 main 退出前调，输出行同
  （Hashtbl 序本无定义）；me_stats_snapshot 供探针/组装。
- int_of_string_opt 按 OCaml 拼写自写（符号/0x/0o/0b/
  下划线/溢出 None），move_n 与 ZFILL 共用。
- cse 表达式表 Vec 线性查代 Hashtbl（键含 Value 无 Hash；
  bit 位序与源 fold 序无关，结果不变）；tmp_color cands
  插入排序代 List.sort（def idx 互异）；mirror/cse/index
  共用 cfg_label_idx/cfg_succs（源三处同形）。
- --unproved 无证明；探针期望按源逐行手推，未与 OCaml
  版差分 oracle，未冒认字节等价。

## 亲测（compile.log，构建约 0.46s，bin/probe 601,024B）

64 项 bad=0 exit 42：out_cov 写者/链式 fixpoint/Load 观察/
重名-variadic-非 Ptr 排除（按 zero_elide_on 分支断言，
SA_ZERO_ELIDE=1 与 SA_REGALLOC=1 两跑均 64/64）；
move_elide 参数 d/zfill/zfill 超额/barrier/t 外读/参数别名/
整数参数/本地 d/ptr_add d 死与活/disjoint 允与叠拒/heap t/
尺寸不符/双 move/派生指针双 zfill/hex 与 junk 后缀/lo 偏移；
tmp_color 色复用/重叠异色/use-at-def 复用/名字碰撞/
compare/float/>3 use/非 Op 读/call barrier/过小；
cse 基本/杀/分支杀/分支可用/同 dst/div/native/const_ref/环；
mirror 基本/参数/store 拷贝/杀/borrow 保 assign/单分支/
status/平源/native/call+store 代入/move-store/br cond；
index load/store-sub-shl/活 idx/坏 scale/imm 大/disp 大/
release 允/native 阻/重定义死/off 不符。
env 复跑全合源门控：ZFILL=0 bad=2（两 zfill 例转 None）、
DLOCAL=0 bad=1（disjoint 例转 None）、FW=0 仍 64/64、
SA_TMP_COLOR=0 bad=4、SA_CSE=0 bad=3、SA_MEM2REG=0
bad=18（tmp4+cse3+mirror7+index4 正例全关，move/out_cov
不受影响）、SA_MOVE_ELIDE_DEBUG=1 仍 64/64。
负控：tmp_color 复用界 end_<=di 改 <di，探针检出
tc_use_at_def bad=1 rc1，恢复后回 42。
探针自修两处：派生指针例 cov 在 ptr_add 处观察全零故
双词 zfill（非一词），mir_br_cond hi 计数差一。

## 剩余 / 下一步

数据流段无剩余。组装时：emit_function 头部 STUB 换
cse/mirror/index/tmp_color/move_elide 真调用（管线序
mem2reg→cse→mirror→index→coalesce→tmp_color→move_elide，
move_elide 门 move_elide_on && SA_REGALLOC=1），
compute_out_cov 接 emit_asm_to（mode≠Runtime），
inst_reads_writes/cov 与 emit_function 版去重（注意逆序版
为准），me_stats_dump 接 main 退出。
