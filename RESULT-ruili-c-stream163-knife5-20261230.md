# RESULT 段163 刀五删文本解析（2026-12-30）

依据：用户 2026-12-28 终局令「分批清零后紧随刀五删文本解析，BEAR 读数并行，
不等试拼」+ muse relay 108403「段162清零记账72791c47；下一轮刀五删文本解析
按终局令开」+ watch relay 108406 已回 muse 开工。
工作树 `~/workspace/ocaml-sci-panic-residual-design`，分支
`ruili-c-panic-residual-design`，基线头
`72791c473cf92124a3ae17fdf8cb13158923df6b`（段162 RESULT，已推远端回读）。

## 提交链（本地，未推送，待 watch 核推回读汇报 muse）

| 提交 | 内容 |
|---|---|
| `d6c3228` | DESIGN：消费者盘点、登记缺口 A/B/C/D、删除清单、report 退役口径 |
| `8b6d9b0` | checkpoint unproven：piece 名登记表（98 静态族/2844 pieces，+1163 行）+ `fs_piece_names` plumbing，旧文本判定仍活 |
| `6a96d7b` | 刀五实施：删文本 chunk 分类器/`shrink_analyze`/`shrink_c`/collision/`SA_EMIT_C_BLOCKLIST=0` 逃生/dual 文本侧/constpool_c 粗归属，判定只读登记（+511/-2134 行） |
| `77ad3ea` | pin：blocklist163 7 检 + verdict/escapes/constpool/collision pin 同步退役 |
| `87f16ee` | pin fix：退役 dual/guard 计数同步（closure_extra、span/ref guard、piece group） |
| `7f8818b` | pin fix2：合成 derived piece + blocklist111 登记计数 |
| `858474c` | registry change_log 201->202 + evidence 9 行 |
| 本文件 | RESULT |

每提交带 relay 108403/108406。`bin/main.ml`、`lib/compile.ml` 相对基线 diff0。
`lib/emit_c.ml` 71490 -> 71146 行（net -344；删文本判定 -2134/+511，
登记表 +1163）。lib 内 grep `shrink_analyze`/`shrink_c`/`collision_measure`/
`SA_EMIT_C_BLOCKLIST`：仅注释提及 + `SA_EMIT_C_BLOCKLIST_REPORT` 报告 env。

## 删除口径（真删除）

- 生产路径 shrink 与 constpool 判定只走块清单/family 登记：piece 名/kind
  由登记表（静态族）或声明名标识符匹配（动态族 cond_*/builtin_externs/
  extern_weak/extern_core/provider）填充 `fs_piece_names`；查不到/件数不符
  响亮 failwith。
- 词法字面量扫描保留（注释/char/预处理行排除，那是词法不是块边界猜测）；
  `constpool_gen` 词法扫描 + 收益门槛保留。
- 未登记跨度（family 外粗块残差、合成形、fs_cut=false shadow 族）统一保守
  root unit：names=[]、refs=span 词法标识符扫描、kind=Bk_untagged。
  无 families 时 `shrink_c_blocklist` = 全文本（保守，API 语义变更明示）。
- 空白归属：单位 core span 排序平铺，kept 单位发射
  `[上一单位 core_stop, 本单位 core_stop)`，首单位自 0，末单位 kept 延至
  文本尾；末单位 dropped 时尾随空白仍发射。逐字节不变由语料 1452 md5 证明。

## report 字段退役（明示，非对拍通过）

字段保留仅为 JSON 形状兼容，退役字段恒 0/空：text_only/list_only/ws_*/
kind diffs/coll_*/ambig_*/name_mismatch/drop_mismatch/name_examples/
ref_edges_text_sa/coarse_delegated_shrink、`dr_*` 对拍字段、
constpool_dual 差字段（cpd_byte_eq 恒真）、ref_group_*/closure_*、
ref_fallback/span_fallback/span_ws_diff/mismatch/missing。
同义保留：bytes/blocks/units/gap_bytes/extra_roots/list_keep/fine_*/fam_*/
ref_*/span_*/cp_*。字段义变更明示：`chunks` 改报单位数（=units）；
text_keep=list_keep 同值（kept 单位 core 字节和）；
span_exact=span_covered；bla_coarse_chunks 重定义为 fine entries 数；
bla_straddle 重定义为 piece hi 超出所在粗块 bstop 的计数（语料仍 363）。

## 验证读数

- minim 三同：hello/fib/vtable/sha256 基线默认 = 基线文本法
  （`SA_EMIT_C_BLOCKLIST=0`）= 删后默认，md5 分别
  `c522e7de0392ba0f47aab8e55550d8fc` 35049B、
  `224cd07e2d709fe59ed0e58e4bd10c53` 36395B、
  `e68f39e9a8ab515b269c8f2779638622` 52404B、
  `cd4df9388568ab3c97877909dc8e20dc` 49979B；
  fam10（10 族触发形）删前删后同 `e4066b28ea98bd3bbdb0763228c08eac` 76746B。
  hello 完工 fresh 复核 md5 同上 35049B。
