# RESULT-WASM-UNIT172 — 自选热点（owning/escaped id 列表 + fresh 段扫描）

Muse 派 unit172 自选热点定价
（DM 72572，ack 72577）。基线远端
c29c48bc（unit171 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），
普查 1942/1942，test_wasm 76/76，
缺口 0。契约项 export/import 名缩短、
memory64 仍等裁决，未动。ococ 未动。
不登 24 机器，本地做。工具链
dune 3.14.0 / ocamlc 4.14.1。

## 172a 定价（远端 89eaa7d5，DM 72585）

新增 tools/wasm_pricing172.py。
plain 墙中位21：963_check 42.9 /
si_check 46.1 / si_build 86.7 /
963_build 44.5ms。profile 中位15：
963 collect_file 11.4、
collect_macros 11.2、check_forbidden
6.7；si classify 24.7（assign_call
12.7 profile 膨胀、process 9.7
referee）；si_build whole 10.0、
analyses 8.6、peephole 4.5、
returns_owning 4.1、verify 15.2。
自选 assign_call 剩余拷贝面 +
emit analyses/owning 扫描面。

## 172b owning id 列表（远端 a2d1156d，DM 72601）

owning_regs_of_raw / owning_fresh_of
候选改 seen-id 列表排序回 intern 序
（候选数组逐字同）；owning_fresh_of
escaped 清除改 escaped-id 列表
（每 id 于 false->true 时 cons 一次，
清除集同）。原每函数 Array.iteri
全 intern 表三趟。

A/B 交错中位21 漂移盖过收益如实
披露（si_build +1.5%/反序基线快
6.0%、963_build +1.1%/反序基线快
1.2%），结构性消除。

## 172c escaped id 列表 + fresh 段扫描（远端 6758d43c，DM 72614）

escaped_regs_of 返回 escaped id
列表，rewrite_copies/site_count
清除 owning 改列表迭代（原
Array.iteri 全 intern 表）。
fresh_regs_of 段扫描顶层状态传递
（原 Array.iteri + List.iter 闭包/段，
stamp/判定逐字同）。

累计 A/B vs 基线中位21 漂移盖过
收益如实披露（si_build +0.6%/
反序基线快 1.0%、963_build +1.4%/
反序基线快 2.1%、963_check -0.4%、
si_check +0.9%）。

## 验证

探针 310 例（unit171 的 300 +
owning alloc-release/alias/store/
arg/borrow-arg/arena/双 alloc/
loop/escape 链/param-release 10）
基线/新 check+build-wasm rc 与输出
逐字同、wasm 逐字节同。examples186
705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。
test_wasm 76/76；缺口 missing 0
（1347/1347）；普查复跑
1942/1942（rc=0）。

契约项 export/import 名缩短与
memory64 未动等裁决；ococ 未动；
未登 24。未跟踪 pycache/probe
未提交。基线二进制与探针在
~/workspace/u172/。
