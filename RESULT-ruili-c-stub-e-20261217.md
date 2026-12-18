# RESULT ruili-c E 类句柄树面盘点 (2026-12-17)

基线：`ruili-c` 头 `22ddaba4b488b54d9181c61ecdeb01b2d1dd4246`
（已推送远程），本机 `~/workspace/ocaml-sci`，工作树干净，
未连 25027，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace。
全量基线 578 passed; 0 failed（tls mtls 预存 flaky）。
本段只盘点 + 探针钉现状，不扩面；扩面分段报 muse 裁定。
A/B 类已扩面完工，C 类 muse 裁定不镜像，D 类切分待裁定。

提交链：checkpoint `097ffb4`（6 族探针入 test_sci）→ 本 RESULT。

E 类 33 名出处：stub-pure 段分类表
（`~/workspace/ocaml-sci-tmp/stubfreq/categories.json`），
dyn88 口径 prog 和 36、calls 49 与登记一致。六族：
json 4、toml 9、yaml 7、regex 5、multipart 4、ts 4。
单名最高 json_parse 1 prog/6 calls、toml_get_i64 1/4、
ts_parser_set_language 2/4；价值不在热度，在句柄表
形态与整族耦合——E 名全是族面子集，单扩 E 名则句柄
无读数/free 口（同 D 类结论），扩面必须整族。

## 句柄表形态（两计数器 + ts 自有）

解释器句柄分配只有两个共享计数器（interp.ml create）：

- `fs_next` 初值 1000000：json 五表（nodes/buffers/
  writers/streams/scanners）、regex 五表（regexes/
  matches/lists/splits/buffers）、D 类 probe_buffers、
  bytes_buffers 及 fs/net/tls/ssh 等 F 类表共用。
  单调递增、永不复用，句柄值跨表全局唯一；各表独立
  Hashtbl，跨族/跨表读数查表未命中（返 0/null/2，
  随名而异），无 fam 标签（probe_buffers 是唯一带
  fam 的表）。
- `next_handle` 初值 100000：toml_docs、yaml_docs、
  mp 三表（parsed/builders/buffers）、cookie/jar 等
  共用，同上唯一性与未命中口径。
- `next_fmt` 初值 1：仅 fmt_buffers（既有 core 三名）。
- ts 不在解释器表内：lib/ts_stubs.c 自有注册表
  （parser/tree/node/query/cursor 五表），共享计数器
  初值 1、永不复用，句柄按类型校验（错类型
  ERR_HANDLE 2）。

所有权口径六族一致：句柄是普通 u64 值，无 referee
跟踪；free 命中返 0、未命中/double-free 返 2
（ts free 同 2，无库时亦 2，手工核实）；不 free 则
表项常驻。字符串读数多走 intern_text（同文本同指针、
free 后存活），C 拷贝指针分叉同 fmt/D 残差类；
toml/yaml get_string 亦 intern，multipart part_name/
filename 是 cap 拷贝（mp_write_out：先写 out_len，
cap 不足返 9 且不写，out null 时只写 len 返 0）。

C 镜像的计数器后果：若各族 core 各自计数器同基数，
同程序 json 与 regex 首句柄同为 1000000（解释器
1000000/1000001），跨族误用在 C 可能命中错表、
解释器必未命中——可观测分叉。须共用计数器 helper：
fs_next 族（json/regex + D 类 probe 表）一个、
next_handle 族（toml/yaml/multipart）一个，基数照抄
1000000/100000，append-only 不复用。不能复用 sa_fmt
表（基数 1，D 段已登记四处分叉）。但 stub 的 F 类
生产者不分配句柄，交错调用时 C 序列仍与解释器跳号
不一致，登记为可观测残差（同 D 段 fs_next 跳号）。
partial override 分裂面同 core-link 段（runtime 只
覆盖生产者或只覆盖读数，句柄语义分裂，无链接期强制）。

## 逐族清单

### json（E 4 名，整族 55+ 名）

E 名：sa_json_parse（1/6）、sa_json_stream_new（1/1）、
sa_json_stream_next（1/3）、sa_json_stream_get_slice_len
（1/1）。手工核实：parse `{"a":1}` 句柄 1000000，
坏文档返 0；stream_new 1000001，next kind 序列
`[`=2、字符串=9（slice_len=2，解码后文本），无效
句柄 next 返 4294967295、slice_len 返 0。
语义要点：jval 树 kind 0 null/1 bool/2 i64/3 f64/
5 string/6 array/7 object（4 缺号）；数字 i64/f64
分型、重复键 assoc 首现（D 段 packed 已登记）；
stream 是单文本 token 扫描（kind 0-15，逗号冒号
作分隔跳过，EOF kind 15，错误 4294967295），
scanner 邻名是增量 feed 版（partial 返 9）。
整族含 object/array get/set/push、writer、buffer
三名、free（命中 0/未命中 2）。镜像成本：解析器
interp 约 227 行、stringify/escape 约 150 行、scan
token 约 160 行、dispatch 约 700 行；C 整族估
1500–2200 行。只扩 E 4 名约 700–900 行但 node
句柄无任何读数口，无意义。注：D 类 packed_settings
依赖同一 json_parse_document，json 段先行则 packed
段成本降为校验/打包逻辑本身。

