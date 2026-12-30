# DESIGN ruili-c 段163 刀五删文本解析（2026-12-30）

依据用户 2026-12-28 终局令「分批清零后紧随刀五删
文本解析，BEAR 读数并行，不等试拼」+ muse relay
108403「段162清零记账72791c47；下一轮刀五删文本
解析按终局令开」+ watch relay 108406 已回 muse
开工。基线 72791c473cf92124a3ae17fdf8cb13158923df6b
（段162 RESULT，已推远端回读），tracked 干净。
段81 口径：粗段委托障碍解后删文本解析，逃生 env
SA_EMIT_C_BLOCKLIST=0 随文本判定一并删；字面量词法
扫描（注释/char/预处理行排除）保留，那是词法不是
块边界猜测。段82-162 已把 family verdict/refs/span
改读声明、uncovered 94606/94606 清零，前置已解。
本轮只收这一段；不碰 held（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB），
不切默认流式，不合并 ruili-c，不推送不发 relay
不改水位/memory，完工待 watch 核推回读汇报。
禁整 env 输出探查（muse 108403）。

## 现状盘点（基线亲核）

lib/emit_c.ml 71490 行。文本解析面与消费者：

1. `shrink_analyze`（63926 起约 716 行）：注释/字面量
   剥离、token-pasting 宏解析、顶层 chunk 切分、
   chunk 分类（defined names/droppable/root/refs）、
   文本闭包。消费者：`shrink_c`、blocklist 分析
   （fine entries/units 现由 chunk 与 block span
   求交派生）、collision 测量、dual 对拍文本一侧。
2. `shrink_c`（64642）：纯文本 shrink。消费者：
   emit 路径逃生分支、pin verdict_eq_text/escapes
   对拍（test 中 shrink_c 引用 120 处）。
3. `blocklist_analyze_families`（65080）：判定单位
   现构造为：粗块内每 chunk 一 fine entry（名/
   kind/span 初值来自 classifier，verdict/refs/span
   在 family 对齐且 cut 时改读声明，守卫回退
   classifier）；细块（decl/const/fill/reg_init/
   user_func/main）一 unit，名/verdict 读登记，
   refs 现为块内 chunk refs 并集；gap chunk 作
   Untagged root unit（块登记平铺全文本，gap_bytes
   语料/hello 均为 0，此分支生产不可达，合成
   pin 可达）。
4. `collision_measure`（65872）：同名撞名反事实
   测量，只读报告，输入 chunk 数组。段82 测得
   保留量为零后未切判定；无生产消费者。
5. `blocklist_dual_families`（66168）：文本 vs 清单
   双跑对拍 + REPORT JSON 全部字段的产地。
6. `shrink_c_blocklist_map_fine_families`（66425）：
   按 chunk span 输出（chunk 带上一 chunk 尾换行），
   span_map 把 family 对齐 chunk 的发射段换成源
   piece span（守卫 exact 才换）。
7. constpool：`constpool_gen`（66573）词法字面量
   扫描 + 精确收益门槛，保留；`constpool_c`
   （66799）全文本归属（每出现皆候选），消费者
   逃生分支 + pin 对拍；`constpool_c_blocklist_
   fine_families`（66826）清单归属，生产路径，
   cp_coarse 语料已 0（fine 覆盖完整），粗候选
   分支只剩合成/残差形状；`constpool_dual`
   （66913）文本 vs 清单对拍。
8. emit 路径（68796 `emit_c_prepare`）：
   SA_EMIT_C_BLOCKLIST=0 逃生回 shrink_c +
   constpool_c；REPORT env 双跑只读；
   SA_EMIT_C_SHRINK/CONSTPOOL=0 独立逃生保留
   （关 shrink/关池，不是文本判定逃生）。
9. shadow125/126/127：shadow125 preanalyze 读
   blocklist 分析做保留集对账（env 门控只读）；
   126/127 TU 分片读 blocks/map，不读 chunk。
   流式 130/131 读 emit_c_prepare 产物，不读
   chunk。bin/main.ml、lib/compile.ml 预期 diff0。
