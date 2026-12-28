# RESULT ruili-c 段137 dispatcher 形状契约（2026-12-29）

依据 muse relay 104535：「段136入账。立即自选
清单下一项开段137真实现带测试推后报号,流式
默认不自切。」接口待裁清单（RESULT 段136
末尾）剩余 5 项第一项 = dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）。基线
8d5c904，DESIGN checkpoint ae6496a，实现
ec106e1，registry 9c64197。

## probe：现形与缺陷（现读+实测 28 形）

dispatcher 顺序计算（hooks_in_order /
inits_match / named / 余部追加 / dedup）、
声明逐行拼、定义体逐行拼三处内联 staged
体，无单一真相源、无契约注释；bin/main.ml、
lib/compile.ml 不涉。形状恒定：只在 carrier
文件尾部（local + union 后、EOF 前最后一
物），逐 hook 一行 `void <hook>(void);` 声明
（序 = 调用序，carrier 自身 hook 亦声明），
紧跟 `void sa_reg_init(void) {`、逐 hook 一行
`  <hook>();`、`}` 收尾，外部链接；manifest
"hooks" 同一调用序表。有 registry 面时公共
头声明 `void sa_reg_init(void);` 一份；调用点
只在 carrier union lookup 守卫
`sa_reg_ready = 1; sa_reg_init();`，本体无
守卫（幂等靠调用点）。合法 cc 链接运行
rc0 stdout ok（runtime+main、三/五 const、
segments 重排、inits 全逆序、孪生单侧、
carrier 空他 chunk const）。
顺序：无匹配时 segment_order 过滤有 hook
stem 映射 hook 名（runtime+main ->
runtime,main；manifest chunks 列 main 在前
-> main,runtime，carrier 仍 runtime，自身
hook 无特殊位置）；segments 匹配（全逆序/
部分/重复）定 segment_order，dispatcher
随之，部分列名余部追加、重复去重；inits
匹配（stem/精确 hook 名）点名在前、未点名
按 segment_order 追加，部分不丢、重复与
stem+hook 双形去重首现、点无 registry stem
跳过该名、只点无 registry 时余部全量；
segments+inits 并存 inits 定前段余部按
segment_order。未知整表不匹配静默回退
chunk 序、空表同（匹配规则项登记）。
空集 hooks=[] dispatcher 仍在 carrier 尾
空体、无声明、公共头无声明、无调用守卫；
单 hook 声明调用各一份 cc rc0。孪生单侧
hook 只调一次、位置取孪生 stem 最早者
（segments 空孪生列首仍排 main 前，inits
点空孪生 stem 拉孪生 hook 到首位，pin
现状匹配项登记）；单 chunk 回退段130
static sa_reg_init 无 dispatcher；同名 const
两 chunk cc multiple definition 响亮。
缺陷：顺序/声明/调用三处内联靠同一局部表
字面一致，契约未 pin。

## 契约（真实现，ec106e1）

单一真相源 lib/emit_c.ml：
stream131_dispatcher_name = "sa_reg_init" +
stream131_dispatcher_hooks（顺序规则：
segment_order 基序映射、inits 匹配点名在前
余部追加、去重首现、部分不丢、未知整表
回退、孪生最早位，返回 hooks 与
inits_match）+ stream131_dispatcher_text
（渲染形状：声明行+定义+调用行+收尾，
空表只空体）+ 契约注释（位置/链接/声明序
=调用序=manifest 序/每 hook 至多一次/
三层顺序/空集单 hook/调用守卫/公共头声明/
单 chunk 无 dispatcher）。staged 三处内联改
调用之，段131/133 总注释待裁清单删
dispatcher 一项。bin/main.ml 零改，
lib/compile.ml diff0；流式仍 shadow/env
门控，不切默认。

## bin 级复测 / 等价核

probe 28 形复测产物 md5 与改前比对 438 份：
非 manifest 409 份 diffs0，manifest 29 份
仅 vm_hwm 抖动（同二进制重跑实证仅该字段
变）。cc 按 link_order 链接运行 rc0、stdout
ok 同改前（同名 const 形 cc multiple
definition 同改前）。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段136。
语料 478 四模式 1452 份 md5 + dual 逐例同
段136 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream137 5 名（dispatcher_shape_
contract：函数值表+carrier 尾逐字形状+声明
序=调用序=manifest 序；dispatcher_order_
rules：segments 重排/部分/重复、inits 部分/
重复双形/无 registry 点名、并存；
dispatcher_fallbacks：未知整表回退、空表、
只点无 registry；dispatcher_empty_and_twin：
空集空体、单 hook、孪生一次+最早位；
dispatcher_single_and_default：单 chunk
static 无 dispatcher、默认无、env 关），
先 gate 范围 1800-2000 单跑 201/0 含 5 名，
A4 含 5 名全 ok。
suite 分段 2683/0/0 非 full（基线 2678 +5；
A450+450+450+894=2244/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A1/A2/
A3/B/尾日志 md5 同段136
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 6b24daef 含 stream137 5 名；
test_sci.ml 还原 pin 版 md5 0a64d433；TMPDIR
落 .tmp/stream137/tmpdir；A 段首跑 540s 超时
杀在 a3 前、a1/a2 已绿，变体版 test_sci.ml
已 git 还原 md5 核对，a3/a4 分段续跑）。
478 全扫 match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match348/timeout7，
同段136 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 175->176 末条
stream137-dispatcher-contract ruling104535；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
707ee1ad5a155b287ec0ea35a2757791a618264492
d803ad7bce51c6552c9c17。

## 冻结面

相对 8d5c904：lib/emit_c.ml +136/-57
（dispatcher 单一真相源+契约注释+接线，
emit 逻辑其余零改）、test/test_sci.ml +226
（pin 5 名）；bin/main.ml、lib/compile.ml
diff0。其余为 DESIGN/RESULT/registry/
evidence/harness 同步。

## 接口待裁清单（剩余 4 项，原样登记）

dispatcher 形状本段定版（如上）。剩余：
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；manifest 引号 stem JSON 损坏、数字首
stem shard guard 非法登记待裁；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
