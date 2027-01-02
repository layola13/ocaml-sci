# RESULT 段234 string 10 名登记臂（2027-01-02）

依据：用户 2026-12-31 18:30 CST 主会话放行「放行段173
执行，后续小族合并成每段约10名一批」，2027-01-01 18:37
主会话确认维持约10名/段；段233已完工推回读（头
aff9ab4、登记臂1088、无臂残余129、suite3337分段
3337过/0红、478 mismatch0 有效 match348/timeout7、
change_log272）。本轮只收段234
（自盘点定族承 sa_string_code_point_at 起 residual
字母序前 10 名，change_log 只进一位），
不发 relay、不开下一段。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，
分支 `ruili-c-panic-residual-design`，基线头
`aff9ab4`（段233 RESULT，已推远端回读）。

## 提交链（本地五提交，本段推送回读见汇报）

| 提交 | 内容 |
|---|---|
| `a0be7c4` | DESIGN：盘点（无臂 129 名）、选族、红探针、字节不变证明 |
| `b4a5686` | 实现：`core_batch_refs` 加 10 臂（lib/emit_c.ml +51 行） |
| `196dc08` | pin：blocklist234 7 检，红验先行（基线 4 pin 红/实现后绿；无旧 pin 计数同步，见下） |
| `08627d3` | registry change_log 272->273 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 user release 2026-12-31 18:30 与段号。
`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。改动
文件全清单：DESIGN 本段文件、`lib/emit_c.ml`、
`test/test_sci.ml`、`known-fork-registry.json`、
`known-fork-registry.md`、
`known-fork-registry-stream234-evidence-20270102.jsonl`、
`tools/known_fork_registry_harness.py`、本 RESULT。

## 盘点与选族

core_externs 1217 名，core_batch_refs 登记臂 1088 名
（简单臂1071 + 特殊臂10 + ee_emit/push_f64/set_f64/
field_f64/write_f64 条件臂5 + 三引用臂2），
**无登记臂 129 名**：478 语料 uncovered0
只是语料触发面，语料外无臂名 minim 仍 uncovered=1，
残余面远未清。
选 residual 字母序前 10 名（承 sa_std_tui_write_text
之后，跳过已登记特殊/条件/三引用臂）：
sa_string_code_point_at（786 行）、
sa_string_concat（769 行）、
sa_string_ends_with（779 行）、
sa_string_from_bytes（788 行）、
sa_string_from_char_code（770 行）、
sa_string_from_code_point（787 行）、
sa_string_index_byte（777 行）、
sa_string_index_of（772 行）、
sa_string_index_of_fold（773 行）、
sa_string_index_rel（774 行），
无一已登记、无一在 held 名单、无一
override/provider 名。helper 闭包已由既有
probe_externs/fs 名单承载；
10 名均不在 stream145 provider/override 名单，
10 名带引号出现恰 3 处（core_externs/
probe或fs名单/emit_core）。
特殊情形：无通用臂名，10 名全 emit_core 显式臂
（index_of/index_of_fold 共用 sa_cx_st_index_of，
只登记本批名），未跳名未扩围。
本段后无臂残余 119 名（完工 fresh 盘点：
登记臂 1098 名 = 简单臂1081 + 特殊臂10 +
ee_emit/push_f64/set_f64/field_f64/write_f64
条件臂5 + 三引用臂2，core-简单臂 136 含特殊/
条件/三引用臂17，残余 119；其后首名
sa_string_index_stat）。

## 登记臂

`core_batch_refs` sa_std_tui_write_text 臂后加 10 臂，
guard 镜像 emit_core（基线行号：
sa_string_code_point_at 61010、sa_string_concat 60976、
sa_string_ends_with 60996、sa_string_from_bytes 61014、
sa_string_from_char_code 60978、
sa_string_from_code_point 61012、
sa_string_index_byte 60992、sa_string_index_of 60982、
sa_string_index_of_fold 60984、
sa_string_index_rel 60986）：
code_point_at n>=3、concat n>=4、ends_with n>=4、
from_bytes n>=2、from_char_code n>=1、
from_code_point n>=1、index_byte n>=4、
index_of n>=5、index_of_fold n>=5、index_rel n>=6；
sa_string_code_point_at 经 sa_cx_st_code_point_at；
sa_string_concat 经 sa_cx_st_concat；
sa_string_ends_with 经 sa_cx_st_ends_with；
sa_string_from_bytes 经 sa_cx_st_from_bytes；
sa_string_from_char_code 经 sa_cx_st_from_char_code；
sa_string_from_code_point 经 sa_cx_st_from_code_point；
sa_string_index_byte 经 sa_cx_st_index_byte；
sa_string_index_of 经 sa_cx_st_index_of；
sa_string_index_of_fold 经 sa_cx_st_index_of；
sa_string_index_rel 经 sa_cx_st_index_rel；
10 名单 helper value、无条件引用、
无 status（无 sa_fr 真状态）。

红探针先行（基线 minim）：逐名 uncovered1/
`untagged|<名>||false|true`；10 名同形
aligned334/families13/declared245/named261/
unnamed73/ref_edges1345。C md5
sa_string_code_point_at
`aedbce73ec92b3028a6cdca4f963693a` 30130B、
sa_string_concat
`c043a23b611f670161884541da060e8e` 31214B、
sa_string_ends_with
`6bd9b24953d54df32d52f7be899c821c` 30323B、
sa_string_from_bytes
`f045ab1d7738ae7de768f4a103378604` 30832B、
sa_string_from_char_code
`7ee971271750c5f4eca9f9bdab227c7f` 30139B、
sa_string_from_code_point
`740c80a26939bc3c3e0c6f6ab8067759` 30978B、
sa_string_index_byte
`7786ca4e5dbc61cb99d6d5b83a0d843a` 30357B、
sa_string_index_of
`9f4df1048c30e90f38f9db2e00f49783` 31245B、
sa_string_index_of_fold
`2877bc8e671ecc3d256033061908bb61` 31260B、
sa_string_index_rel
`8ed0ab94b1d4711b4e9e6b65cf1b297e` 31441B；
10 名合源 aligned334/uncovered1（仅
sa_string_code_point_at 一条 untagged：10 个 body
连续发射、细块记账只首个落 untagged 条，如实登记
不按 10 冒称）/families13/declared245/named261/
unnamed73/ref_edges1345，C 40316B md5
`486e4ce876979342ddc0720f2c8c7842`。

补臂后：逐名 uncovered0，10 名
aligned335/families14/declared246/named262/
unnamed73/ref_edges1351/1352/1352/1350/1349/
1349/1352/1353/1353/1354（按上列名序），
**C md5 逐名同基线**；合源
aligned344/uncovered0/families23/declared255/
named271/unnamed73/ref_edges1410，
**C md5 同基线**。
语义变化明示：10 名形状由 untagged 保守 root 转登记
extern_core root，生成字节不变。

pin 红验：blocklist234 7 检单独跑范围 2577-2583
7/0 全绿（decl 对照名取本批末名
sa_string_index_rel，guard+3=9 参；
family_covers ws_prefix=2 在源序首名
sa_string_code_point_at）；
首版 pin 即绿（对照名已按段233教训核对）。
对基线 emit_c（aff9ab4）同范围跑 3 过/4 红
（merged10_family_covers、
merged10_decl_conditional、verdict_registration_only、
report_fields_byte_eq 4 个 pin 检 FAIL；
synthetic_shadow_uncut、accounting_identities、
escapes_independent 三个不变式检 ok）。
无旧 pin 计数同步需求：A4 1555/0 全绿，
本批名未撞旧 pin 计数，如实登记。

## 验证读数

- hello md5 `c522e7de0392ba0f47aab8e55550d8fc` 35049B
  不变（fresh 复核）。
- 478 四模式语料：with C 363，四模式总量与段233 全同
  （escape 32390255 / default 17616826 / shrink_only
  17620004 / pool_only 32385693），**对段233
  corpus-after 字段 diffs 0、dual 差 0**
  （corpus-after.jsonl 逐字节同，md5
  9650b539da38827496ad47b4417c4942）；
  fam_aligned 94606、uncovered 0、families 5922、
  declared 55099、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、
  cp_pooled 53、cp_replacements 267、straddle 363
  全同。
- suite 分段（TMPDIR 落 `.tmp/stream234/tmpdir`，judge
  by failing names）：A 450+450+450+1555、B 426、
  tail 13，合计 **3344 检**（基线 3337 + pin234 新增
  7 = 3344 检，A4 含 7 名全 ok），**3344 过/0 红**：
  本轮 a2 `emit_c core_http_client` loopback 通过
  450/0，无红需基线复现。A 分 a1/a2、a3、a4 分跑，
  B 与 tail 分跑（每单次测试仍在 10 分钟上限内；
  a3 首跑被外层 timeout560 截断、单独重跑 450/0，
  如实登记）。日志 md5：a1 `9d453a81`、a2 `1ffaca1d`、
  a3 `234c347d`、a4 `fb199750`、
  b `c6cf2b7d`、tail `e8e34230`
  （a1/a2/a3/b/tail 同段233 绿版）。
- 478 全扫（interp vs C）：原始 match345 / mismatch0 /
  emit_reject115 / match_stub5 / stub_surface3 /
  timeout10，silent0；单跑 30s 复核
  e4bc24474d/acfa451075/ad9bab9cfa
  三例解决（interp/C rc0 stdout 同；29755ec96b
  本轮原始即 match），
  有效口径 match348/mismatch0/timeout7，与段233 同。
  b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 272->273（合并段只进一位），
  末条 stream234-merged10-arms ruling_relay 0（用户
  主会话放行、无 relay 号）type 改 entry_id -；
  entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream234-evidence-20270102.jsonl`
  9 行；validate ok、generate/check-view ok、
  gate --expect 23,0,18 ok；registry_sha256
  `a69c873fa16c141c933f14f4fedac58ccf1faa7a6f58e363536030d54fb05c76`。

## 残留面（如实登记，不冒充全清）

1. core 名无 core_batch_refs 登记臂仍 119 名（本段盘点
   129 - 本批 10），
   语料外 minim uncovered=1 形仍在，后续按用户放行
   小族合并每段约10名一批。
2. `family_span.fs_cut` 字段与分析侧 uncut 分支保留
   （段164 残留 1，shadow/cut 机制本身）。
3. 细块 refs 仍 span 词法标识符派生（段164 残留 2）。
4. 动态族 piece 名声明标识符匹配（段164 残留 3）。
5. report 退役字段恒 0 保留 JSON 形状（段164 残留 5）。
6. 47 类型差与本段正交，待 BEAR，未碰。
7. string 本批10名登记已闭合。

## 未动

held（residual11/21/24/25、inventory166 opendir/
169 recvfrom、resweep99、SAB）未碰；默认流式未切
（仍 shadow）；未合并 ruili-c；未发 relay、
未改 processed.json/memory。staging 只落 `~/workspace` 内
（`.tmp/stream234/` 树内 scratch）。禁整 env/ps 探查已遵守，
凭证行未记录转发。只做这一段，未开下一段。