10. extern_core_*_cut 等 cut 标记：全部 true，
    fs_cut 仍是 shadow/cut 语义开关（合成 pin
    用 uncut 形验证 shadow 记账）。删文本后
    uncut 不再有 classifier 可回退，语义须重定
    （见下），标记本身可清但牵连 pin 合成面，
    本段先保语义、登记残留，不冒充全清。

## 关键缺口（删 chunk 前必须补的登记）

uncovered=0 只证明每 fine entry 落在某 family 内
且名/判定/refs/span 与声明一致；以下信息现仍只
存在于 classifier，删前须落登记：

A. **piece → defined names/kind**：family_decl 只
   声明名字集合与 refs 表，piece（family_piece）
   不带名。判定单位按 piece 切分时需要每 piece
   的 defined names（闭包按名标记）与 kind
   （fine_by_kind 记账、constpool pp 保守 Gap）。
   方案：离线生成登记表（基线 classifier 在
   478 语料上逐 family 逐 piece 取 entry 名/kind，
   跨例合并校验一致性，生成数据表入源码，
   注明生成口径），`emit_family_pieces` 按
   fam_name 查表填 `fs_piece_names`；查不到或
   piece 数不符响亮失败（新族未登记不许静默
   错剪）。动态族（cond_*/builtin_externs/
   extern_weak/extern_core/provider，dyn_close）
   piece 随程序变，call site 已声明 droppable/
   root 名集合，piece 名按「声明名在 piece 内
   以标识符出现」词法匹配赋值，基线语料逐例
   与 classifier entry 名对拍验证后才切。
   header 单 piece 族名空/kind pp 手工登记。
   合成 pin 自构造 family_span：fs_piece_names
   空且单 piece 时名读 decl droppable+root
   （合成形语义不变），多 piece 空表作未登记
   处理（见 C）。
B. **细块 refs**：user_func 等程序相关块的 refs
   现为块内 chunk refs 并集。源侧逐模板镜像
   （emit_function 207 处 sprintf 模板 + call
   site guard/funnel）是另一刀量级，本段不做；
   方案：登记 span 内词法标识符扫描（剥注释/
   字面量后取标识符集），不切 chunk、不分类、
   不猜边界，与 constpool 字面量扫描同属词法
   保留面。等价性：chunk refs 并集 = 块内标识符
   集 + paste 合成 refs；细块内无 paste 宏调用
   （生成期对拍验证），pp 行标识符（如
   __GNUC__）多出但不命名任何判定单位，闭包
   不变。登记为残留：user 块 refs 仍词法派生，
   非声明表；源侧 refs 镜像挂账下一刀。
C. **未登记跨度**（family 外粗块残差、合成形
   多 piece 空表、fs_cut=false 的 shadow 族）：
   现回退 classifier。删后统一作保守 root
   unit：span 为登记单位之间的空隙，refs 为
   全部单位名（保活一切，绝不静默错剪），
   uncovered 计数照常报。语料/hello 此面为 0，
   字节不变；未覆盖形状字节可能变大（保活），
   如实登记，不冒充等价。fs_cut=false 语义
   重定为「未切族按未登记保守处理 + shadow
   记账照常」，合成 pin 期望同步。
D. **空白归属**：现发射按 chunk span（chunk 带
   上一 chunk 尾换行）。新发射按单位 core span
   排序平铺：kept 单位发射 [上一单位 core_stop,
   本单位 core_stop)，首单位自 0，末单位 kept
   时延至文本尾。piece core span 已与 chunk
   span exact（span_exact=94606/94606）；细块
   core_stop 须登记（块 span 含尾换行，chunk
   core 止于 ;/}，pp 结尾块含换行）：close_seg79
   增加 core_stop 登记，call site 按末 emit 形
   给值，生成期与基线 chunk span 对拍。
   gap/Untagged、粗段、extra_roots：gap 生产
   不可达（平铺登记），合成形走 C；粗块本身
   不再是判定单位（piece 单位 + 残差 root）；
   extra_roots 显式登记保留（闭包种子不变）。
   constpool 粗候选：cp_coarse=0 已证 fine
   覆盖完整，归属只查 fine entry（piece 单位）
   与细块，粗分支删，cp_coarse 字段恒 0 保留
   字段义（粗归属计数，删后无粗归属）。

