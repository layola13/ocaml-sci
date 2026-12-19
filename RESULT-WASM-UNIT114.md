# RESULT-WASM-UNIT114 — 寄存器名 intern

Muse DM 68394 派 unit114（ack 68395）。基线远端
9500b71a（unit113 收官，examples186 705,535B
聚合 sha256 d9d811a37bc04a0f），普查 1942/1942，
test_wasm 76/76，缺口 0。read_split span 与
契约项 export/import 名缩短、memory64 仍等
裁决，未动。ococ 未动。

## 114a 定价（远端 6bd76a00，DM 68401）

新增 tools/wasm_pricing114.py。si_build plain
墙中位21 115.5ms；profile code 46.7、
analyses 15.5（owning 6.8、seg 2.7、collect
2.5、defscan 2.0、prims 1.3）、owning_scan
sub2 9.0（30 次 owning 调用，含
returns_owning 4.9 + site_count 8.1 阶段）、
uses 1.4、fallible 0.7、whole 14.1、
peephole 9.6。寄存器名原为多张字符串键表
（prims/collect/owning/escaped/fresh/
defscan/uses + fctx local/prim/status/
owning/fresh/fallible/defined），每出现处
逐表字符串哈希。

## 114b 分析表 id 数组（远端 ce17d3a6，DM 68421）

每函数 intern（名→int id），缓存跨
returns_owning/site_count/rewrite_copies/
emit_function；intern_ensure 直扫登记全部
寄存器名（collect_regs 同位置，无顺序表
分配）。分析表改 id 数组：infer_reg_prims
option 数组、owning/escaped/fresh/
owning_fresh bool 数组、use_counts int
数组、rewrite released 数组。owning 候选
迭代序改 intern 序（原哈希序）；owning 集
为最小不动点，16 趟上限绑定时序可影响
结果，同 unit106b caveat，哈希+普查验证
无字节变化。未登记名 id_of 响亮报错，
不静默丢弃。

## 114c fctx 表数组化（远端 2ee60514，DM 68428）

local_index/status_index int 数组（-1
缺省）、fallible/owning/fresh/defined
bool 数组，访问经 local_of/status_of/
reg_mem；未知寄存器仍原报错文案，status
缺失仍 raise Not_found。helper_ctx 同步。

## 114d fallible/collect ids（远端 4b4a3a27，DM 68439）

fallible 直建 bool 数组（rewrite_store_load
同步）；collect_reg_ids（seen bool 数组，
顺序同 collect_regs，ids 复用，__dvi
extras 才 intern_add，status 经 ids）。

## 交错 A/B（基线 456eea4 worktree vs 新）

si_build plain 墙中位31 120.4→113.3ms
（-7.1，约 -5.9%）。profile 中位21：
code 46.5→42.2、analyses 15.6→10.3、
owning 6.9→4.1、whole 14.1→11.2、
site_count 8.2→7.2。代价披露：
returns_owning 4.7→6.5（intern 建表扫描）、
uses 1.4→2.8（大 intern 表哈希）、
rewrite_copies 3.1→3.9；peephole +1.2 为
未触代码漂移。seg 2.9→0.7 与 fresh
0.1→0.6 等小项含归因漂移，不单列主张。

## 收官验证

examples186 发射 705,535B，聚合 sha256
d9d811a37bc04a0f 与基线同，0 diff。
dump-ir 探针 string_index/hello 基线 vs 新
stdout/stderr/rc 逐字同；未知寄存器报错
文案/rc 逐字同。test_wasm 76/76，缺口
审计 missing 0（1347/1347）。普查复跑
1942/1942 全 pass。read_split span 与契约
项 export/import 名缩短、memory64 仍等
裁决，未动。
