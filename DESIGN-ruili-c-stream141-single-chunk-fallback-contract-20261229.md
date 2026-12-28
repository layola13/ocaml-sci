# DESIGN ruili-c 段141 单 chunk 回退契约（2026-12-29）

依据 muse relay 104752：「段140入账。段141自选
清单最后一项单chunk回退，真实现带测试推后报号，
流式默认等裁定不自切。」接口待裁清单（RESULT
段140 末尾）剩余 1 项 = 单 chunk 回退。基线
047faa3，suite2698/0/0 分段，478 mismatch0 有效
match347/timeout8，hello md5
c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log179。

## probe 现读

判定散三处、无单一真相源：入口
emit_c_stream131_dir 以 List.length names > 1
决定 link_order stem 校验（段139）与
inits/segments 抽取校验（段140），staged 体以
= 1 委托 emit_c_stream130_dir。names =
stream130_chunk_names：顶层非目录 .sa 文件，
manifest.json 列名定序（单 chunk 无序可定）。
回退产物即段130 形：<stem>.c（emit_c_files_opt，
stream130_active+foreign 语义，cap256 分片时
另加 <stem>_tu_NNNN.c/<stem>_tu_hNNNN.h/
<stem>_tu_manifest.json）+ stream130_manifest
.json，返回值 = 该 manifest 文本。无 carrier、
无 hook 改名（sa_reg_init 原名）、无 dispatcher、
无公共头、无 link_order、无 131 manifest。
130 manifest 内联拼装两处 Printf 模板，chunk 名
原样加引号未转义；emit_c_files_opt 的 tu
manifest 同样原样拼 out_name/prefix/文件名。
bin/main.ml、lib/compile.ml 不涉（env 分发
段132 已定版）。

## probe 实测（段140头二进制，131=1，66 形+5 核）

合法恒：main const/runtime 单独/空 chunk/无
const main/const only 均只产 <stem>.c +
stream130_manifest.json，segment130/chunks1，
stdout = manifest 文件字节，hook 为原名
sa_reg_init（const 时）或无 hook（空/无 const），
无 carrier/local banner。字段 7 顶层
segment/relay/chunks/src_bytes/insts/c_bytes/
vm_hwm_kb + chunk_list 每项 5 字段
chunk/src_bytes/insts/c_files/c_bytes，单行
JSON 尾换行；c_bytes = 全部 emit_c_files_opt
产物字节（含 tu manifest）不含 130 manifest，
c_files = 该文件数，vm_hwm 唯一抖动。分片
边界：250/256 worker 单文件，257 起 2 shard
（c_files6）；300 worker+main 时 worker 非 root
被剪仍单文件 cc 运行 rc0。特殊 stem
runtime/Runtime/a-b/a_b/sa_reg_init__foo/
stream130_manifest/stream131_manifest/
sa_stream131_common/stream131_link_order/
main_tu_0000/9lives/空格/café 均照常单文件，
产物名与 manifest 名不撞。manifest.json
合法/未知/畸形（非数组、重复、尾逗号）/垃圾/
BOM/为目录/列他 chunk 全部不读两表、产物与
无 manifest 逐字节同（vm_hwm 除外）——段139/
140 pin 已定版的忽略形，本段定版登记不改：
无 link_order/匹配产物可被畸形表损坏。
换行/CR stem 单 chunk 照常（无 link 文件可
裂行，段139 pin 定版）。子目录 sub.sa 与
.SA 文件忽略仍单 chunk（段133 顶层口径）；
空 stem .sa 响亮拒绝无产物、零 chunk 响亮；
源 cap 响亮（per chunk 不抬）；产品名目录
占位/坏 chunk 时旧产物原样保留（段133
staging 原子性覆盖回退）；陈旧 131 产物不删
不改；dir=out_dir 照常；out 父缺失/out 为
文件响亮。等价：单 chunk main.c 与 130 直入
逐字节同、与默认 build-c 同源文件逐字节同
（无 foreign 时）；foreign 声明形不同——回退
发外部声明 sa_rt_add 无 weak stub，默认发
stub（段130 语义，契约登记）。shrink/
constpool 开关照常透传；SA_EMIT_C_SINGLE_TU=1
与 SA_EMIT_C_TU_FUNCS 经 emit_c_files_opt 在
单 chunk 生效（TU_FUNCS=1 时 10 worker 分
10 shard），多 chunk staged 硬 cap256 不读
二者——回退继承文件集 API 环境面，登记定版。
双 env 同开 131 胜（段132）单 chunk 仍 130
形；默认目录响亮无产物。cc 链接运行 rc0
17 形（ok/空 stdout 如样本）。