### toml（E 9 名，整族 29 名）

E 名：parse（2/2）、new、kind、get_i64（1/4）、
get_string、set_i64/f64/bool/string（余 1/1）。
手工核实：parse 句柄 100000，kind a=2，get_i64=42，
get_string len=2，new=100001，set_* 全 r=0，
坏 doc r=2，缺路径 kind r=3。
语义要点：tval kind 1 string/2 int/3 float/4 bool/
5 datetime 原文/6 array/7 table，插入序保留，
created_as 区分 implicit/dotted/header/inline，
重复键与表重定义硬错误（last_error 文本面）；
路径点分段、数组显式数字段，set 建中间表替换、
push 追加。读数 out 槽先清零再查表（坏 doc 时
out 已清零，r=2；缺路径 r=3；类型不符 r=1）。
镜像成本：解析+写侧 interp 约 1220 行、dispatch
约 430 行；C 整族估 1800–2500 行。

### yaml（E 7 名，整族 31 名）

E 名：parse、new、get_string、set_i64/f64/bool/
string（全 1/1）。手工核实：parse 句柄 100000，
get_string len=2，类型不符（a 为 int 时 get_string）
r=1，new=100001，set_* 全 r=0，坏 doc r=2。
语义要点：与 toml 共用 tval/toml_doc 结构但 kind
编号不同（1 null/2 bool/3 int/4 float/5 string/
6 array/7 table），两表独立、计数器共用，跨读
未命中 r=2；多文档流（parse_at/count_documents
邻名）、锚点/别名、plain 标量类型解析（null/bool/
int 多进制/float 特殊值）、last_error 文本面。
镜像成本六族最高：解析器 interp 约 1580 行、写侧
约 420 行、dispatch 约 400 行；C 整族估
2500–3500 行。建议排 toml 之后，tval/路径/set
机器可共用 C helper（kind 编号与标量解析分开）。

### regex（E 5 名，整族 22 名）

E 名：compile、match、group_count、group_len、
group_start（全 1/1）。手工核实：compile
`a(b+)c` flags=1 句柄 1000000，坏模式返 0，
group_count=2（含整组），match `xabbc` 句柄
1000001，group1 len=2 start=2，越界组 len=0，
坏 doc group_count=0。
语义要点：自研引擎（AST→指令 VM，backref、
\b/\B/\<\>、字符类），flags bit0=ERE（0=BRE，
手工核实 flags=0 时 `a(b+)c` 编译失败返 0）、
bit1=icase、bit2=newline；模式在首个 NUL 截断，
文本含 NUL 时 match 返 0（无匹配同码）；match
句柄自带文本拷贝，group 读数越界/未参与返 0。
整族含 match_all/list、replace、split、buffer
三名、各 free。镜像成本：引擎 interp 约 625 行、
dispatch 约 250 行；C 整族估 900–1300 行。
不可直连 POSIX regcomp（BRE/ERE/backref 语义与
错误面逐项不同，逐字镜像须自研）。

### multipart（E 4 名，整族 18 名）

E 名：parse（1/2）、count、part_name、part_filename
（余 1/1）。手工核实：parse r=0 句柄 100000
（out 槽先清零，坏 boundary/坏体 r=1），count=1，
part_name len=1 首字节 'f'，filename len=5，
越界 idx r=3，坏 doc count=0。
语义要点：boundary 从 content-type 提取（或裸
boundary 文本），长度 1–200；体解析要求 CRLF
分隔、每 part 必有 content-disposition name，
filename/content-type 可缺（缺时读数返 100 且
out_len 清零）；part_body 是 intern 指针读数。
整族含 builder（boundary 含 pid+计数器，格式
`----sa-std-multipart-<pid>-<n>`，非确定性只钉
格式/回环）、buffer 三名、free。镜像成本最低：
helper interp 约 150 行、dispatch 约 200 行；
C 整族估 400–600 行。

### ts（E 4 名，整族 34 名）——环境面，非纯镜像

