# DESIGN ruili-c 段171 sa_term_* 7 名登记臂（2026-12-31）

依据：muse relay 108753「下一段自取未覆盖面真实现带测试，
推报号」standing 派单；watch 本轮（01:21 CST）认领段171
（夜间静默期未发 relay 认领），本轮只做这一段，不开下一段。
基线头 `2af834e`（段170 RESULT，已推远端
ruili-c-panic-residual-design 回读一致；suite2896/0/0 分段、
478 mismatch0 有效 match348/timeout7、change_log209、
hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B），
分支亲核一致，tracked 干净（既有 untracked .tmp* 等
scratch 不动、不纳入提交）。不碰 held（inventory166
opendir/169 recvfrom——inventory 编号与 segment 编号
无关、residual11/21/24/25、resweep99、SAB）；47 类型差
不碰待 BEAR（本段只加登记记账臂，不动任何类型面）；
默认流式不切（仍 shadow）；不合并 ruili-c；不推送、
不发 relay、不改 processed.json/memory，完工待 watch
核推回读汇报 muse。staging 只落树内 `.tmp/stream171/`，
禁 /tmp staging、禁整 env/ps 探查，凭证不入文件/日志/
提交/进程参数。

## 盘点（基线亲核）

方法同段165-170：脚本解析 lib/emit_c.ml 三面——
core_externs 名单、core_batch_refs 登记臂（至
`| _ -> None`）、emit_core 臂。读数：core_externs 1217 名
（唯一 1217，326-1604 行）；core_batch_refs 登记臂
473 名（正则单 helper 形 463 名 + 10 名
sa_global_*/sa_fmt_f64* 特殊臂形，无重名，臂区
14625-15785 行）；**core 名无登记臂 744 名**，与段170
RESULT 残余读数一致。其中 15 名
`sa_std_process_*_command_ext*` 通用臂本段不碰。
478 语料 uncovered0 只是语料触发面，语料外无臂名
minim 仍 uncovered=1。后续段可继续按族自取，本段
只收一族。

选族：`sa_term_*` 全 7 名——`sa_term_raw_enter`、
`sa_term_raw_leave`、`sa_term_winsize`、
`sa_term_epoll_create`、`sa_term_epoll_ctl`、
`sa_term_epoll_wait`、`sa_term_epoll_close`。理由：
完整小族（core_externs 1575-1581 行恰 7 名、
term_externs 2856-2862 行同列 7 名、无一已登记、
不留半族）、形状最简（单 helper value、无 prelude、
无 status 臂，与段166-170 同形，7 名各一 helper）、
helper 闭包已由既有族承载。

## 消费者盘点（7 名）

- 名单面：7 名都在 core_externs 与 term_externs
  （tui/term/pty 组，其 core 定义需
  sa_cx_tm_*/sa_cx_pty_*/sa_cx_tui_* helper 块）内。
- emit_core 臂（60880-60898）：7 名七臂，单 helper
  调用、无 prelude、无 status：
  - raw_enter `n >= 2` -> `sa_cx_tm_raw_enter(int_p 0, ptr_p 1)`；
  - raw_leave `n >= 1` -> `sa_cx_tm_raw_leave(int_p 0)`；
  - winsize `n >= 2` -> `sa_cx_tm_winsize(int_p 0, ptr_p 1)`；
  - epoll_create `n >= 2` ->
    `sa_cx_tm_epoll_create(int_p 0, ptr_p 1)`；
  - epoll_ctl `n >= 5` -> `sa_cx_tm_epoll_ctl(int_p 0..4)`；
  - epoll_wait `n >= 5` ->
    `sa_cx_tm_epoll_wait(int_p 0, ptr_p 1, int_p 2, int_p 3, ptr_p 4)`；
  - epoll_close `n >= 1` -> `sa_cx_tm_epoll_close(int_p 0)`。
- helper 面：7 个 helper `sa_cx_tm_raw_enter/raw_leave/
  winsize/epoll_create/epoll_ctl/epoll_wait/epoll_close`
  全在 term_decl（7505 行起，fam_name=term_present，
  fam_droppable_names 逐名登记 7514-7518 行、fam_refs
  逐名闭包 7552-7562 行）内，helper closure 由既有族
  承载，无需新 helper、无新表面。
- provider 面：7 名同在 stream145_override_externs
  （16118-16121 行），provider 模式下 override 分支
  先于 core_batch_refs 分支（63072 行），登记臂只
  作用于默认模式记账，provider 字节与形状不变。
- 登记面缺口：core_batch_refs 7 名无臂。无臂时 externs
  发射循环走 `None -> emit_core s` 不登记 family，body
  作 untagged 保守 root（段164-170 同形）。此前无臂
  原因如实登记：历段按语料触发面/残留条目逐族补臂，
  本族未被语料触发、未登记挂账，非形状不可登记。
- test 面：test/test_sci.ml 9578 起 term 行为 pin
  已覆盖运行时语义，本段不改行为，只补登记记账；
  7 名无登记 pin。
- 语料面：478 语料 corpus.json（475 例）内 sa_term_*
  出现 0 次，本族不在 478 触发面，预期 dual 差 0
  （实测为准）。

结论：7 名全部可登记，无一需排除，不发明新表面。

## 红探针（基线实测，改前）

