# RESULT-WASM-UNIT131 — 自选热点（classify_direct kind 分发/emit_segment dst 单算）

Muse DM 69749 派 unit131 自选热点（ack 69758）。
基线远端 8c326987（unit130 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 131a 定价（远端 0d80d0a9，DM 69780）

新增 tools/wasm_pricing131.py。plain 墙中位21：
963_check 47.3 / si_check 50.3 / si_build
94.5 / 963_build 49.4ms。profile 中位15：
si classify 25.8（body 17.1、assign_call
8.0、direct 6.8、assign_op 2.4、
find_assign 2.3）；963 collect_file 21.5
（collect_macros 8.0、read_split 7.1、
check_forbidden 6.3、import_scan 2.4）；
si_build code 32.5（whole 13.7、analyses
8.1、peephole 4.2、rewrite_copies 4.1）、
verify 13.0（process 5.6 referee 核不动）。
自选 classify direct 路径 + code whole
（emit 本体，whole_fail=0）内部。

## 131b classify_direct kind 分发（远端 b784b9c8，DM 69792）

首词 (长度,首字符) kind 分发：fw_eq 链每行
至多 ~11 次闭包调用改组内 ≤2 次；kind 互斥
（首词唯一）分支选择同，!/^/? 前缀与
panic( 形式不命中 kind、原检查保留。
探针 23 例（store/atomic_store/jmp/br/
br_null/call/call_indirect/ret/panic/
panic()/panic_msg/fence/transfer/memcpy·
memmove·memset·wipe/va/!/^/early_return/
未知行/近似词 storex·callx·panicx/br·jmp
坏形/return ^x）基线/新 rc 与输出逐字同、
ok wasm 逐字节同。交错 A/B 中位21
si_check -0.5%/反序 -0.1%、si_build +1.4%
（噪声披露，收益在噪声内，调用消除为
结构性收益）。

## 131c emit_segment dst 单算（远端 adfefe15，DM 69795）

每指令 producer_dst + use count 只算一次
（原 producer_dst×2 + uses_of 字符串哈希
至多 3 次：dead 检查/consumer 扫描/br
融合）。探针 23 例逐字同，examples186
哈希不变。累计交错 A/B 中位21 si_build
+0.9%/反序基线慢 1.2% 方向一致、si_check
-0.8%（噪声披露）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
