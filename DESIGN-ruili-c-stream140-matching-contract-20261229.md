# DESIGN ruili-c 段140 inits/segments 匹配规则契约（2026-12-29）

依据 muse relay 104703：「段139入账。段140自选
清单下一项inits/segments匹配规则,真实现带测试推后
报号,流式默认等裁定不自切。」接口待裁清单
（RESULT 段139 末尾）剩余 2 项第一项 =
inits/segments 匹配规则。基线 5a25103，
suite2693/0/0 分段，478 mismatch0 有效
match348/timeout7，hello md5
c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log178。

## probe 现读

匹配逻辑散三处、无单一真相源：列表抽取
stream131_manifest_list（manifest.json 全文找
"字段" 子串、其后第一个 [、逐引号串原样收，
不解 JSON 转义、不辨顶层/嵌套/字符串内、
非字符串元素静默跳过）；segments 匹配内联
staged 体（非空且全在 stems 才 match，
segment_order = 去重首现的 segments+未列
chunk 序，否则 chunk 序）；inits 匹配内联
stream131_dispatcher_hooks（非空且全在
stems 或 hook_names 才 match，命名 hook
先行、未命名按 segment_order 基序补尾，
段137）。bin/main.ml、lib/compile.ml 不涉。

## probe 实测（段139头二进制，131=1，59 形）

合法恒：segments 全/部分/重复（去重首现，
manifest 原样登记）match=true，列名先行、
未列 chunk 序补尾，segment_order 恒 stems
排列；carrier 列末 link 仍 carrier 居首而
dispatcher 基序按 segment_order（main 先
runtime）；hookless chunk（空 zzz）可列
segments。inits stem 形/hook 形/混合重复
（stem 与 hook 两形同 chunk 去重）/部分
match=true，命名先行、未命名基序补尾，
恒不丢 hook、不双调；inits 不动 link 序，
segments 不动 inits_match，两表独立（一表
未知不废另一表）。无 chunk 必须有 init：
空 chunk、无 const 的 main、空 runtime
carrier 均无 hook，dispatcher 仍调全部已发
hook 各一次；命名 hookless stem（zzz/runtime/
main）match=true 但不产生调用，命名其 would-be
hook 名（sa_reg_init__zzz）未知。孪生 hookless
stem a_b 拉孪生 hook 前置（段137）。歧义名
sa_reg_init__foo（既是 chunk stem 又是 foo 的
hook）现行 hook 形优先，foo hook 先行、该
chunk 自身 hook 按基序，未命名形
sa_reg_init__sa_reg_init__foo 无歧义。未知/
空/缺失两表 match=false 且整表排序作废回
基序（一个未知废全表，非只废该名），
manifest 原样登记+match 旗明示（段137
pin 定版，非静默）；大小写/.sa 后缀/首尾
空格/空串/segments 列 hook 名均未知不匹配
（精确字节相等、不剥后缀、不 trim）。cc
链接运行 rc0 stdout ok（合法/逆序/双表/
hookless/twin/歧义形）。单 chunk 两表全忽略
（未知/畸形均回退段130 照常）；stream130
忽略；默认目录响亮无产物。manifest 内含
"bbb.sa" 等 .sa 串会经 chunk 序扫描定 chunk
序/carrier（段135 面，非匹配规则）。

缺陷（本契约内修，均 rc0 静默发出与输入
manifest 不一致的产物/manifest 登记）：
(1) 字段非数组借表：inits:"main" 时借
segments 数组当 inits（match=true、按借来
的表排序、manifest 登记借来的表），
segments:123 反借 inits 表。
(2) 非字符串元素静默吞：inits 含 123/true/
null 只登记字符串元素且 match=true；嵌套
数组 [["main"],"bbb"] 只收 main、bbb 丢失
match=true；对象元素 {"x":"main"} 把键 x
也收为条目。
(3) 嵌套/非顶层字段冒充：meta 内嵌套
inits/segments 抢在顶层字段前被采用，顶层
真值被忽略；顶层为数组时其内 inits 亦被
采用。
(4) 转义不解码：\u006dain、a\"b、a\\b、
caf\u00e9 等 JSON 合法写法永不匹配对应
stem（引号/反斜杠 stem 因此无法被两表
命名），manifest 登记双重转义的原样串；
转义键 seg\u006dents/in\u0069ts 整表丢失。
(5) 畸形数组照收：尾逗号、未闭合数组、
数组内注释均收下 match=true；未闭合串/
非法转义收成未知条目回退。
重复字段现行首现胜、后值静默忽略。
登记不改：垃圾/空/单引号 manifest、manifest
为目录均作缺失（段133 现形）；BOM 前缀
现行可读，须保留。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml（link_order 契约
后、staged 前）：stream131_matching_lists
（顶层字段抽取+校验，返回 inits/segments）
+ stream131_segments_match /
stream131_segment_order +
stream131_inits_match /
stream131_init_hook_of_entry + 契约注释写全：
来源（manifest.json 顶层 inits/segments
字符串数组，JSON 转义解码含 \uXXXX 代理对，
键亦解码，BOM 可选）；segments 条目仅 stem
精确相等，inits 条目 stem 或已发 hook 名，
歧义 hook 形优先（自身 hook 以全名无歧义
命名）；部分/重复/hookless 命名规则；
未知/空/缺失整表作废+match=false+原样
登记；无 chunk 必须有 init、已发 hook 恒
各调一次、segment_order 恒排列；两表独立
与 carrier link 居首互动；单 chunk/stream130/
默认不读两表。dispatcher_hooks 改走
inits 真相源，staged segments 改走真相源；
段131/133 总注释与段137/138 注释待裁清单
删匹配规则一项。
缺陷处置：多 chunk 入口既有校验序内（空
stem/shard 撞名/link_order stem 之后、
out_dir 校验之前）抽取校验——顶层
inits/segments 字段存在但非字符串数组、
元素非字符串、尾逗号/未闭合/注释/非法
转义/孤代理、重复顶层字段，均响亮
Emit_error 指名字段，任何产物创建前拒绝、
旧产物不动；嵌套/字符串内/非顶层同名字段
不冒充（作缺失）；转义条目/键解码后匹配，
manifest 登记解码值。结构畸形在字段外
（如垃圾 manifest）仍作缺失，不扩大到整
manifest 合法性（段133 登记）。单 chunk
不校验不改变回退（回退项）。合法形（含
未知/空/重复/部分/hookless/歧义/BOM/垃圾
manifest）产物逐字节不变；仅缺陷形变为
响亮拒绝或按 JSON 真值匹配。不切流式
默认；held 与 SAB、47 类型差不碰；不合并
ruili-c。

## pin / 验证计划

新增 stream140 pin：matching_segments_rules
（真相源定值+全/部分/重复/未知/空/carrier
列末）；matching_inits_rules（stem/hook/混合
重复/部分/hookless stem 与 hook 名/歧义
优先）；matching_extraction_decode（转义
条目与键、引号反斜杠 café stem 命名、
嵌套不冒充、BOM）；matching_malformed_loud
（非数组借表/非字符串/嵌套元素/尾逗号/
未闭合/重复字段响亮指名无产物、旧产物
不动）；matching_single_and_default（单
chunk 畸形表回退照常、stream130/默认无）。
单跑 pin 先绿；probe 59 形复测产物 md5 与
改前比对（manifest vm_hwm 除外；缺陷形
预期拒绝或真值匹配，其余 diffs0）；suite
分段+478 mismatch 复核；hello 默认 md5
同段139 c522e7de0392ba0f47aab8e55550d8fc。
