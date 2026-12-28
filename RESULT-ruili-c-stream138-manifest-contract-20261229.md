# RESULT ruili-c 段138 manifest131 字段集契约（2026-12-29）

依据 muse relay 104601：「段137入账。立即自选
清单下一项开段138真实现带测试推后报号,流式
默认不自切。」接口待裁清单（RESULT 段137
末尾）剩余 4 项第一项 = manifest131 字段集。
基线 48040f0，DESIGN checkpoint ae92755，
实现 275d1f7，registry f90248a。

## probe：现形与缺陷（现读+实测 31 形）

多 chunk manifest 一处内联拼装（staged 尾
Printf 模板 + chunk_json 模板 +
stream131_json_list 原样加引号），无字段表、
无契约注释；bin/main.ml、lib/compile.ml
不涉。字段序 20 顶层：segment=131、
relay=103535、chunks、carrier、src_bytes、
insts、c_bytes、header_bytes、union_defs、
union_bytes、deduped_pieces、conflicts、
inits、inits_match、segments、
segments_match、hooks、link_order、
vm_hwm_kb、chunk_list；chunk 每项 7 字段
chunk/src_bytes/insts/c_files/c_bytes/
local_bytes/union_new_defs。单行 JSON
无空格尾换行，无可选字段（空表、false、
conflicts=[] 照发），返回值 = 文件字节
（bin stdout 实证）。值：src/insts 总量 =
chunk_list 同名字段和，chunk_list 为 chunk
序（manifest chunks 列 main 在前时亦 main
在前、carrier 仍 runtime）；c_bytes = 全部
产物字节不含 manifest 与 link_order.txt；
header_bytes = 公共头字节；union_defs =
union_new_defs 和；inits/segments 原样登记
含重复未知、match 布尔另记；hooks =
dispatcher 序；link_order = link_order.txt
行表；vm_hwm_kb 唯一抖动（同二进制重跑
30048 -> 30044 其余逐字节同）；chunk
c_files = 1+shard 数（300 函数为 3），
c_bytes = shard 头体 + 非 carrier 本文件，
carrier 不含 carrier 文件（空 carrier 为
0），chunk 和 + header + carrier 文件 =
顶层 c_bytes；local_bytes 不含 banner/
include。合法 cc 按 link_order 链接运行
rc0 stdout ok（runtime+main、三/六 chunk、
单 hook、分片、café、孪生、carrier 空）。
staged 失败旧 manifest 保留，manifest 名
目录占位响亮旧产物不动。单 chunk 回退
段130 manifest（7 顶层、chunk 5 字段）；
默认无 manifest。
缺陷：字符串未转义——引号/tab/换行 stem
JSON 解析损坏（段136 登记字段项），反斜杠
stem 解析成退格值被改；无单一真相源。

## 契约（真实现，275d1f7）

单一真相源 lib/emit_c.ml：
stream131_manifest_name +
stream131_manifest_fields（20 名序）+
stream131_manifest_chunk_fields（7 名序）+
stream131_manifest_text /
stream131_manifest_chunk_text（两模板，
vm_hwm 参数传入）+ stream131_json_escape
（引号/反斜杠/控制字符转义，其余字节
原样，UTF-8 stem 不折）+ 契约注释（字段序/
类型/无可选/值来源/c_bytes 账目不对称/
vm_hwm 抖动/转义/单 chunk 非本形）。staged
两模板改调用，段131/133/134 总注释待裁
清单删 manifest 字段一项。bin/main.ml
零改，lib/compile.ml diff0；流式仍
shadow/env 门控，不切默认。合法形逐字节
不变，仅此前 JSON 损坏/值被改的形变为
可解析且值保真。

## bin 级复测 / 等价核

probe 31 形复测产物 274 份改前/改后比对：
raw diffs 27 全为 manifest（vm_hwm 抖动），
vm_hwm 归一化 diffs 6 仅转义形（引号/
反斜杠/tab/换行 stem、inits 反斜杠/引号
值），非 manifest diffs0；转义形 manifest
改后均可 JSON 解析、carrier/link_order/
chunk 值保真。cc 按 link_order 链接运行
rc0、stdout ok 同改前（数字首/引号 stem
cc 失败同改前，登记邻面）。hello 默认
md5 c522e7de0392ba0f47aab8e55550d8fc
同段137。语料 478 四模式 1452 份 md5 +
dual 逐例同段137 final diffs0；
fam_aligned 94388/94606 uncovered218；
默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only
32385693。

## pin / suite / 478 / registry

pin stream138 5 名（manifest_field_
contract：字段表+函数定值逐字+合法形
字段序/算术；manifest_lists_and_carrier：
原样登记+match、carrier 翻转 chunk 序、
link_order 一致；manifest_escape：转义表
+引号/tab/反斜杠 stem 保真、café 原样；
manifest_empty_and_shards：空集照发、
c_files/c_bytes 账目；manifest_single_
and_default：单 chunk 130 形、默认无、
env 关），先 gate 范围 1800-2100 单跑
301/0 含 5 名，A4 含 5 名全 ok。
suite 分段 2688/0/0 非 full（基线 2683 +5；
A450+450+450+899=2249/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；
A1/A2/A3/B/尾日志 md5 同段137
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 386371c4 含 stream138 5 名；
test_sci.ml 还原 pin 版 md5 f9da7a69；
TMPDIR 落 .tmp/stream138/tmpdir）。
478 全扫 match343/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout12，
silent0；timeout 中 5 例单跑 30s interp/C
rc0 stdout 同（29755ec96b/9167d8f1f9/
e4bc24474d/acfa451075/ad9bab9cfa），
有效口径 match348/timeout7，同段137
有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 176->177 末条
stream138-manifest-contract ruling104601；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
af9244cfccc2af35b991b09b7390a920aa7923dbe
15322df7d8b80b0a133c71c。

## 冻结面

相对 48040f0：lib/emit_c.ml +180/-28
（manifest 字段集单一真相源+转义+接线，
emit 逻辑其余零改）、test/test_sci.ml +276
（pin 5 名）；bin/main.ml、lib/compile.ml
diff0。其余为 DESIGN/RESULT/registry/
evidence/harness 同步。

## 接口待裁清单（剩余 3 项，原样登记）

manifest131 字段集本段定版（如上）。剩余：
link_order 文件、inits/segments 匹配规则、
单 chunk 回退。不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；数字首 stem shard guard 非法、引号
stem shard include 损坏、单 chunk 引号 stem
stream130 manifest 未转义登记待裁；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
