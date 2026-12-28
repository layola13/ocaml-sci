# DESIGN ruili-c 段137 dispatcher 形状契约（2026-12-29）

依据 muse relay 104535：「段136入账。立即自选
清单下一项开段137真实现带测试推后报号,流式
默认不自切。」接口待裁清单（RESULT 段136
末尾）剩余 5 项第一项 = dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）。基线
8d5c904，suite2678/0/0 分段，478 mismatch0
有效 match348/timeout7，hello md5
c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log175。

## probe 现读

dispatcher 形状三处内联于 staged 体
（lib/emit_c.ml）：顺序计算（hooks_in_order /
inits_match / named / 余部追加 / dedup_first）、
声明逐行拼、定义体逐行拼，无单一真相源、
无契约注释；bin/main.ml、lib/compile.ml
不涉。carrier 规则段135、hook 命名段136
已定版。segment_order 现算：segments_match
（非空且全为 stem）时 segments 去重首现序
+ 未列 stem 按 chunk 序追加，否则 chunk 序
（manifest .sa 出现序、未列 runtime* 优先
文件名序，段135 已 pin）。

## probe 实测（段136头二进制，131=1，28 形）

形状恒定：dispatcher 只在 carrier 文件尾部
（carrier local + union 之后、EOF 前最后一
物），逐 hook 一行 `void <hook>(void);` 声明
（序 = 调用序，carrier 自身 hook 亦声明，
冗余无害），紧跟 `void sa_reg_init(void) {`，
逐 hook 一行 `  <hook>();`（两空格），`}` 收尾；
外部链接。manifest "hooks" = 同一调用序表。
公共头在有 registry 面时声明
`void sa_reg_init(void);` 一份；调用点只在
carrier union 的 lookup 守卫
`if (!sa_reg_ready) { sa_reg_ready = 1;
sa_reg_init(); }`，dispatcher 本体无守卫
（幂等靠调用点）。合法 cc 链接运行 rc0
stdout ok（runtime+main、三 const、segments
重排、inits 全逆序、五 hook、孪生单侧、
carrier 空他 chunk const 形）。
顺序规则：无 inits/segments 匹配时 =
segment_order 过滤出有 hook 的 stem 映射
hook 名（chunk 序：runtime+main ->
runtime,main；aaa/bbb/main -> aaa,bbb,main；
manifest chunks 列 main 在前 -> main,runtime，
carrier 仍 runtime，carrier 自身 hook 无
特殊位置，inits 点 aaa 时 carrier hook
退居第二）。segments 匹配（全逆序/部分
[main]/重复 [main,main,bbb]）定 segment_order，
dispatcher 随之（部分列名余部按 chunk 序
追加，重复去重首现，hook 永不丢、永不
重调）。inits 匹配（stem 或精确 hook 名）
时点名 hook 按 inits 序在前（部分 [main]
-> main,aaa,bbb；重复/ stem+hook 双形同
chunk 去重首现；点无 registry 的 stem
zzz 跳过该名、其余照排；只点无 registry
stem 时余部全量 chunk 序），未点名 hook
按 segment_order 追加；segments+inits 并存
时 inits 定前段、余部按 segment_order。
inits/segments 含未知名的整表不匹配、静默
回退 chunk 序（inits_match/segments_match
=false，匹配规则项登记不改）；空表同回退。
空集：两空 chunk hooks=[]，dispatcher 仍
在 carrier 尾 `void sa_reg_init(void) {\n}\n`，
无声明、公共头无 sa_reg_init 声明、无调用
守卫。单 hook 形声明+调用各一份 cc rc0。
孪生单侧（a-b const + a_b 空）：hook 只声明
调用一次，位置取 segment_order 中孪生 stem
最早者——segments 把空孪生 a_b 列首时 hook
仍排 main 前；inits 点空孪生 stem a_b 亦把
a-b 的 hook 拉到首位（stem 经
hook_name_of_stem 解析的既有语义，pin 现状，
匹配规则项登记）。单 chunk 回退段130：
static sa_reg_init 定义+声明、无 dispatcher
（回退项原样）。同名 const 两 chunk
（OK_MSG aa/ok）cc 链接 multiple definition
响亮，顺序不静默选值。
缺陷：顺序/声明/调用三处内联靠同一局部表
字面一致，契约未 pin（声明序=调用序=
manifest 序、部分列名不丢 hook、空集仍发
dispatcher、孪生位置规则均无单一真相源）。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml（dedup_first 后、
staged 前）：
stream131_dispatcher_name = "sa_reg_init"；
stream131_dispatcher_hooks ~stems
~segment_order ~hook_names ~inits ->
(hooks, inits_match) 收顺序规则（segment_
order 过滤映射为基序、inits 匹配点名在前
余部追加、去重首现、部分不丢、未知整表
回退、孪生最早位）；stream131_dispatcher_
text hooks 收渲染形状（声明行+定义+调用行
+收尾，空表只定义空体）。契约注释写全：
位置（carrier 尾、union 后）、链接、声明序
=调用序=manifest 序、每 hook 至多一次、
顺序三层规则、空集/单 hook、调用守卫在
union lookup 本体无守卫、公共头声明、
单 chunk 无 dispatcher。staged 三处内联改
调用之，合法产物逐字节不变；段131/133
总注释待裁清单删 dispatcher 一项。
不切流式默认（仍 shadow/env 门控）；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB、47 类型差不碰；
不合并 ruili-c。

## pin / 验证计划

新增 stream137 pin：dispatcher_shape_
contract（函数值表+合法形尾部逐字形状+
声明序=调用序=manifest 序计数）；
dispatcher_order_rules（segments 重排/部分/
重复、inits 部分/重复/stem+hook 双形/
无 registry 点名、segments+inits 并存）；
dispatcher_fallbacks（inits/segments 未知
整表回退、空表回退、只点无 registry stem）；
dispatcher_empty_and_twin（空集空体、单
hook、孪生单侧一次+最早位+inits 点空孪生）；
dispatcher_single_and_default（单 chunk
static 无 dispatcher、默认无 dispatcher
文本、env 关）。单跑 pin 先绿；probe 28 形
复测产物 md5 与改前比对（manifest vm_hwm
除外，预期 diffs0）；suite 分段+478
mismatch 复核；hello 默认 md5 同段136
c522e7de0392ba0f47aab8e55550d8fc。
