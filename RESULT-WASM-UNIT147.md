# RESULT-WASM-UNIT147 — 自选热点（collect_macros 门融合 + fold_defs plain-run）

Muse DM 70869 派 unit147 自选热点
定价（ack 70871）。基线远端 4ff661c8
（unit146 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。

## 147a 定价（远端 e97220a0，DM 70900）

新增 tools/wasm_pricing147.py。plain 墙
中位21（本机重启后偏慢，约为
unit146 两倍，A/B 交错仍有效）：
963_check 82.4 / si_check 97.9 /
si_build 184.5 / 963_build 80.5ms。
profile 中位15：si classify 45.4
（assign_call 24.4 最大单项、
find_assign 4.7、assign_op 4.5、
direct 2.9）；963 collect_macros 19.6
（4725 宏/body 32608 行）、
check_forbidden 14.0、collect_file
20.7、materialize 2.9；si_build code
61.3（whole 21.9、analyses 16.8、
site_count 10.1、returns_owning 9.2、
peephole 8.4）、verify 30.9
（process 19.2 referee 核不动）。
自选 collect_macros 逐行门融合 +
fold_defs 扫描面。

## 147b collect_macros 门融合（远端 655a5001，DM 70909）

cm_bracket_kind 单扫：原
cm_maybe_bracket 以 tt_lo 扫缩进判
首非 ws 字节为 '['，再 bracket_kind
以 bk_skip 重扫缩进，三层调用/行
（963 约 82k 行次：find_first/walk
全行 + scan_body body 行）。现一遍
缩进扫描直接判 kind；tt_lo/bk_skip
ws 集相同（space/FF/LF/CR/tab），
全 ws 或首非 ws 非 '[' 均为 0，
[MACRO]/[END_MACRO] 判定逐字同。
A/B 交错中位21：963_check -0.3%/
反序基线快 0.2%、si_check -1.8%/
反序基线快 1.9%、si_build -1.6%
——漂移与收益同量级，方向不一致，
结构性消除如实披露。

## 147c fold_defs plain-run（远端 e058cdf5，DM 70930）

fd_scan 字节表 + plain-run 跳过：
原逐字节递归、token 字节跨模块
Util.is_ident_char、plain 字节逐个
buf match。现 fd_tok 表
（ident_char 或 '.'，与原判定逐项
相同）扫 token；fd_plain 段（非
ident_start/引号/反斜杠，段内不改
状态）整段跳过，buf 存在时整段
add_substring；串内段同理只停
引号/反斜杠；串外孤反斜杠一字节。
字节/状态迁移等价。累计 A/B
交错中位21 vs 基线：963_check
+1.1%/反序基线快 0.2%、si_check
+2.2%/反序基线快 1.6%、si_build
-0.7%——本机漂移 ±2% 盖过收益，
方向不一致，结构性消除如实披露。

## 验证

探针 47 例（宏基本/缩进/tab/
formfeed/CR 缩进/无参/ws body/
[IF]/[REP] 体行/END 尾 ws/END 尾
junk/opener 尾空格/opener 无空格名/
tab 名/[MACROX] 类/无 opener 的
END/嵌套/缩进嵌套/未终止/dup 同/
dup 异/无名/纯 ws 名/注释括号/
双宏/宏在 body 后/ws 行/CRLF/空/
纯括号 + call 形态 + #def 基本/
点名/尾点/串内/转义串/前缀名/
双 def/行尾/数字名/负值/表达式）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同。examples186
705,535B 聚合 sha256 d9d811a37bc04a0f
全程不变。test_wasm 76/76。缺口
missing 0（1347/1347）。普查复跑
1942/1942（rc=0）。契约项
export/import 名缩短与 memory64
未动，等裁决。未跟踪 pycache/probe
未提交。
