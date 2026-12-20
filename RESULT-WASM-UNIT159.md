# RESULT-WASM-UNIT159 — 自选热点（whole 试发前置 + 首字门/label span）

Muse DM 71761 派 unit159 自选热点
定价（ack 71765）。基线远端 1035ea2c
（unit158 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 159a 定价（远端 4f64029e，DM 71775）

新增 tools/wasm_pricing159.py。
plain 墙中位21：963_check 43.9 /
si_check 45.2 / si_build 83.8 /
963_build 44.5ms。profile 中位15：
si classify 24.8（assign_call 12.4
最大单项、process 9.3 referee
核不动）；963 collect_macros 11.8、
check_forbidden 7.1；si_build code
28.0（whole 10.2、analyses 8.7、
peephole 4.7、returns_owning 4.1）、
verify 14.3。自选 whole 试发顺序面。

## 159b whole 试发前置（远端 514d1816，DM 71779）

whole-function 试发原在 units 形成
之后：试发成功时 units 形成（每
loop region 一次 dry-run emit_range
+ unit_of_seg 填充）纯浪费。改试发
前置、成功跳过 units 形成。试发
从不读 unit_of_seg/n_units：
no_dispatch 下 dispatch 转移在
emit_jump / 条件 None,None 处先
raise Region_fail 才轮到读它们，
故先行试发字节相同；失败路径
form_units 原样形成。A/B 交错
中位21：si_build -1.2%/反序基线
慢 2.1% 方向一致；963_build
+1.7%（漂移披露）。

## 159c 首字门 + label span（远端 b5335010，DM 71786）

inline_set 首字门（layout 新增
inline_first 位表，expand 每 call
位点的存在扫描与候选判定免字符串
哈希，clear bit 证非成员）；
is_label_line span 化（原每普通行
Util.trim + String.sub 拷贝，改
tt_lo/tt_hi 界 + span ident 测试，
trim 空白集与 is_ws_c 完全相同）。
累计 A/B vs 基线：si_build +0.8%/
反序基线慢 2.4% 方向不一致、
si_check -2.4%、963_build +0.6%
——本机漂移盖过收益，结构性消除
如实披露。

## 验证

探针 34 例（unit158 CFG/owning
26 例 + label 形/下划线数字 label/
非 label 冒号/inline leaf/inline
loop leaf/非 inline call/whole
失败 dispatch/单段 branch 8 例）
基线/新 check+build-wasm rc 与
输出逐字同、wasm 逐字节同；
examples186 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。
