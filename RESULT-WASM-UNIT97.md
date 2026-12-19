# RESULT-WASM-UNIT97 — load 编译速度

Muse DM 66721 派 unit97
（ack 66744）。
基线远端 57c80299
（unit96 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。
全程发射字节哈希对拍
不变（examples 180
与 unit96 基线全同）。

## 97a 定价（远端 7f5251bb，DM 66756）

新增 profile 累加器
（read io/split、
import_scan、files/
bytes）+ 精度
%.3f→%.4f +
tools/wasm_load_
pricing.py（423 输入，
每输入 3 次中位聚合；
单跑噪声曾把 toml_
write collect 测成
14ms，实测 0.4ms）。

load 聚合 550ms =
emit 256（classify
223）+ collect_file
167（read_io 65 /
read_split 28 /
import_scan 10 /
resolve 7 / 余 ~57）
+ check_forbidden 78
+ collect_macros 36
+ materialize 10
+ collect_defs 3。
963 load 92.9
（collect 37.6 /
forbidden 25.7 /
macros 15.4 /
classify 4.7，真实
规模 49794 行 /
51 文件 / 2.18MB）；
string_index load
49.5（classify 30.2）。
startup 地板
14.6ms/进程另计。

## 97b classify（远端 44909cd9，DM 66777）

- Util.first_word 索引
  扫描，classify_
  assignment/direct
  免全行 split_ws。
- parse_value 的
  [v as ty]/[v to ty]
  cast 检查索引扫描，
  免每操作数 split_ws。
- lhs 单名快路径。
- 另含 fold/find_
  assign/classify_body
  profile 累加器
  （string_index
  classify 内 body
  ~20 / fold ~1 /
  find ~4ms）。

交错 A/B 墙钟 check
中位：string_index
81.8→77.5ms，
str_utf8 40.1→39.1，
regex/string_to 持平。

## 97c load 扫描（远端 2132ee2c，DM 66787）

- check_forbidden 融合
  strip_comment：双
  引号状态保历史 esc
  语义（strip 的 esc
  在引号外、scan 的
  esc 在引号内，两者
  曾分叉，逐项保留）；
  brace 找到即早退
  （优先级最高）。
  陷阱探针 9 例
  （brace/kw/chain/
  注释/字符串/$/
  引号外 esc/除法/
  chain+注释）新旧同。
- normalize_path 已
  规范绝对路径快路径
  （resolve 输出被
  collect 二次规范化）。
- env_list 按值缓存、
  cwd 缓存。

交错 A/B（对 97 前）：
963 check 106.0→
104.6ms，string_
index 80.9→77.8。

## 97d collect/read（远端 58ed88f9，DM 66800）

read_file_lines 改
Unix 直读
（open+fstat+read
循环，Util.read_
path_capped，同 cap
与错误口径）。
微基准 warm
34→25ms/2400 文件。

startup 定价披露：
14.6ms/进程为 24MB
二进制 page-in +
frametable data
（8.6MB）界；
release profile 与
strip 均无收益，
不追。

交错 A/B（对 97 前）：
963 108.3→107.5，
string_index
80.6→78.0，hello
持平。test_wasm
76/76，缺口审计
missing 0
（1347/1347）。

## 收官

普查复跑 1942/1942
全 pass（见下）。
剩余热点：classify
body 本体、963 类
大 import 的 collect
（read/resolve/stat
探针）、peephole
decode、startup
地板。契约项仍等
裁决。
