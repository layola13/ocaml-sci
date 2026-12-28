# DESIGN ruili-c 段138 manifest131 字段集契约（2026-12-29）

依据 muse relay 104601：「段137入账。立即自选
清单下一项开段138真实现带测试推后报号,流式
默认不自切。」接口待裁清单（RESULT 段137
末尾）剩余 4 项第一项 = manifest131 字段集。
基线 48040f0，suite2683/0/0 分段，478
mismatch0 有效 match348/timeout7，hello md5
c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log176。

## probe 现读

多 chunk manifest 只一处内联拼装：staged 体
尾部 Printf.sprintf 模板 + chunk_json 逐
chunk 模板 + stream131_json_list（字符串
原样加引号、无转义），写
stream131_manifest.json，返回值即该文本
（bin 原样打 stdout，probe 实证 stdout =
文件字节）。无字段表、无契约注释；
bin/main.ml、lib/compile.ml 不涉。字段序
（20 顶层）：segment=131、relay=103535、
chunks、carrier、src_bytes、insts、c_bytes、
header_bytes、union_defs、union_bytes、
deduped_pieces、conflicts、inits、
inits_match、segments、segments_match、
hooks、link_order、vm_hwm_kb、chunk_list。
chunk_list 每项 7 字段：chunk、src_bytes、
insts、c_files、c_bytes、local_bytes、
union_new_defs。单行 JSON、无空格、尾
换行；segment/relay/chunks/src/insts/
c_bytes/header_bytes/union_*/deduped/
vm_hwm 及 chunk 数值字段为整数，
carrier/chunk 为字符串，conflicts/inits/
segments/hooks/link_order 为字符串数组，
inits_match/segments_match 为布尔，
chunk_list 为对象数组。无可选字段：空集
hooks=[]、无输入清单 inits/segments=[]
match=false、conflicts=[] 均照发。
值来源：chunks=chunk 数；carrier 段135
规则 stem；src/insts 总量 = chunk_list
同名字段和（chunk 序 = chunk_list 序，
非 segment/link 序，manifest chunks 列
main 在前时 chunk_list 亦 main 在前、
carrier 仍 runtime）；c_bytes = 全部产物
字节和，不含 manifest 自身与
link_order.txt；header_bytes = 公共头
文件字节；union_defs = union piece 数
= chunk union_new_defs 和，union_bytes =
carrier 文件内 union 段字节；
deduped_pieces = header/union 去重 +
conflict 跳过计数；conflicts = 同名异文
union 名首现序（正常形为空）；inits/
segments 输入清单原样登记（含重复/未知，
match 布尔另记，段137 顺序规则）；
hooks = dispatcher 调用序（段137）；
link_order = link_order.txt 行表（文件
本身下段待裁）；vm_hwm_kb = 进程
/proc VmHWM（读不到为 0），唯一抖动
字段，同二进制重跑实证仅它变
（30048 -> 30044，其余逐字节同）。
chunk 字段：chunk=文件名，src_bytes=
源文件字节，insts=指令数，c_files=
1+shard 数（空 chunk 为 1，300 函数
chunk 分 2 shard 为 3），c_bytes=
shard 头+体字节，非 carrier 再加本
chunk 文件字节，carrier 的 c_bytes
不含 carrier 文件本身（空 carrier 为
0）——故 chunk c_bytes 和 + header_bytes
+ carrier 文件字节 = 顶层 c_bytes，
不对称现状 pin 不改账；local_bytes =
本 chunk local piece 渲染字节（不含
banner/include），union_new_defs = 本
chunk 新增 union piece 数（首个有
registry 的 chunk 占大头、后续多为 0，
carrier 翻转时随 chunk 序走）。

## probe 实测（段137头二进制，131=1，31 形）

合法形 manifest 均可 JSON 解析、字段序/
类型恒定、stdout=文件、link_order 字段
= 文件行表、上述算术恒等全形 holds，
cc 按 link_order 链接运行 rc0 stdout ok
（runtime+main、三/六 chunk、单 hook、
300 函数分片、café、孪生、carrier 空）。
carrier 翻转/runtime2/空 carrier 只变
carrier 与相关计数，字段集不变。inits/
segments 重复未知原样登记、match 布尔
照实。staged 失败（hook 撞名）旧
manifest 原样保留不半落；manifest 名被
目录占位响亮拒绝、旧产物不动（段133/
134 原子性）。单 chunk 回退段130
manifest（7 顶层字段 segment=130…
chunk 5 字段，无 carrier/hooks 等，
回退项登记不改）；stream130 模式同形；
默认（env 关）目录输入响亮报错、无
manifest 产物。
缺陷一（本契约内修）：字符串值未转义
——引号 stem carrier/link_order/chunk
原样入 JSON 使解析损坏（段136 登记
字段项），tab/换行 stem 控制字符同样
损坏，反斜杠 stem 解析成退格字符
（a\b 读回 a<BS>，值被悄悄改），inits
含引号值靠输入残留反斜杠偶然可解析。
缺陷二（登记不改）：数字首 stem shard
guard 非法 cc 失败、引号 stem shard
include 引号损坏 cc 失败（段128/邻面，
非字段集）；单 chunk 引号 stem 的
stream130 manifest 同样未转义（回退项
随单 chunk 一并待裁）；inits 输入转义
残留反斜杠致 stem 匹配不上（匹配规则
项）。无单一真相源、字段集未 pin 亦
缺陷。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml（dispatcher
契约后、staged 前）：
stream131_manifest_name =
"stream131_manifest.json"；
stream131_manifest_fields 字段表（20 顶层
名序）+ stream131_manifest_chunk_fields
（7 名序）；stream131_json_escape 字符串
转义（引号/反斜杠/控制字符 \b\f\n\r\t
与 \u00XX，其余字节原样，UTF-8 stem
不折）；stream131_manifest_chunk_text 与
stream131_manifest_text 收两模板（参数
全显式，vm_hwm 由调用方传入以便 pin
定值）；契约注释写全字段序/类型/无可选/
值来源/c_bytes 账目不对称/vm_hwm 抖动/
转义/单 chunk 非本形。staged 两模板与
json_list 改调用之，段131/133/134 总注释
待裁清单删 manifest 字段一项。合法形
（无引号/反斜杠/控制字符）产物逐字节
不变；仅此前 JSON 损坏/值被改的形
变为可解析且值保真。不切流式默认；
held 与 SAB、47 类型差不碰；不合并
ruili-c。

## pin / 验证计划

新增 stream138 pin：manifest_field_
contract（字段表+函数定值逐字文本+
合法形字段序/类型/算术）；manifest_
lists_and_carrier（inits/segments 原样+
match、carrier 翻转 chunk_list 序、
hooks/link_order 一致）；manifest_
escape（函数转义表+引号/tab/反斜杠
stem 可解析值保真、café 原样）；
manifest_empty_and_shards（空集字段
照发、c_files/c_bytes 账目）；manifest_
single_and_default（单 chunk 130 形、
默认无、env 关）。单跑 pin 先绿；probe
31 形复测产物 md5 与改前比对（manifest
vm_hwm 除外；引号/tab/换行/反斜杠形
manifest 预期变且可解析，其余 diffs0）；
suite 分段+478 mismatch 复核；hello
默认 md5 同段137
c522e7de0392ba0f47aab8e55550d8fc。
