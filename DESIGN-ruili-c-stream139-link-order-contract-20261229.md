# DESIGN ruili-c 段139 link_order 文件契约（2026-12-29）

依据 muse relay 104655：「段138入账。段139自选
清单下一项link_order文件契约,真实现带测试推后
报号,流式默认等裁定不自切。」接口待裁清单
（RESULT 段138 末尾）剩余 3 项第一项 =
link_order 文件。基线 4210694，suite2688/0/0
分段，478 mismatch0 有效 match348/timeout7，
hello md5 c522e7de0392ba0f47aab8e55550d8fc，
uncovered218，change_log177。

## probe 现读

link_order 只一处内联计算+写文件：staged 体
尾部 ordered_stems = carrier :: segment_order
去 carrier（segment_order = segments 全匹配时
segments 先行、未列 stem 按 chunk 序补尾，
段135 去重首现；不匹配/空时 chunk 序），逐
stem 取 chunk_files 表（主文件 <stem>.c 后跟
<stem>_tu_NNNN.c shard 序），String.concat
"\n" ^ "\n" 写 out_dir 根
stream131_link_order.txt 字面量，同一行表传
manifest link_order 字段（段138）。无文件名
常量、无行渲染函数、无契约注释；bin/main.ml、
lib/compile.ml 不涉。inits 只定 dispatcher
序，不动 link 序。公共头、manifest、link_
order 自身不入表；每名至多一次（去重+
shard 撞名段133 入口拒绝）。提交走段133
staging+段134 commit 预检（manifest 最后
入位，link_order 在其前），故 link_order 名
被目录占位、staged 期失败均旧产物不动，
probe 实证。

## probe 实测（段138头二进制，131=1，38 形）

合法形恒：out_dir 根 stream131_link_order.txt、
逐行相对文件名、无表头、尾换行、行序 carrier
居首（其 shard 紧随）其余按 segment_order 每
chunk 主文件后跟 shard、manifest link_order
字段与文件行表逐项相等、无重复、行行文件
存在，cc 严格按文件行 argv 链接运行 rc0
stdout ok（runtime+main、三/六 chunk、
segments 逆序、runtime2、carrier 空、孪生、
300 函数分片 big/runtime carrier 两形、
连字符/点/加号/空格/tab/café stem）。
segments 部分（main 先行余 chunk 序）、重复
（去重首现）、未知（不匹配 chunk 序）、空表
（不匹配）、carrier 重复登记均如上规则；
inits 部分/重复未知不改变 link 行表；
carrier 翻转（manifest chunks 列 main 在前）
carrier 仍 runtime 居首；runtime-bar 无
runtime 时居首 carrier；空 chunk 只主文件
一行（aaa.c/bbb.c）；stem 恰为
stream131_link_order/stream131_manifest 时
产物 .c 名与契约文件 distinct、行表照常。
特殊 stem：反斜杠/长名（100 字符）行表与
manifest 相等；引号 stem 行表相等但 cc 因
shard include 引号损坏失败、数字首 stem cc
因 shard guard 非法失败（段128 邻面登记
不改）；空格/tab stem 按行 argv cc rc0
（按空白切分消费则坏，契约须明示逐行）。
link_order 名目录占位响亮拒绝、旧 manifest/
stale 不动；hook 撞名 staged 失败旧
link_order/旧 manifest 原样保留。单 chunk
回退段130 无 link_order（回退项登记）；
stream130 模式无此文件；默认目录输入响亮
报错、无产物。
缺陷（本契约内修）：文件名与行渲染内联字面
量无单一真相源；换行 stem 一行裂两行——
文件行 [a;b.c;a;b_tu_0000.c;...] 与 manifest
行表不等、重复行、行文件不存在、cc 按表
链接必坏，产物却 rc0 静默发出不可用契约
文件。回车 stem 同属行界：文件字节按 \n 切
与 manifest 相等，但通用行读取（universal
newline）裂行，且 cc 已因 shard include 内
回车失败；一行一名格式无法表示含 \n/\r 的
文件名。单 chunk 换行 stem 回退段130 无
link_order、照常产出（回退项随单 chunk
待裁，不在本段改）。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml（manifest 契约后、
staged 前）：stream131_link_order_name =
"stream131_link_order.txt"；
stream131_link_order_text 行表渲染（逐行
相对名、尾换行、无表头，空表不发生——多
chunk 恒至少两行）；契约注释写全位置/行序
（carrier 居首、segment_order、主文件后
shard）/去重/不入表三名/manifest 字段逐项
相等/逐行消费（空格 tab 名合法、空白切分
非契约）/原子性（staging+commit 预检、
manifest 最后）/单 chunk 与默认无此文件。
staged 内联拼接与字面量改调用；段131/133
总注释与段138 manifest 注释待裁清单删
link_order 一项。缺陷处置：多 chunk 入口
（emit_c_stream131_dir 既有入口校验序内、
空 stem/ shard 撞名之后、out_dir 校验之前）
对含 \n 或 \r 的 stem 响亮 Emit_error 指名
（stem 以 json_escape 显示，错误本身单行），
任何产物创建前拒绝——如段133 空 stem 口径；
单 chunk 不拒（回退项）。合法形（含空格/
tab/引号/反斜杠/café/长名）产物逐字节
不变；仅此前发出裂行 link_order 的换行/
回车多 chunk 形变为响亮拒绝。不切流式
默认；held 与 SAB、47 类型差不碰；不合并
ruili-c。

## pin / 验证计划

新增 stream139 pin：link_order_file_contract
（名常量+渲染函数定值+合法形行序/尾换行/
不入表/manifest 一致）；link_order_segments_
and_inits（segments 部分/重复/未知、inits
不影响、carrier 翻转/runtime2 居首）；
link_order_special_stems（空格/tab/café/
连字符行表保真、换行/回车 stem 响亮拒绝
指名且无产物）；link_order_atomicity
（link_order 名目录占位、hook 撞名旧文件
不动）；link_order_single_and_default
（单 chunk 无、单 chunk 换行 stem 回退照常、
默认无、env 关）。单跑 pin 先绿；probe
38 形复测产物 md5 与改前比对（manifest
vm_hwm 除外；换行/回车形预期 rc0->响亮
拒绝且无产物，其余 diffs0）；suite 分段+
478 mismatch 复核；hello 默认 md5 同段138
c522e7de0392ba0f47aab8e55550d8fc。
