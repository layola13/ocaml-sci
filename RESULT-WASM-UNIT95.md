# RESULT-WASM-UNIT95 — load flatten 与 verify 编译速度

Muse DM 66466 派 unit95
（ack 66467）。
基线远端 ae7c7868
（unit94 收官），
宿主缺口 0（1347/1347），
普查 1942/1942，
test_wasm 76/76。
契约项 export/import
名缩短与 memory64
仍等裁决，未动。
全程发射字节哈希对拍
不变（examples 180
与 unit94 基线全同）。

## 95a 定价（远端 db672a91，DM 66501）

flatten 子阶段 profile
（env 门控 delta 阶段 +
classify/collect_read/
resolve 累计器）：

- string_index load
  74ms = collect_file 4
  + materialize 1 +
  check_forbidden 9 +
  collect_macros 2 +
  collect_defs 2 +
  emit_lines 56（其中
  classify 50ms /
  15892 行）；verify
  35ms（process ~30 /
  precheck 1，clones=6
  joins=0）。
- 963_stringbuf load
  106ms = collect_file
  30（read 17 / resolve
  2 / 余 ~11）+
  materialize 3 +
  check_forbidden 37 +
  collect_macros 23-28 +
  collect_defs 1 +
  emit 11（classify
  8/8007）；verify 2.3。
- str_utf8 load 30
  （classify 20/7312），
  verify 11。
- 语料基线：examples
  check 总和 3713ms
  中位 18.2；corpus
  every8 check 总和
  4342 中位 16.9
  （963 主导）。

## 95b classify 热路径（远端 b29c0610，DM 66509）

- emit_lines 预计算
  trim(strip_comment)
  传 classify，去双份
  strip+trim。
- starts_word 索引跳
  空白，免 trim 分配
  （尾空白等价语义
  保持）。
- Util.starts_with /
  ends_with / contains
  免 String.sub；
  split_ws 索引版
  （原逐字 list）；
  Util.trim 无需裁剪
  返回原串，flattener
  全量 String.trim 改
  Util.trim；
  strip_comment 无
  '/' 快路径。
- fold_defs 惰性
  Buffer：无替换返回
  原 text，defs 空
  直接恒等。

string_index classify
50→30ms、load
74→51ms；963 load
106→91ms；str_utf8
load 30→20ms。

## 95c load 扫描（远端 16721301，DM 66516）

- check_forbidden 无
  分配重写（索引跳过
  判定 + 尾递归扫描；
  首花括号 > if/else/
  while/for > a.b.c，
  引号区作空格，语义
  逐项对齐；陷阱探针
  if/a.b.c 正确 trap，
  @const 引号内、$ 行、
  注释内不误报）。
- collect_macros /
  collect_defs 首非
  空白字符快路径
  （非 [ / # 行免
  trim）。
- read_file_lines 融合
  split + record；
  collect_file rev
  累加 fold（原
  concat_map 单例）。

963 check_forbidden
33→27ms、collect_
macros 16→13ms、load
91→85ms；string_
index check 9→6ms、
load 51→48ms。

## 95d verify（远端 60a3ba31，DM 66528）

referee rows IntMap →
稠密数组（按函数内
interned reg id 索引；
clone = Array.copy；
join / leak / early-
leak 升序迭代与
IntMap 同序，冲突
首选 id 不变；越界
id 读 None、写扩容）。

- string_index verify
  35→16ms（process
  ~30→~11）。
- str_utf8 verify
  11→5.9ms；regex
  9→4.3ms。
- 963 verify 2.3→
  3.8ms（小函数多
  clone/join，数组
  copy/全扫略贵，
  披露）。
- test_sci 513 passed
  / 9 failed（环境类
  quic/tls 既有失败
  口径）。

## 收官

bench 复跑：examples
check 总和 3713→
3275ms（-12%）、
build 4100→3787；
corpus-every8 check
4342→4116、build
4424→4218；
string_index build
233→178ms、check
148→85ms；963 build
128→108ms。
普查复跑 1942/1942
全 pass；test_wasm
76/76；缺口审计
missing 0
（1347/1347）。
剩余热点：classify
~30、check_forbidden
27（963）、collect_
file read 16（963）、
verify process ~11、
emit code ~68
（whole 试发射 ~14 /
owning-collect / uses /
site_count ~19）。
契约项仍等裁决。
