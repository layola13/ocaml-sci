# RESULT-WASM-UNIT93 — 发射编译速度定价与优化

Muse DM 66239 派 unit93
（ack 66245）。
基线远端 e5a7c977
（unit92 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。

## 93a 定价（远端 2888e227，DM 66284）

新增 tools/wasm_emit_bench.py
（examples 180 全集 +
语料每 8 取 1 共 243，
check=load+verify 对
build-wasm，中位 3 次）
与 SA_PROFILE=1 阶段标记
（env 门控，bin/main.ml、
lib/emit_wasm.ml、
lib/flattener.ml）。

- 进程启动地板 ~15.8ms
  （hello check ≈ 启动；
  24MB 二进制，strip 无效，
  披露未取）。
- 语料样本 build 中位
  17.3ms，emit 中位仅
  0.5ms——典型 demo 编译
  由启动+load 主导。
- examples build 中位
  19.9ms，emit 中位 1.6ms。
- 大 import 文件是热点：
  string_index（15860
  insts）build 372.7ms =
  load 113.5 + verify 36.9
  + emit ~199（code 126.9 /
  returns_owning 23.4 /
  site_count 39.2 /
  indirect 7.7）。
- 963_stringbuf build
  435.7ms 几乎全 load 432，
  其中 check_forbidden
  329ms/49767 行
  （find_word_masked 逐位
  String.sub 分配）。

## 93b load 路径（远端 efe0ce49，DM 66318）

1. check_forbidden 单遍
   无分配扫描（语义：首个
   花括号，其后 if/else/
   while/for 优先，再
   a.b.c 链；引号区作空格）；
   963 阶段 329→36ms。
2. resolve_import 惰性有序
   搜索（原急切：每次 import
   查全部 base + 兄弟目录
   readdir 回退）；
   collect_file 95→49ms。
3. is_import_line /
   materialize_target_native
   首字符快路径。

结果：963 build
435.7→126.8ms（0.29x）；
语料样本 build 总和
4862→4373ms（-10%），
中位 17.3→17.1；
examples check 总和
3765→3588ms。
等价性：examples 180
wasm 哈希优化前后全同
（stash 对拍）；
check_forbidden 陷阱探针
10 例全同；test_wasm 76/76。

## 93c emit 分析（远端 ff651cf9，DM 66328/66329）

fn_phases 定价
（string_index）：expand
42.2 / analyses 44.9 /
whole 14.5 / peephole
14.7ms，code 122ms。
优化：

- infer_reg_prims /
  owning_regs_of /
  escaped_regs_of /
  fallible_regs 不动点
  早退（上限保留，单调集）。
- compute_returns_owning
  dirty-skip（定义序轮次 +
  16 轮上限以 tick 跟踪
  精确保持；insts 缓存）。
- site_count 与
  indirect_types 共享 raw
  reg_prim 缓存。

结果 string_index：
returns_owning 26.0→9.1，
site_count 37.9→19.6，
indirect 7.7→0.8，
code 122.1→84.5ms，
emit 总 ~199→114ms，
build 329.7→249.8ms。
examples build 总和
4494→4334ms。
哈希与 93a 基线全同；
test_wasm 76/76。

## 93d 探索（未取优化）

string_index 剩余热点：
analyses 22.7 / expand
19.7 / peephole 18.1 /
whole 16.7 / site_count
19.6 / returns_owning
9.1ms；load ~74
（flatten emit_lines /
classify_line ~56ms），
verify ~36。计数器
（profile_cnt，env 门控，
随收官提交）：rewrite
passes=10、peephole
bodies=11、peephole
bytes=71332、peephole
once=23。analyses /
expand / peephole 转
unit94（Muse 预派单
66337）。

## 收官

普查复跑 1942/1942 全
pass；test_wasm 76/76；
缺口审计 missing 0
（1347/1347）。发射字节
全程哈希对拍不变。
契约项仍等裁决。