E 名：parser_new（2/2）、parser_set_language（2/4）、
query_cursor_new、query_new（余 1/1）。手工核实
（本机无 libtree-sitter）：parser_new/cursor_new/
query_new 全 r=8（ERR_UNSUPPORTED）且 out 槽先
清零，set_language r=8，available=0，
parser_free(77)=2。
语义要点：解释器经 lib/ts_stubs.c（1239 行）
dlopen libtree-sitter + grammar .so
（$SA_TREE_SITTER_DIR/loader 路径，ABI 13–15，
33 符号 all-or-nothing），有库时句柄自 1 起、
状态码 0/1/2/3/5/6/8/9。C core 镜像等于把
dlopen 逻辑搬进生成 C（估 900–1100 行 + 链接
-ldl + 运行时 grammar 文件依赖），且可用性随
部署环境变——与 C 类能力探针同维：镜像
unsupported-only（恒返 8）在有库机器上与解释器
分叉，镜像真 dlopen 则生成 C 不再自包含。
建议单独裁定，不与上五族同批；既定路线是
runtime 强符号覆盖。

## 哨兵碰撞风险

- u64 句柄/计数生产者（json parse/stream_new、
  toml/yaml parse/new、regex compile/match、
  multipart count、group_count/len/start、
  slice_len）：哨兵 0 与解释器失败码全碰撞
  （parse 失败 0、compile 失败 0、match 无匹配 0、
  count 空/坏 doc 0、group 未参与 0）。查返回值
  的程序静默走失败路径（非静默算错），不查的
  程序拿 0 句柄继续读，读数同为 0/null 级联
  静默。resweep 登记 stub_surface 13 例段错误
  含 yaml/regex/toml/multipart——多为读数指针
  null 解引用，诊断响亮在先。
- i32 状态（toml/yaml kind/get/set、multipart
  parse/part_*、ts 四名）：解释器码集
  {0,1,2,3,8,9,100}，哨兵 -1 不碰撞，查 r 即知
  失败。风险在 out 槽不动（解释器先清零，stub
  保留预置/陈旧句柄或长度）：忽略 r 时陈旧
  句柄可读到旧文档/旧文本。
- u32 stream_next：哨兵 0 与 kind 0（`{`）碰撞，
  程序误读为对象开始；解释器错误码 4294967295
  与哨兵可区分但 stub 不发。
- ts 哨兵 -1 与状态码集不碰撞，但与本机解释器
  8（unsupported）也不同：C 程序无法区分「无库」
  与「未实现」，能力宣称面见上。

## 探针（钉现状，非扩面）

新增 6 例 emit_c 探针 stub_e_json/toml/yaml/regex/
multipart/ts，覆盖 E 类 33 名，解释器值手工 sa run
逐项核实（见逐族清单），生成 C 全 weak stub：
u64/u32 返 0，i32 返 -1 且 out 槽不动（预置 77，
和数 147/72/151/227 钉死）。

## 读数

全量 **584 passed; 0 failed; 0 skipped**（578 基线
+ 6 新探针全 ok，tls mtls 本轮通过），无新失败名。
本段无实现改动，探针即钉现状。

## 扩面分段建议（报 muse 裁定）

1. **整族一段，不单扩 E 名**：六族邻名面
   json 55+/toml 29/yaml 31/regex 22/multipart 18/
   ts 34，E 名只是语料调到子集；只扩 E 名句柄
   无读数/free 口，族面残缺（同 D 段结论）。
2. **句柄表共用计数器、新建表**：fs_next helper
   （1000000 起，json/regex/D-probe 共用）与
   next_handle helper（100000 起，toml/yaml/
   multipart 共用）先行一段或随首族落地；各族
   独立表（查表未命中即跨族拒绝），不复用
   sa_fmt 表。toml/yaml 共用 tval C 结构与路径
   机器，kind 编号/标量解析分开。
3. **排序**：multipart（400–600 行，最小）→
   regex（900–1300）→ json（1500–2200，顺带
   解 D 类 packed 的解析依赖）→ toml
   （1800–2500）→ yaml（2500–3500，复用 toml
   机器）；合计 5 段约 7100–10100 行 C。
   每段差分探针须含句柄值序列（首句柄基数、
   交错分配跳号）、跨族误用未命中、double-free
   返 2、out 槽清零序。
4. **ts 单独裁定**：dlopen 真镜像（生成 C 带
   -ldl 与 grammar 运行时依赖）/ unsupported-only
   镜像（有库机器分叉）/ 不镜像走 runtime 强
   符号覆盖，三选一请 muse 明示；本段建议
   不镜像（同 C 类口径）。

## 残差

- E 类扩面未做，整族口径、排序与 ts 路线待
  muse 裁定；D 类切分（probe 表与 fs_next
  helper 同段与否）与 json 段先后相关，一并待裁。
- 句柄跳号序列在 stub F 类生产者交错时不可
  复现，登记可观测残差；intern 指针 identity
  分叉同 fmt/D 类。
- weak stub 哨兵、abort-vs-sentinel、AGENTS.md
  deferred、emit_asm 分叉等前段残差未变。

代推请求：请主会话推送分支 `ruili-c` 本头并
ls-remote 回读（本段未自行推送）。
