# RESULT-WASM-UNIT117 — 自选热点（collect_macros + owning 分析）

Muse DM 68628 派 unit117 自选热点（ack 68633）。
基线远端 d971d6ff（unit116 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。

注：本机运行中重启、内存紧，绝对值约 unit116
时 1.85 倍（963_check 墙 94.3ms vs ~51）；相对
占比与交错 A/B/阶段中位为准，如实披露。

## 117a 定价（远端 ba4e33d5，DM 68653）

新增 tools/wasm_pricing117.py（全 SA_PROFILE 阶段
中位15 + plain 墙中位21 + --hash/--ab）。963_check
墙 94.3ms：collect_macros 15.6 + check_forbidden
13.4 = 29.0（墙 31%，49,794 行/4,725 宏/32,608
宏体行/扫描 2.07MB），collect_read 16.2
（read_split 11.9），classify 6.2。si_build 墙
231.9：code 91.3（whole 29.2/analyses 23.1/
expand 15.9/peephole 15.7）、verify 28.3
（process 16.8）、classify 48.1、returns_owning
11.5、site_count 10.2。自选：963 collect 侧
collect_macros+check_forbidden，继而 si_build
owning 分析同类重复哈希。

## 试形披露：check_forbidden 全状态传递（撤回）

check_forbidden 改尾递归状态传递（去每行 10 refs
+ 4 闭包）：阶段 13.5→21.8ms 变慢（逐字节尾
调用 + 元组返回抵消 refs 分配），撤回，保持
while+refs 形。差分探针 1556 例（手工 56 +
随机 1500）基线 vs 试形逐字同，证明转写等价
但无收益。

## 117b collect_macros（远端 97ab2da9，DM 68679）

macros 表 create 32→1024（4,725 条反复 rehash）；
parse_macro_opener 状态传递 token 扫描（去 refs/
spans list/rev/strip 闭包，语义逐字转写）；
bracket_led 首字快路（exists/collect_body 的
first_non_ws）。阶段交错中位15 collect_macros
16.7→16.0ms；墙 A/B 中位21 963_check 91.9→91.9、
963_build +0.3、si_check -2.0%（噪声披露）。
宏探针 22 例基线 vs 新逐字同。

## 117c owning_fresh_of id 线程化（远端 fd0bb40d，DM 68688）

融合扫描内同一寄存器名每指令哈希 2-4 次
（classify + note_def + aliases/taint/mark）→
算一次 id 线程传递（cur_dst）。阶段交错中位15
si_build owning_scan 16.0→14.0、analyses
24.2→21.7、code 93.9→91.3ms；墙 A/B 中位21
+1.0% 噪声内（profile 墙 -6.4ms），披露。
examples186 哈希不变。

## 117d defs 平行数组 + site_count 计数（远端 bc381233，DM 68692）

owning 两处 defs (ref,ref) cell（每已定义寄存器
分配）→ def_seen/def_ok/def_deps 平行数组；
site_count fold_left 元组（每指令分配）→ ref
计数，release id 算一次（原 3 次）。阶段交错
中位15 si_build site_count 10.2→9.2、analyses
23.2→22.3、code 91.1→85.6ms（returns_owning
11.2→11.4 噪声）。累计 117b+c+d 墙 A/B 中位21
si_build 254.2→239.3ms（-5.9%）。examples186
哈希不变。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm 76/76。
缺口 missing 0（1347/1347）。普查复跑
1942/1942。契约项 export/import 名缩短与
memory64 未动，等裁决。