缺陷（本契约内修，均 rc0 静默发出损坏
manifest）：(1) stream130 manifest chunk 名
未转义——tab/引号/换行/CR/控制字符 stem
JSON 解析损坏，反斜杠 stem 解析成退格值
被改（段138/139 登记残差）。(2) 单 chunk
分片时 tu manifest 同病——runtime/shard
file/header/compile_files 原样拼，引号/
换行 stem 解析损坏、反斜杠值被改。此为
emit_c_files_opt 共用模板，默认多 TU 同
模板；合法名转义后逐字节不变，仅此前
损坏形变可解析保真。登记不改：引号 stem
分片 shard include 损坏、数字首 stem
shard guard（段128 邻面）；畸形两表/换行
stem 单 chunk 忽略与照常（上）；130 直入
入口原子性/空 stem（非回退入口，段133
只定 131 入口）。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml：stream131_single_
chunk 谓词（恰 1 个顶层 chunk）+ 契约注释
写全（判定/委托段130/产物集/无 carrier-
hook 改名-dispatcher-公共头-link_order-131
manifest/130 manifest 字段与账目/两表与
link stem 不校验的理由/foreign 与默认差异/
分片与 TU 环境面/原子性继承段133/空 stem
与零 chunk 在入口响亮）；入口两处 >1 与
staged =1 改走谓词。stream130 manifest
单一真相源：stream130_manifest_name +
stream130_manifest_fields（7 名序）+
stream130_manifest_chunk_fields（5 名序）+
stream130_manifest_text /
stream130_manifest_chunk_text，chunk 名经
JSON 转义。转义函数上移为共用单一真相源
stream_json_escape（emit_c_files_opt 之前），
stream131_json_escape 保留为别名（段138
API 不变），tu manifest 的 runtime/shard/
header/compile_files 改走转义。段131/133/
137 总注释待裁清单删单 chunk 回退一项
（清单归零），段130 头注释 manifest 字段
一项改注段141 定版。合法形逐字节不变；
仅此前 manifest 损坏/值被改形变可解析
保真。不切流式默认；held 与 SAB、47
类型差不碰；不合并 ruili-c。

## pin / 验证计划

新增 stream141 pin：single_fallback_shape
（谓词定值+字段表/文本定值+合法产物集/
原名 hook/账目）；single_fallback_
equivalence（131 单 = 130 直入逐字节、
= 默认 emit 字节、foreign 外部声明无
stub）；single_fallback_manifest_escape
（引号/反斜杠/tab/换行 stem 130 manifest
转义保真+大引号 stem tu manifest 转义）；
single_fallback_ignored_lists（畸形表/
换行 stem/runtime stem/空 chunk/子目录
.sa/manifest 为目录照常）；single_
fallback_atomicity（产品目录占位/坏
chunk 旧产物不动、空 stem 响亮无产物、
默认无）。单跑 pin 先绿；probe 66 形复测
产物 md5 与改前比对（vm_hwm 除外；转义形
预期 manifest 变可解析，其余 diffs0）；
suite 分段+478 mismatch 复核；hello 默认
md5 同段140 c522e7de0392ba0f47aab8e55550
d8fc。