- 478 四模式语料：with C 363，四模式总量与基线全同（escape 32390255 /
  default 17616826 / shrink_only 17620004 / pool_only 32385693），
  **1452 份 md5 对基线 diffs 0**；fam_aligned 94606、uncovered 0、
  fine_anchored 94606、fine_derived 0、ref_edges_source 457150、
  cp_candidates 10456=cp_fine、cp_coarse 0、cp_pooled 53、
  cp_replacements 267、straddle 363 全同基线。dual JSON 363 例差仅退役/
  重定义字段：chunks 97681->97314（=units，-363 尾随 ws 单位）、
  units 97677->97314、list_keep 17619633->17616949（kept 细块 core 不含
  尾换行）、text_keep=list_keep、ref_edges_text_sa 281090->0、
  ref_closure_extra_entry 1031->0、ambig_chunks 403->0、
  name_mismatch 1->0、ws_*->0。
- suite 分段（TMPDIR 落 `.tmp/stream163/tmpdir`，judge by failing names）：
  A 450+450+450+1058、B 426、tail 13，合计 **2847 passed / 0 failed /
  0 skipped**（基线 2840 + pin163 新增 7；段162 唯一红
  `emit_c core_http_client` 本轮 A2 通过，环境 loopback 抖动消退，
  未冒充基线全绿——基线为 2839/1 环境红）。A 整跑 570s 包装超时，A3 孤儿
  进程跑完 450/0；test 文件 variant 经逆 gate 变换 + HEAD main 还原纯 pin 版
  后提交，A4/B/tail 以 SEG_ONLY 复跑。A4 首跑 56 红、次跑 4 红，全部为
  退役计数 pin 期望（closure_extra 38+5 处、span/ref guard 10 检、
  blocklist80/82/84/85/111 新语义），同步后 1058/0。日志 md5：
  a1 `9d453a81`、a2 `1ffaca1d`、a3 `234c347d`、a4 `36f34653`、
  b `c6cf2b7d`、tail `e8e34230`。分段后 test 文件已还原纯 pin 版，
  tracked 干净（仅既有 untracked scratch）。
- 478 全扫（interp vs C）：match345 / mismatch0 / emit_reject115 /
  match_stub5 / stub_surface3 / timeout10，silent0；单跑 30s 复核
  acfa451075/ad9bab9cfa/e4bc24474d 解决（interp/C rc0 stdout 同），
  29755ec96b/9167d8f1f9 本轮全扫已 match；有效口径 match348/timeout7，
  与段162 同。b035b476ae thr_sig interp 30s 仍 timeout、C rc8（已知）。
- registry：change_log 201->202，末条 stream163-knife5 ruling 108403
  type 改 entry_id -；entries/candidates/tombstones 23/0/18 不变，
  layers A=24 B=12 C=5 不变；evidence
  `known-fork-registry-stream163-evidence-20261230.jsonl` 9 行；
  validate ok、generate/check-view ok、gate --expect 23,0,18 ok；
  registry_sha256
  `e15feb23faf27afb1de70fe73670d6a1e4f4cdd757c1e82412f7a09160264a9d`。

## 残留面（如实登记，不冒充全删）

1. 细块（user_func 等程序相关块）refs 仍为 span 内词法标识符扫描派生，
   非声明表；源侧逐模板 refs 镜像是下一刀量级，本段未做。
2. 动态族 piece 名按「声明名在 piece 内以标识符出现」词法匹配，
   kind 词法派生。
3. `extern_core_*_cut` 等 cut 标记未清：fs_cut 仍是 shadow/cut 语义开关，
   合成 pin 用 uncut 形。
4. 新发现未覆盖形状：`sa_std_compress_supported` core body 无 extern_core
   登记（core_batch_refs 缺臂），语料外形状 fam_uncovered=1，删后保守
   root 处理、字节不变；缺臂本身未修（不在本段口径）。
5. report 退役字段恒 0 保留 JSON 形状（见上），不是对拍通过。
6. 47 类型差与本段正交，待 BEAR。

## 未动

held（residual11/21/24/25、inventory166/169、resweep99、ococ hello、SAB）
未碰；默认流式未切（仍 shadow）；未合并 ruili-c；未推送、未发 relay、
未改水位/memory——完工后 watch 核推回读汇报 muse。staging 只落
`~/workspace` 内（`.tmp/stream163/` 树内 scratch）。禁整 env 探查已遵守，
凭证行未记录转发。
