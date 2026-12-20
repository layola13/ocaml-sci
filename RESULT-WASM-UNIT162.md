# RESULT-WASM-UNIT162 — 自选热点（ws 字节表缩进扫描 + locals/status/runs 单趟融合）

Muse DM 72021 派 unit162 自选热点
定价（ack 72023）。基线远端 dbb94b5e
（unit161 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 162a 定价（远端 948f8b0f，DM 72028）

新增 tools/wasm_pricing162.py。
plain 墙中位21：963_check 43.1 /
si_check 45.8 / si_build 82.9 /
963_build 45.5ms。profile 中位15：
963 collect_macros 12.2、
collect_file 11.9、check_forbidden
7.2；si classify 18.7（assign_call
6.1、process 9.3 referee 核不动）；
si_build whole 10.6、analyses 9.3、
peephole 4.5、returns_owning 4.2、
verify 14.8。自选 collect/whole/
analyses 剩余扫描与闭包面。

## 162b ws 字节表（远端 66af06e3，DM 72032）

tt_lo/tt_hi/bk_skip/bk_rest_ws 原
每缩进字节 is_ws_c 调用（或内联
match）+ 界检 src.[a]；改 ws_tab
字节表 + unsafe 读，表集与 is_ws_c
逐字同（space/FF/LF/CR/tab）。
A/B 交错中位21：963_check -2.3%/
反序基线慢 2.2%、si_check -4.4%/
反序基线慢 1.0%、si_build -3.8%/
反序基线慢 1.0% 方向一致，
963_build +0.3% 平。

## 162c locals 单趟融合（远端 adb9f6c3，DM 72044）

emit_function 的 status pairs
（combine+filter+map）、extra regs
（filteri）、local wtys（map+append
链）、RLE runs（fold+rev）改为
顶层 locals_walk 单趟：填
status_index、计 status_count、
累积 extra wty runs（逆序）；
extra reg 的 prim 原 prim_of_reg
每 reg 字符串哈希查 intern，改
reg_prim.(id) 直读（reg_ids 已带
intern id，值逐字同）；status/pc/
tmp/tmp32/aux 尾 runs 以 rle_push
接逆序累积器后 rev，wty 序与
RLE 逐字同。累计 A/B vs 基线：
si_build -1.7%/反序基线慢 1.0%、
963_build -4.8%/反序基线慢 2.9%、
si_check -0.5%/反序基线慢 2.4%、
963_check -2.6%/反序基线慢 2.9%
方向一致。

## 验证

探针 72 例（unit161 的 59 例 +
tab/formfeed/混合缩进/全 ws 行/
缩进宏/深缩进/尾注释等 ws 形
8 例 + fallible 多 status/float
混合/alloc-release/40 reg/纯参数
locals 形 5 例）基线/新
check+build-wasm rc 与输出逐字同、
wasm 逐字节同；examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变；
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑 1942/1942
（rc=0）。契约项 export/import 名
缩短与 memory64 未动等裁决；ococ
未动；未登 24。未跟踪 pycache/
probe 未提交。基线二进制与探针在
~/workspace/u162/。
