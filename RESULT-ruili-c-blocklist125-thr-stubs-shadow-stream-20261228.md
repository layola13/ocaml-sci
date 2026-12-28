# RESULT ruili-c 段125 三 stub 语义按裁定核 + shadow 预分析/流式等价先行（2026-12-28）

依据 muse relay 102960「段124入账69ec61c2
suite2623/0/0。裁定:1)mask位序bit=signo-1
(POSIX),out空EINVAL-22,stack0默认8MiB,interp
补名归你。3)cap按真实规模放行不设硬顶,符号面
static改外部,helper归emit_c。4)shadow预分析+
流式等价先行,不等试拼结论。2)分TU A/B/C各一
句话发我,送Jev裁。——muse」
A/B/C 一句话 watch 已 relay muse id102966，
本段未重发。基线
69ec61c2b69c4d50d242541a164c93210d9d9752
（段124头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
held 项（resweep99 收尾、residual11/21/24/25、
inventory166/169）、SAB、47 类型差（待 BEAR）
一律未碰；BEAR 试拼期冻结 emit_c 接口与
build-c 接线，bin/ 与 lib/compile.ml 对基线
diff 0 行现读核；不合并 ruili-c；不推送、
不发 relay、不改水位/memory（完工后 watch
核推回读汇报 muse）。

**结论：三 stub 语义按裁定逐条真跑闭合
（修 stack0 显式 8MiB 与两个真缺陷，interp
补三名双跑对账），shadow 预分析函数面保留集
与现 shrink 全合（450/450，pre_only/
shrink_only 0），流式分段写 md5 逐字节等价，
默认输出与段124逐字节等价，闸过。**
cap 按真实规模放行不设硬顶、符号面 static
改外部、helper 归 emit_c 为已裁设计参数，
A/B/C 未定前未切默认输出形状，只登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 69ec61c | 段124头 |
| checkpoint | daf0f4b | DESIGN 141行：裁定登记、三 stub 核法、shadow/流式设计 |
| emit_c 修 | 46062d9 | stack0 显式 8MiB、三 helper int64_t 符号扩展、linux -errno 真修 |
| interp | bbcec0a | interp 补三名（thr_sigmask 状态、同步 create、join -3） |
| shadow | 45f7d24 | shadow125 预分析 + 流式等价，env 门控零输出变化 |
| pin | 5216552 | blocklist125 pin 6 名 |
| pin 修 | 385ab35 | stream_equiv 文本跨 64KiB 段（pin 自身缺陷） |
| 登记+证据 | dce5ebe | change_log164、harness 锚同步、证据 12 行 |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

每提交带 relay 102960。

## 三 stub 语义按裁定逐条核

声明 sa_sigprocmask(how:i32,set:u64,&old:ptr)
->i32；sa_thr_create(*entry:ptr,arg:u64,
stack_bytes:u64,&out:ptr)->i32；
sa_thr_join(handle:u64,&out:ptr)->i32。
探针 .tmp/blocklist125/probes/{mask,thr,repeat,
join0,joingarbage}.sa，C（build-c+cc）与
interp 双跑同一组程序对账。

1. mask 位序 bit=signo-1：段124 已合
   （linux rt_sigprocmask syscall sigset 原形、
   非 linux pthread_sigmask 逐位 1<<(i-1)
   构造/回读）。探针 mask C/interp rc0/0：
   SETMASK 0 后 BLOCK bit1（SIGINT=2）old=0、
   query（BLOCK 0）old=2、UNBLOCK old=2、
   query old=0；全1 屏蔽后 query 清
   SIGKILL bit8/SIGSTOP bit18（内核不可
   屏蔽，interp 同步建模清除）；非法 how=99
   返 -22 且 old 12345 不写；old 空成功不写。
2. out 空 EINVAL-22：裁定指 thr_create 的
   &out（段124 待裁问句「out 空则不写但仍
   创建？取 -22 不创建」），现实现已 -22
   不创建，确认之。探针 thr C/interp rc0/0
   含 create out 空 -22 且 entry 未跑（blk
   标记 0）、entry 空 -22。sigprocmask 的
   old 空、thr_join 的 out 空为 POSIX 合法
   形（成功不写），不在该问句内，保持并
   真跑登记；若 muse 口径为三 out 全 -22，
   此解释待纠。
3. stack 0 默认 8MiB：原实现 stack<16384
   走 pthread 默认栈（通常 8MiB 但不保证），
   修为 stack_bytes=0 时显式
   pthread_attr_setstacksize(8388608)；
   非零 >=16384 按值；非零小值保持默认栈
   登记（裁定只言 stack 0）。真跑 stack=0
   create/join 收 42 + 生成 C 文本含显式
   8388608；默认栈亦常 8MiB，运行时不可
   分辨，证据口径如实写。
