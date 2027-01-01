# RESULT 段195 io 10 名登记臂（2027-01-01）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」；muse relay111464
同口径续做、推后报号（段194 已完工）。本轮只收段195
（自盘点定族承 sa_io_buffer_free 之后 residual
字母序前 10 名，change_log 只进一位）。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头 `3224a8e`
（段194 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `176495c` | DESIGN：盘点（无臂 519 名）、选族、红探针、字节不变证明 |
| `3070d75` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +34 行） |
| `8636d9e` | pin：blocklist195 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步需求） |
| `4571fa4` | registry change_log 233->234 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream195-evidence-20270101.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 698 名
（简单臂687 + 特殊臂10 + ee_emit 条件臂1），
**无登记臂 519 名**（含 process_ext 通用臂 16 名
本段不碰）：478 语料 uncovered0 只是语料触发面，
语料外无臂名 minim 仍 uncovered=1，残余面远未清。
选 residual 字母序前 10 名（承
sa_io_buffer_free 之后，跳过已登记特殊臂
sa_global_*/sa_fmt_f64*/ee_emit）：
sa_io_buffer_len（885 行）、sa_io_close
（887 行）、sa_io_flush（888 行）、
sa_io_read_exact（882 行）、sa_io_read_line
（883 行）、sa_io_stderr（878 行）、sa_io_stdin
（876 行）、sa_io_stdout（877 行）、sa_io_write
（879 行）、sa_io_write_all（880 行），
无一已登记、无一在 held 名单
（残余名单中无 opendir/recvfrom/readv/recvmsg
形名）。helper 闭包已由既有 io 族承载；
10 名均不在 stream145 provider/override 名单，
逐名带引号出现恰 3 处（core_externs/族名单/
emit_core）。
本段后无臂残余 509 名（完工 fresh 盘点：
登记臂 708 名 = 简单臂697 + 特殊臂10 +
ee_emit 条件臂1，core-简单臂 520 含特殊/条件臂11，
残余 509；其后首名 sa_io_writev_all）。

## 登记臂

`core_batch_refs` sa_io_buffer_free 臂后加
10 臂，guard 镜像 emit_core
（sa_io_buffer_len 59329、sa_io_close 59336、
sa_io_flush 59342、sa_io_read_exact 59317、
sa_io_read_line 59322、sa_io_stderr 59301、
sa_io_stdin 59299、sa_io_stdout 59300、
sa_io_write 59302、sa_io_write_all 59307）：
sa_io_buffer_len `n>=1` 经 sa_fmt_len；
sa_io_close `n>=1` 经 sa_cx_io_i63；
sa_io_flush `n>=0` 空引用；
sa_io_read_exact `n>=3` 经 sa_cx_io_read_exact；
sa_io_read_line `n>=3` 经 sa_cx_io_read_line；
sa_io_stderr `n>=0` 空引用；
sa_io_stdin `n>=0` 空引用；
sa_io_stdout `n>=0` 空引用；
sa_io_write `n>=4` 经 sa_cx_io_write；
sa_io_write_all `n>=3` 经 sa_cx_io_write。
6 名单 helper value、4 名空引用
Some([],false)（emit_core 常量体
`"0"`/`"3"`/`"1"`/`"2"`、guard n>=0、
无 helper 引用，仿 sa_coop_finish 空臂先例；
实测 byte-identical，未改 Some 引用）、
无 status（无 sa_fr 真状态）、
无条件引用（参数形只有 int_p/ptr_p/p 纯铸型，
无 float_p，故无 sa_f64 条件引用形）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned300/families11/declared160/named176/
unnamed124/ref_edges926。C md5
sa_io_buffer_len
`dd96941d0c5006e6324f7a7c7e0d0c39` 13502B、
sa_io_close
`900285ed239b8d5a885c53b496381e90` 12086B、
sa_io_flush
`d665f0c1dc507a36cc8586682bc3c2f2` 11714B、
sa_io_read_exact
`8074bbe2ac9cda874c5c0f8d63731c31` 27747B、
sa_io_read_line
`b0a787e1ab9886fa77640c006518c8a7` 40684B、
sa_io_stderr
`bc3537c3ff4927675f3f8ff14c550e14` 11717B、
sa_io_stdin
`d65be4ebeb284c53f685043726be2540` 11714B、
sa_io_stdout
`4c468cdec6751e3f0d515bb7cb3e68e9` 11717B、
sa_io_write
`bb668596220f8b59b35c0cf579df865e` 40582B、
sa_io_write_all
`37fa97c16674fcccef398839f167e26d` 40516B；
10 名合源 aligned300/uncovered1（仅
sa_io_buffer_len 一条 untagged：10 个
body 连续发射、细块记账只首个落 untagged 条，
如实登记不按 10 冒称）/families11/declared160/
named176/unnamed124/ref_edges926，
C 46936B md5
`2052b9932beb22c8f7e9d2772e0f78ea`。

补臂后：逐名 uncovered0，aligned301/
families12/declared161/named177
（ref_edges buffer_len/close 930、
flush/stderr/stdin/stdout 928、
read_exact/read_line/write_all 932、write 933），
**C md5 逐名同基线**；合源
aligned310/uncovered0/families21/declared170/
named186/unnamed124/ref_edges967，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist195 7 检单独跑范围 2304-2310
7/0 全绿；对基线 emit_c（3224a8e）同范围跑
3 过/4 红（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
旧 pin 无需同步（a4 全绿，无计数漂移）。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段194 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段194
  corpus-after 字段 diffs 0、dual 差 0**（1452 份 md5，
  478 行逐行相等，corpus-after.jsonl 逐字节同）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同（corpus log 除 elapsed 外与段194 逐字同）。
- suite 分段（TMPDIR 落 `.tmp/stream195/tmpdir`，judge
  by failing names）：A 450+450+450+1282、B 426、
  tail 13，合计 **3071 检**（基线 3064 + pin195 新增
  7 = 3071 检，A4 含 7 名全 ok），3071 过 0 红
  （a2 首跑 `emit_c core_http_client` loopback 红 1，
  a2 单独重跑 450/0 绿，判环境 flake；
  a1/a2/a3 合并跑 570s 超时截断于 a3 中途，
  test 变体恢复后 a3 单独重跑 450/0）。
  日志 md5：a1 `9d453a81`、
  a2 `1ffaca1d`、a3 `234c347d`、a4 `dc1bfde6`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段194）。
- 478 全扫（interp vs C）：match344 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout11，silent0；单跑 30s 复核
  29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d
  解决（interp/C rc0 stdout 同；9167d8f1f9
  本轮全扫已 match），有效口径
  match348/timeout7，与段194 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 233->234（合并段只进一位），
  末条 stream195-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream195-evidence-20270101.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `2305faf04096e7de4d0611b775e36d83af3c130115246aeea929d0c2b808e1bc`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 509 名（本段盘点
   519 - 本批 10；含 process_ext 通用臂 16 名），语料外
   minim uncovered=1 形仍在，后续按用户放行小族合并
   每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. io 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream195/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
