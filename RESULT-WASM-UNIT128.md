# RESULT-WASM-UNIT128 — 自选热点（const 首字符门/build_one ident 快路径/first_word span 分发）

Muse DM 69553 派 unit128 自选热点。
基线远端 acc77586（unit127 收官，examples186
705,535B 聚合 sha256 d9d811a37bc04a0f），普查
1942/1942，test_wasm 76/76，缺口 0。契约项
export/import 名缩短、memory64 仍等裁决，未动。
ococ 未动。不登 24 机器，本地做。
dune/ocaml 中途消失，apt 缓存 deb 恢复
3.14.0/4.14.1。

## 128a 定价（远端 70f9087b，DM 69570）

新增 tools/wasm_pricing128.py。plain 墙中位21：
963_check 51.2 / si_check 50.3 / si_build
97.2 / 963_build 50.5ms。profile 中位15：
si classify 23.7（body 15.0、assign_call
11.0、assign_op 2.6）；963 collect_file 23.9
（collect_macros 9.4、read_split 7.4、
check_forbidden 6.2、import_scan 3.4）；
si_build code 33.4（analyses 11.6、whole
10.6、peephole 4.3）、verify 14.1（process
5.7 referee 核不动）。自选 assign_call
操作数路径 + classify first_word 免拷贝分发。

## 128b const 首字符门 + build_one ident（远端 3414526c，DM 69578）

ctx.const_first 布尔表，@const 注册置位；
parse_value ident/amp、build_one、
call_indirect callee、borrow 源共 6 处
Hashtbl.mem 改 const_mem，首字符未启任何
const 名时免字符串哈希。build_one ident
rest 对所有 cap 与 parse_value ident 分支
等价（rest 预 trim），免调用/trim/amp
扫描。探针（&MSG/MSG/&NUM/&x/x/0 实参、
^MSG/*MSG 能力错误）基线/新 rc 与错误
逐字同、wasm 逐字节同。交错 A/B 中位21：
si_check -1.3%、反序基线快 3.8%（噪声
披露）、si_build -1.3%。

## 128c first_word span 分发（远端 949c164a，DM 69592）

classify_assignment 首词改 rhs span
（fw_len/fw_eq/fw_starts），免每赋值行
substring 拷贝；字符串仅 op 分发/trap
消息时物化（缓存）。特殊关键字与 58 个
op 名不交叠、op 名最长 12，特殊形/超长/
非 ident 首字跳 op 哈希。探针（op/call/
alloc/load/take/atomic_load/atomic_rmw/
cmpxchg/ptr_add/rdtsc/stack/arena/&MSG/
plain/字面量 + 多目标 add、ctsel 缺参、
atomic_rmw_bogus、neg 无参）基线/新 rc
与错误逐字同、ok wasm 逐字节同。交错
A/B 中位21 累计 vs 基线：si_check
-1.4%、反序基线快 2.6%、963_check
+0.4%（噪声披露）。

## 收官验证

examples186 发射 705,535B 聚合 sha256
d9d811a37bc04a0f 全程不变。test_wasm
76/76。缺口 missing 0（1347/1347）。
普查复跑 1942/1942（rc=0）。契约项
export/import 名缩短与 memory64 未动，
等裁决。