4. interp 补三名归 ruili（lib/interp.ml）：
   - sa_sigprocmask：状态 thr_sigmask 初 0；
     how 0/1/2 block/unblock/setmask，old
     非空写旧值，非法 how -22 不写 old 不改
     mask，不可屏蔽位清除。
   - sa_thr_create：同步模型（pthread_spawn
     先例，entry 在 create 内跑）；entry 非
     VFn 或 out 空 -22 不跑；新线程 TLS=0、
     mask 继承创建者，跑完恢复创建者
     TLS/mask（探针主线程 TLS=3 不被 worker
     的 7 污染）；结果存 thread_results，
     handle 写 *out 返 0。stack 不建模（无
     真栈）：超大 stack 在 C 可失败、interp
     不失败，登记不冒充。
   - sa_thr_join：命中写 *out（out 空不写）
     并移除返 0；无效/重复 join 返 -3
     （ESRCH，C 真跑 repeat/join0 rc97=
     -3+100，interp 同 97）；garbage handle
     C 段错误（UB），interp -3，登记差。
   trio 原形（段124 .tmp/blocklist124/
   trio.sa）interp rc0。

真缺陷二修（修什么测什么，探针先暴露）：
- linux syscall() 失败返 -1 并置 errno，
  段124 helper 返 (int32_t)r 即 -1，非
  -errno（非法 how 探针 C 返 -1 暴露）。
  修为函数体内局部声明 __errno_location
  返 -errno，不增 family piece/refs；
  非 x86_64/aarch64/riscv linux 直返 -38。
- 三 helper 原 int32_t 返回经 wrapper
  (uint64_t) 零扩展，-22 入槽为
  0xFFFFFFEA，与 interp -22 等值比较不
  一致。改 int64_t 返回使负码符号扩展
  入槽，同 sa_cx_fd_write 先例。只改声明
  三名的程序文本，语料/十一形无三名，
  逐字节不变（下）。

## shadow 预分析（零输出变化）

lib/emit_c.ml shadow125_preanalyze：SA module
函数级引用图（非 C 文本），节点定义函数
（fn_name 形）+ const，边 Call 目标、
Const_ref、Borrow 与 Load/Store/Atomic/
Ptr_add 的 base 字符串位、vtable slots；
根 main+@export（无 main 全定义，库形），
与现 extra_roots 口径同。闭包保留集对现
shrink 判定 Bk_user_func 保留集逐名对账。
env SA_EMIT_C_SHADOW125_REPORT 门控（默认
关、只读、输出字节不依赖，pin 锚零变化）。

语料 363 例（478 中有 C 者，四模式非流
字段一致）：defined 451、roots 363、
edges 1212、extern_edges 3852；
pre_retained 450 = shrink_retained 450，
both 450，pre_only 0，shrink_only 0，
函数面保留集全合。const 面 pre 1111 /
shrink 1161 / pre_only 0 / shrink_only 50
（19 例）：shrink 文本面多留 const 登记，
不冒充全保留集；helper/core 面不在函数级
图内。pre_only 0 即预分析无漏边（间接调用
经 vtable const 边覆盖，Borrow 字符串位
首版漏边由 trio 形暴露并已补）。
十一形中 hello/fib/vtable/trio 与合成形
（main->a + vtable worker + export，dead
双双丢弃）pre/shrink 全合。

## 流式等价 shadow（零输出变化）

shadow125_stream_equiv：最终生成串定长
65536 分段与行界（>=8192 后换行切）分段
两种切法写临时文件，md5 对整串逐字节核。
语料 363 例四模式全等（逃生口径
stream_bytes 32390255、fixed 段 700、
line 段 4134，报告 stream_*_md5_eq 全
true）。整串仍驻留内存（报告
whole_resident=true 如实写）：只证分段
写出等价，不宣称内存收益；真流式须预分析
前移 + 发射边写，待 A/B/C 裁定。

已裁设计参数登记（不切默认）：cap 按真实
规模放行不设硬顶（现 64MiB cap 未动）、
符号面 static 改外部（现 static 未动）、
helper 归 emit_c（现归属不变）。A/B/C 待
Jev 裁，裁后另段实施。

## 测量读数与等价证据（零字节变化）

- 十一形四模式 44 份 md5 与段124 final
  逐份同（默认总量 427630），双跑报告
  前 11 行与段124逐字同；逃生
  SA_EMIT_C_BLOCKLIST=0 十一形四模式亦
  同基线。