逐名单源 minim（@extern 正确元数 + @main 调用，build-c
默认模式 + SA_EMIT_C_BLOCKLIST_REPORT），基线读数：7 名
全 aligned912/uncovered1/families15/declared498/named517/
unnamed395/ref_edges_source8050。untagged 列表逐名
`untagged|sa_term_<名>||false|true`：

| 名 | C 字节 | C md5 |
|---|---|---|
| sa_term_raw_enter | 60473 | 771ae15e60d89dc4fdbc72178269696b |
| sa_term_raw_leave | 31184 | 6ea833376405641191c992a7a9c6aa92 |
| sa_term_winsize | 59371 | 102ca1533af35ac80595341db1058c3b |
| sa_term_epoll_create | 58429 | 89b8e980d86fb4380be30feb8112c5f0 |
| sa_term_epoll_ctl | 33657 | 90bc10e0ffca570c26fd3b22dc4e955d |
| sa_term_epoll_wait | 60513 | 55135959f2148d523ceee7c1e97f914b |
| sa_term_epoll_close | 30888 | d186ef361e1589a726fbe2cb74242040 |

7 名合源 minim（7 个 @extern + @main 逐个调用）：C
70135B md5 `c20238bd0cc8b5d90e0de8d2aba04ba3`，
aligned912/uncovered1（untagged 列表只
sa_term_raw_enter 一条：7 个 body 连续发射、细块记账
只首个 body 落 untagged 条，余下 body 在同一连续块内
不单独计 uncovered——合源 uncovered 不是 7，如实
登记，不按 7 冒称）、families15/declared498/named517/
unnamed395/ref_edges_source8050。hello 对照 md5
`c522e7de0392ba0f47aab8e55550d8fc` 35049B。

## 登记臂设计

core_batch_refs 末臂（段170 npm 臂）后加 7 臂，仿段170
单 helper 形，arity guard 逐名镜像 emit_core：

```
| "sa_term_raw_enter" when n >= 2 ->
    Some ([ "sa_cx_tm_raw_enter" ], false)
| "sa_term_raw_leave" when n >= 1 ->
    Some ([ "sa_cx_tm_raw_leave" ], false)
| "sa_term_winsize" when n >= 2 ->
    Some ([ "sa_cx_tm_winsize" ], false)
| "sa_term_epoll_create" when n >= 2 ->
    Some ([ "sa_cx_tm_epoll_create" ], false)
| "sa_term_epoll_ctl" when n >= 5 ->
    Some ([ "sa_cx_tm_epoll_ctl" ], false)
| "sa_term_epoll_wait" when n >= 5 ->
    Some ([ "sa_cx_tm_epoll_wait" ], false)
| "sa_term_epoll_close" when n >= 1 ->
    Some ([ "sa_cx_tm_epoll_close" ], false)
```

refs 公式不变：SA_CORE_LINK + 自名 + helper + 每参
sa_p<i> + (sa_fallible iff fallible-or-status) +
(sa_fr iff status)；status=false，fallible 声明时公式
自带 sa_fallible（与 npm 臂同）。登记后每名 body 成
extern_core 动态族 root unit（root_names=[该名]）。预期
口径变化（实测为准，写入 pin/RESULT）：逐名单源
uncovered 1->0、aligned +1、families +1、declared +1、
named +1；合源 uncovered 1->0，families/declared/named/
aligned 增量以实测为准（7 臂各成一 span，预期 aligned
912->919、families 15->22、declared 498->505、named
517->524，实测登记不预断）。生成 C 字节须不变（登记
只改记账/verdict 来源，body 文本与闭包保留集不变，逐名
+ 合源 md5 对基线证明）。

pin 同步面：新 pin blocklist171（沿 blocklist170 形状，
检数以实作为准）；旧 pin 若因计数变化红，逐处核因
同步，不机械改数掩盖回归。blocklist170/169 pin 源只含
npm/mem，预期不受影响，suite 实测验证。

## 字节不变与验证口径

- hello md5 须仍 `c522e7de0392ba0f47aab8e55550d8fc`
  35049B；逐名 minim + 合源 minim C md5 对上表基线
  不变，uncovered 归 0。
- 478 四模式语料 1452 份 md5 对段170 corpus-after
  diffs 0、四模式总量全同、dual 计数全同（sa_term 名
  不在 478 语料，预期 dual 差 0；若有差逐例核因）；
  fam_aligned/uncovered 对段170（94606/0）。
- suite 分段（SEG_ONLY 既有机制，仿段170 seg170.py 改
  stream171 路径）：A 四段 + B + tail，单次上限
  10 分钟，judge by failing names，如实报分段读数不
  冒充整跑；新 pin blocklist171 检查数以实作为准，基线
  2896 + 新增预期。红验先行：新 pin 对基线 emit_c 应红、
  实现后绿，读数如实（pin 插入后对基线 emit_c 的 A4
  段跑，口径在 RESULT 明示）。
- 478 全扫 interp vs C mismatch 须 0，分类口径同段170
  （match/timeout 等如实，30s 单跑复核 timeout 例）。
- registry change_log 209->210 + evidence jsonl 新文件，
  validate/generate/check-view/gate 全过，记
  registry_sha256；harness 计数 pin 同步（仿段170）。

## 提交序列

DESIGN（本文件）/ 实现（7 登记臂）/ pin（blocklist171
+ 受影响旧 pin 同步）/ registry / RESULT，提交信息带
relay 108753。`bin/main.ml`、`lib/compile.ml`
预期 diff0。
