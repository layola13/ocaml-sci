# RESULT ruili-c 段139 link_order 文件契约（2026-12-29）

依据 muse relay 104655：「段138入账。段139自选
清单下一项link_order文件契约,真实现带测试推后
报号,流式默认等裁定不自切。」接口待裁清单
（RESULT 段138 末尾）剩余 3 项第一项 =
link_order 文件。基线 4210694，DESIGN
checkpoint 5ce0507，实现 49f90d3，registry
4ad156d。

## probe：现形与缺陷（现读+实测 38 形）

link_order 一处内联计算+写文件（staged 体尾
ordered_stems = carrier :: segment_order 去
carrier，逐 stem 主文件后跟 shard，
String.concat "\n" ^ "\n" 写字面量
stream131_link_order.txt，同一行表传 manifest
字段），无文件名常量、无渲染函数、无契约
注释；bin/main.ml、lib/compile.ml 不涉。
合法恒：out_dir 根、逐行相对文件名、无表头、
尾换行、carrier 居首（shard 紧随）其余
segment_order（segments 全匹配先行未列
chunk 序补尾，不匹配/空 chunk 序，重复去重
首现）、每名至多一次、公共头/manifest/自身
不入表、manifest link_order 字段与文件行表
逐项相等、行行文件存在；inits 不动 link 序；
carrier 翻转/runtime2/runtime-bar/空 carrier/
空 chunk（只主文件行）/孪生/300 函数分片
（big 与 runtime carrier）/连字符点加号空格
tab café stem cc 严格按文件行链接运行 rc0
stdout ok；反斜杠/长名 100 行表相等；stem 恰
stream131_link_order/stream131_manifest
产物 .c distinct。link_order 名目录占位响亮
旧 manifest/stale 不动；hook 撞名 staged
失败旧 link_order/旧 manifest 保留（段133
staging+段134 commit 预检覆盖此名实证）。
单 chunk 回退段130 无 link_order；stream130
无；默认目录响亮无产物。
缺陷：换行 stem 一行裂两行，文件行与
manifest 不等、重复行、行文件不存在、cc
按表必坏，产物却 rc0 静默发出不可用契约
文件；回车 stem 同属行界，通用行读取裂行。
引号 stem shard include 损坏、数字首 stem
shard guard 非法 cc 失败为段128 邻面登记
不改（link 行本身真）；单 chunk 换行 stem
回退照常随回退项。

## 契约（真实现，49f90d3）

单一真相源 lib/emit_c.ml：
stream131_link_order_name +
stream131_link_order_text（逐行相对名、尾
换行、无表头）+ stream131_check_link_order_
stems + 契约注释（位置/行序/去重/不入表
三名/manifest 逐项相等/逐行消费空格 tab
合法/原子性/单 chunk 与默认无）。staged
拼接与字面量改调用，段131/133 总注释与
段138 manifest 注释待裁清单删 link_order
一项。多 chunk 入口既有校验序内（空 stem/
shard 撞名之后、out_dir 校验之前）含 \n/\r
stem 响亮 Emit_error 指名（json_escape
显示），任何产物创建前拒绝，如段133 空
stem 口径；单 chunk 不拒。bin/main.ml
零改，lib/compile.ml diff0；流式仍
shadow/env 门控，不切默认。合法形逐字节
不变，仅此前发出裂行 link_order 的换行/
回车多 chunk 形变为响亮拒绝。

## bin 级复测 / 等价核

probe 38 形复测：改前产物 347 份、改后
329 份，差 18 份为换行/回车两形各 9 份
不再发出（rc0->响亮拒绝、无产物目录）；
其余 raw diffs 33 全为 manifest（vm_hwm
抖动，含 stream130 manifest 3 份），vm_hwm
归一化 diffs0，非 manifest diffs0；cc 按
文件行链接运行 ok 15 形同改前（引号/数字
首 cc 失败同改前，登记邻面）。hello 默认
md5 c522e7de0392ba0f47aab8e55550d8fc
同段138。语料 478 四模式 1452 份 md5 +
dual 逐例同段138 final diffs0；
fam_aligned 94388/94606 uncovered218；
默认 17616826、逃生 32390255、
shrink_only 17620004、pool_only
32385693。

## pin / suite / 478 / registry

pin stream139 5 名（link_order_file_
contract：名常量+渲染定值+合法行序/不入表/
manifest 一致+分片序；link_order_segments_
and_inits：segments 部分/重复/未知、inits
不影响、carrier 翻转/runtime2 居首；
link_order_special_stems：空格/tab/café
行表保真、换行/回车响亮拒绝指名无产物；
link_order_atomicity：目录占位/hook 撞名
旧文件不动；link_order_single_and_default：
单 chunk 无、单 chunk 换行 stem 回退照常、
默认无、env 关），先 gate 范围 1800-2150
单跑 351/0 含 5 名，A4 含 5 名全 ok。
suite 分段 2693/0/0 非 full（基线 2688 +5；
A450+450+450+904=2254/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；
A1/A2/A3/B/尾日志 md5 同段138
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 dbda78a2 含 stream139 5 名；
test_sci.ml 还原 pin 版 md5 c1bd4748；
TMPDIR 落 .tmp/stream139/tmpdir；A 链首跑
外层中断 test_sci.ml 暂留门控版，已按
HEAD+pin 重演还原 md5 核对后分段重跑
定版）。
478 全扫 match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match348/timeout7，
同段138 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 177->178 末条
stream139-link-order-contract ruling104655；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
a1a2480957d9b699f5c41fd1950975bd7e276a053
62c9372ff0e0d4e96008ce3。

## 冻结面

相对 4210694：lib/emit_c.ml +99/-11
（link_order 单一真相源+换行/CR 拒绝+
接线，emit 逻辑其余零改）、test/test_sci.ml
+267（pin 5 名）；bin/main.ml、
lib/compile.ml diff0。其余为 DESIGN/RESULT/
registry/evidence/harness 同步。

## 接口待裁清单（剩余 2 项，原样登记）

link_order 文件本段定版（如上）。剩余：
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；数字首 stem shard guard 非法、引号
stem shard include 损坏、单 chunk 换行
stem 回退登记待裁；held（resweep99、
residual11/21/24/25、inventory166/169）
与 SAB 未动；不合并 ruili-c；不推送不发
relay 不改水位/memory，待 watch 核推回读。