## 删除清单与保留面

删：shrink_analyze、shrink_c、shrink_chunk 类型、
collision_measure、SA_EMIT_C_BLOCKLIST 逃生分支、
dual 文本一侧（text_keep/text_only/list_only/ws
差的文本判定来源）、constpool_c 全文本归属与
constpool_dual 文本一侧、blocklist 分析内 chunk
求交构造。预计删约 1500-1900 行（实施后实测）。

保留：constpool_gen 词法扫描与收益门槛、细块
refs 词法标识符扫描（B 登记残留）、dyn piece
名声明匹配（A）、family/block 登记与闭包、
REPORT env（字段见下）、SHRINK/CONSTPOOL=0
独立逃生、shadow125/126/127、流式 shadow。

REPORT 字段口径：能由登记同义填充的保留同义
（bytes/blocks/units/gap_bytes/extra_roots/
list_keep/fine_*/fam_*/ref_*/span_*/cp_*）；
chunks 改报单位数（原 chunk 数，删后无 chunk，
字段义变更明示，pin 同步）；text_keep 退役为
list_keep 同值、text_only/list_only/ws_*/
text_only_kind/list_only_kind/coll_*/ambig_*/
name_mismatch/drop_mismatch/name_examples/
ref_edges_text_sa/straddle/coarse_chunks/
coarse_delegated_shrink 退役恒 0/空（双跑对拍
对象已删，恒零不是对拍通过，RESULT 明示；
字段保留仅为 JSON 形状兼容，pin 同步期望）。
dr_text_only/dr_list_only/dr_name_mismatch/
dr_drop_mismatch 同退役恒 0。constpool_dual
差字段同理恒 0，cpd_byte_eq 恒真退役。

pin 同步：verdict_eq_text 58 处改判「清单判定
= 默认发射且 dual 退役字段恒零」；escapes 58
处改判「BLOCKLIST=0 已退役为 no-op，字节同
默认，SHRINK/CONSTPOOL 逃生独立不变」；
synthetic_shadow_uncut 46 处按 C 语义同步；
其余绝对记账（aligned/uncovered/span/ref 等）
预期不变，变了逐处核因不许机械改数掩盖回归。

## probe 与验证口径

probe 先败后过：基线取 hello + minim（十一形
等价小样本：hello/fib/vtable + sha256 minim）
默认 C md5 与文本法（BLOCKLIST=0）对拍证据；
删后默认 C 逐字节同基线（md5 三同：基线/
删后/hello c522e7de0392ba0f47aab8e55550d8fc
35049B）。生成登记表前先 dump 基线逐 family
piece 名/kind + dyn 匹配对拍 + 细块 refs 扫描
对拍，差非零先停。

验证：suite 分段（单次上限 10 分钟，judge by
failing names，TMPDIR 落 .tmp/stream163/tmpdir，
分段 variant 还原纯 pin 版；段162 基线 2840
中 2839 过、1 红 emit_c core_http_client 基线
同红环境 loopback，再现须同范围基线复现定性）；
478 四模式语料 md5 对基线 diffs0、mismatch0
（有效 match348/timeout7）；hello md5 不变；
uncovered/fam_aligned 仍 0/94606；registry
change_log 201->202 + evidence，validate/gate
复核；RESULT 落盘（删行数、残留面如实列）。
小步提交：DESIGN → checkpoint（登记表+新分析
shadow 对拍，标 unproven）→ 实施删除 → pin
适配 → registry → RESULT，每提交带 relay
108403/108406。staging 只落 ~/workspace 内
（.tmp/stream163/）。
