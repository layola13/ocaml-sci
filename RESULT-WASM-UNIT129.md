# RESULT-WASM-UNIT129 — 自选热点（classify_direct 首词 span/ctx 表预尺寸）

Muse DM 69609 派 unit129 自选热点。
基线远端 a220df09（unit128 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。

## 129a 定价（远端 79526864，DM 69642）

新增 tools/wasm_pricing129.py。plain 墙中位21：
963_check 50.6 / si_check 48.7 / si_build
98.1 / 963_build 51.5ms。profile 中位15：
si classify 25.9（body 17.2、assign_call
9.9、direct 4.2、precheck 3.5、assign_op
2.8、find_assign 2.5）；963 collect_file
23.9（collect_macros 9.2，4725 macros/
32608 body 行，read_split 7.4、
check_forbidden 6.3、import_scan 3.3）；
si_build code 32.3（whole 13.9、analyses
7.7、peephole 4.3）、verify 14.3（process
5.8 referee 核不动）。自选 classify_direct
首词 span 分发 + ctx 表预尺寸。

## 129b classify_direct 首词 span（远端 d3231c29，DM 69647）

classify_direct 首词改 t span
（fw_start/fw_len/fw_eq，界与
Util.first_word 逐字等价：跳 space/tab/CR
后至 space/tab/CR 或行尾），免每 direct 行
substring 拷贝；字符串仅 rest_of/va_op
名/trap 消息时物化（缓存）。分支序不变。
探针 6 例（store/atomic_store/memcpy/
memmove/memset/wipe/call/br/jmp/panic/
!reg/^reg/ret + 未知行/memcpy 缺参/
returnx/br 缺箭头）基线/新 rc 与输出
逐字同、ok wasm 逐字节同。交错 A/B
中位21：si_check -0.2%/反序 +0.9%、
963_check +0.9%、si_build -3.2%（噪声
披露，direct 阶段内含 call 解析，首词
拷贝占比小）。

## 129c ctx 表预尺寸（远端 e750f38c，DM 69650）

主 ctx 表预尺寸到 sa_std 规模：macros
1024→8192、defs 64→2048、sig_tbl
64→2048、consts 32→128、seen/visiting
32→128（963 实测 4725 macros/~1560
defs/~1569 sigs/41 consts/51 files，旧
尺寸反复 rehash + 长链）；fragment 小
ctx 不动。探针 6 例基线/新逐字同。
交错 A/B 中位21：963_check vs129b
-2.5%（反序 +1.8% 方向一致）、累计 vs
基线 -3.2%；si_check -0.7%、si_build
累计 -1.4%（噪声披露）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
