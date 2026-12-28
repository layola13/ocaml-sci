# RESULT ruili-c 段140 inits/segments 匹配规则契约（2026-12-29）

依据 muse relay 104703：「段139入账。段140自选
清单下一项inits/segments匹配规则,真实现带测试推后
报号,流式默认等裁定不自切。」接口待裁清单
（RESULT 段139 末尾）剩余 2 项第一项 =
inits/segments 匹配规则。基线 5a25103，DESIGN
checkpoint 135cc09，实现 1efd03b，registry
42c0a82。

## probe：现形与缺陷（现读+实测 60 形）

匹配散三处：抽取 stream131_manifest_list
子串扫描（不解转义、不辨顶层/嵌套、非字符串
元素跳过），segments 匹配内联 staged 体，
inits 匹配内联 dispatcher_hooks，无单一
真相源；bin/main.ml、lib/compile.ml 不涉。
合法恒：segments 全/部分/重复去重首现列名
先行未列 chunk 序补尾、segment_order 恒
排列，carrier 列末 link 仍居首而 dispatcher
基序按 segment_order；inits stem/hook/混合
重复/部分命名先行未命名补尾，恒不丢不双调，
两表独立、inits 不动 link 序。无 chunk 必须
有 init：空 chunk/无 const main/空 runtime
carrier 无 hook，命名 hookless stem match
但无调用、命名其 would-be hook 名未知废表，
孪生 hookless stem 拉孪生 hook，歧义名
sa_reg_init__foo hook 形优先。未知/空/缺失
match=false 整表作废回基序、manifest 原样
登记（段137 pin，非静默）；大小写/.sa 后缀/
空格/空串/segments 列 hook 名精确字节不
匹配。垃圾/空/单引号 manifest、manifest 为
目录作缺失，BOM 可读；单 chunk 两表忽略、
stream130 忽略、默认响亮无产物；cc 链接
运行 rc0 13 形（12 形 stdout ok，无 const
main 空）。
缺陷：字段非数组借另一表数组（inits 字符串
借 segments 表 match=true 并登记借来表，
segments 数字反借）；非字符串元素静默吞、
嵌套数组丢后续、对象元素键成条目；嵌套
meta 字段抢顶层、顶层数组内字段冒充；
JSON 转义不解码（unicode/引号/反斜杠/café
合法写法永不匹配、转义键整表丢失、登记
双重转义）；尾逗号/未闭合/注释照收
match=true，重复字段首现胜后值静默忽略。
均 rc0 发出与输入 manifest 不一致产物。

## 契约（真实现，1efd03b）

单一真相源 lib/emit_c.ml：
stream131_matching_lists（顶层字段抽取+
校验+JSON 转义解码含 \uXXXX 代理对、键亦
解码、BOM 可选）+ stream131_segments_match /
stream131_segment_order +
stream131_inits_match /
stream131_init_hook_of_entry + 契约注释
（来源/条目形/歧义 hook 优先/部分重复
hookless/未知空缺失整表作废/无必须 init/
两表独立/carrier 互动/单 chunk 不读）。
staged/dispatcher/entry 改走真相源，段131/
133/137/138 注释待裁清单删匹配规则一项
（段133 校验序注释按代码序修正）。多 chunk
入口既有校验序内（空 stem/shard 撞名/
link_order stem 之后、out_dir 校验之前）
顶层字段非字符串数组/元素非字符串/尾逗号/
未闭合/注释/非法转义/孤代理/重复字段响亮
Emit_error 指名字段，任何产物创建前拒绝、
旧产物不动；嵌套/字符串内/非顶层同名字段
不冒充作缺失；字段外结构畸形仍作缺失（整
manifest 合法性不扩大）；单 chunk 不校验、
回退不变。bin/main.ml 零改，lib/compile.ml
diff0；流式仍 shadow/env 门控，不切默认。

## bin 级复测 / 等价核

probe 60 形复测：改前产物 648 份、改后
494 份，差 154 份为 13 畸形/重复字段形
不再发出（rc0->响亮拒绝指名字段、无产物
目录、旧产物形原样保留）；7 转义/嵌套/
顶层数组形按 JSON 真值匹配或仅顶层（转义
条目与键、引号/反斜杠/café stem 可命名、
嵌套不抢顶层、顶层数组作缺失）；其余 40
形逐字节不变（raw diffs 仅 manifest
vm_hwm 抖动，非 manifest diffs0）；cc 链接
运行 rc0 13 形同改前。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段139。
语料 478 四模式 1452 份 md5 + dual 逐例
同段139 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream140 5 名（matching_segments_
rules：真相源定值+全/部分/重复/未知/空/
carrier 列末；matching_inits_rules：stem/
hook/混合/hookless stem 与 hook 名/歧义
优先；matching_extraction_decode：转义
条目与键/引号 stem/嵌套不冒充/BOM/垃圾
缺失；matching_malformed_loud：借表/非
字符串/嵌套元素/尾逗号/未闭合/非法转义/
重复字段响亮指名无产物、旧产物不动；
matching_single_and_default：单 chunk 畸形
表回退、stream130 忽略、默认无），先 gate
范围 1800-2150 单跑 351/0 含 5 名，A4 含
5 名全 ok。
suite 分段 2698/0/0 非 full（基线 2693 +5；
A450+450+450+909=2259/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；
A1/A2/A3/B/尾日志 md5 同段139
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 78a458f0 含 stream140 5 名；
test_sci.ml 还原 pin 版 md5 0ddb7521；
TMPDIR 落 .tmp/stream140/tmpdir）。
478 全扫 match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match347/timeout8；
多 1 例 b035b476ae thr_sig interp 30s 仍
timeout、C rc8 stdout 同 1 字节，时序抖动
（语料 md5 不变），较段139 有效
match348/timeout7 差此一例。
registry entries/candidates/tombstones
23/0/18 不变，change_log 178->179 末条
stream140-matching-contract ruling104703；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
7f3d97ac3481426970ba5075365adc1e926d1713
cbef2aabee7d125ffe4eac4e。

## 冻结面

相对 5a25103：lib/emit_c.ml +508/-86
（匹配单一真相源+畸形字段响亮拒绝+接线，
emit 逻辑其余零改）、test/test_sci.ml +278
（pin 5 名）；bin/main.ml、lib/compile.ml
diff0。其余为 DESIGN/RESULT/registry/
evidence/harness 同步。

## 接口待裁清单（剩余 1 项，原样登记）

inits/segments 匹配规则本段定版（如上）。
剩余：单 chunk 回退。不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；整 manifest 字段外合法性、manifest
.sa 串定 chunk 序（段135 面）登记不改；
held（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