- 语料 363 例四模式 1452 份 md5 与段124
  final 逐份同（逃生 32390255 /
  shrink_only 17620004 / pool_only
  32385693 / 默认 17616826），dual 字段
  聚合与段124同：fam_aligned 94361/94606
  （99.7%）、fam_uncovered 245、named
  59023、unnamed 35338、declared 54854、
  families 5677、fine_anchored 94606、
  fine_derived 0、ref_closure_extra_entry
  1031、ref_fallback 0、span_covered=
  span_exact=94361、constpool 候选
  10456/入池 53、ambig 403 chunk/10694
  字节、name_mismatch 1 例（const_fill
  __attribute__ 伪影，段79登记延续）。

## 测试与门禁口径

- pin blocklist125 6 名：trio_text_ruling
  （8388608/int64_t 三 helper/-errno/
  out 空 -22 文本锚）、interp_mask_probe、
  interp_thr_probe（探针原文入 pin）、
  shadow_synthetic、stream_equiv、
  shadow_report_zero_output。A4 首轮
  839/1，唯一失败 stream_equiv（文本
  3000 行未跨 64KiB 段，fixed 段数 1，
  pin 自身缺陷非产品回归），修 8000 行
  窄跑 16/0 后 A4 重跑 840/0 定版，首轮
  日志保留 suite-a4of4-first.log。
- suite：**分段定版** 2629/0/0，非 full
  一次定版，如实披露。口径同段124
  （A=main 首段 33 调用计数门控四段、
  B=31、尾=3，67 调用恰覆盖一次，
  stdin </dev/null，门控补丁未入仓，
  test_sci.ml 已还原 pin 版 md5
  0d91a43c）：A 450+450+450+840=2190/0
  （段124 A2184 + pin 净增 6；A4 含
  blocklist125 6 名全 ok，日志 631/631/
  631/1021 行 md5 9d453a81/1ffaca1d/
  234c347d/beac7c22，A1/A2/A3 与段124
  逐字节同）；B 426/0（428 行 md5
  c6cf2b7d 与段124同）；尾 13/0（15 行
  md5 e8e34230 与段124同）。TMPDIR 全程
  落 .tmp/blocklist125/tmpdir。A 段首轮
  运行时重启中断于 A2 中途，test_sci.ml
  暂留门控版，已 git checkout 还原并核
  md5，A2 起逐段重跑定版。
- 478 全扫（默认双开，corpus 475+examples
  3，interp 对 build-c+cc，单例 5s，3
  并发）：match345/mismatch0/
  emit_reject115/match_stub5/
  stub_surface3/timeout10，silent 0，
  与段124逐例分类差 0。
- 登记表：entries/candidates/tombstones
  23/0/18 不变，change_log 163->164
  （末条 blocklist125-thr-stubs-shadow-
  stream，102960，type 改，entry_id -），
  layers A24/B12/C5 不变，registry_sha256
  58094fe816ccb134216765ca416959e69cf003
  c1b952b894e046670f6edb4c20。validate
  violations []、generate 后 check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138，锚同步
  change_log164/末条 102960，segment2/3
  证据文件已还原未入仓）。
- 证据：known-fork-registry-blocklist125-
  evidence-20261228.jsonl 12 行（十一形
  双跑 + 语料汇总含 shadow125/trio125
  读数与 sweep 定版）md5
  2918aea49167dd2e2481f9b37c3402b6。
  原始探针/语料双跑/suite 日志在
  .tmp/blocklist125/（scratch 保留未清）。

## 残差挂账/下一批建议

- 刀五（删文本解析）仍未做。障碍量不变：
  fam_uncovered 245（extern core-link root
  唯一残差）。47 类型差待 BEAR。分 TU
  A/B/C 待 Jev 裁；cap/static/helper 已裁
  参数待 A/B/C 后另段实施，不自派。
- shadow 预分析函数面全合、const 面
  shrink_only 50 为下一步前移的登记差；
  流式只证等价，内存收益未宣称。
- interp 登记差：stack 不建模、garbage
  join handle -3（C UB）、同步 create
  （真并发时序不建模，同 pthread_spawn
  先例）。
- ambig 回收上界不作体积宣称；constpool
  净省 0.018% 量级不宣称收益；生成 C
  字节与二进制体积口径分开。
- 逃生 env SA_EMIT_C_BLOCKLIST=0 保留
  一版，刀五时随文本判定一并删。
- held 项与 SAB 维持登记，未动。suite
  full 未跑（分段定版如上披露）。
