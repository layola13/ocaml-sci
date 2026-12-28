# DESIGN ruili-c 段134 common 头名契约（2026-12-28）

依据 muse relay 104183：「段133入账fb14857,
段134清单下一项自选。——muse」
接口待裁清单（RESULT 段133 第132-141行）剩余
8 项第一项 = common 头名 sa_stream131_common.h。
基线 fb14857（段133头），suite2664/0/0 分段，
478 mismatch0，fam94388/94606 uncovered218，
change_log172。

## probe 现读

头名硬编码散布 lib/emit_c.ml 共 6 处字面量，
无单一真相源：非 carrier chunk include
（68355）、guard ifndef/define/endif 三处
（68419/68420/68423）、write_file 头名
（68425）、carrier include（68432）；入口
契约注释（68524）与 test pin 两处亦字面量。
bin/main.ml、lib/compile.ml 不涉头名。改名
漏改任一处 = include 与落盘名静默不一致，
产物编译期才爆，无任何校验兜底。

现行形状：多 chunk 时头恒写 out_dir 根、
与 chunk .c 同目录，名与 stem/dir/out_dir
无关；carrier 与每非 carrier chunk .c 各
`#include "sa_stream131_common.h"` 一次
（引号形，同目录优先解析）；shard .c 只
include 自身 `<stem>_tu_hNNNN.h`，shard 头
与 common 头本身不 include common；guard
SA_STREAM131_COMMON_H；内容 = chunk runtime
声明面并集（const extern 除外，段131口径）。
link_order 不含头（非 TU）；manifest 只有
header_bytes、无头名字段，消费者只能硬编码
（字段集属清单后续项，本段登记不加字段，
免抢裁 manifest 形状）。
单 chunk 回退 segment130 不产 common 头
（回退形状属清单后续项）。

stem 碰撞构造上不可能：产物名后缀集
`.c` / `_tu_NNNN.c` / `_tu_hNNNN.h` 均不
能拼出 sa_stream131_common.h（shard 头形
`<stem>_tu_hNNNN.h` 与之等长反解 stem 前缀
不符）；shard guard 形 `<STEM>_TU_HNNNN_H`
亦不可能等于 SA_STREAM131_COMMON_H。
stem=sa_stream131_common 与
sa_stream131_common.h 均合法、产物互异
（实测 B）。大小写孪生 stem 的 shard guard
同形（sanitize 大写化）登记不改，common
名本身固定小写不受影响。stem 含引号时
common include 行仍恒定（头名不含 stem），
但 manifest JSON 因 chunk 名未转义而损坏
（实测 H，json.load 失败）——属 manifest
字段项，本段只登记。

## probe 实测（段133头二进制，131=1）

合法 2 chunk：rc0 产物 9 文件，main.c/
runtime.c 各 include common 一次，shard
只 include 自身头，common 头 guard 三行
如上，link_order/manifest 均无头名；
双重 include common cc -fsyntax-only rc0
（guard 生效）。两空 chunk：rc0 仍产
common 头（1483B，runtime 声明面）+ a.c/
b.c，无 shard。单 chunk：rc0 仅 main.c +
stream130_manifest.json，无 common。
既有 symlink 占 common 名（指向外部文件）：
rc0，rename 换掉链接本身，目标文件不动。
缺陷（提交期半成品，段133原子性缺口）：
out_dir 预置目录占 sa_stream131_common.h
（+ stale.c + 旧 manifest）：rc1
`error: Is a directory`（Sys_error 不指名
路径），且 commit 已把 main.c/shard 等
5 文件 rename 入位，旧 manifest 原样残留
冒充提交标记，link_order 缺失——out_dir
非调用前状态，混合产物集。预置目录占
runtime.c 同形：rc1 同消息，7 文件已入位，
link_order/manifest 缺失。即 staging 只保
emit 期，commit 期 rename 撞既有目录时
半成品落盘且错误不指名。

## 契约设计（不改名不改字节）

单一真相源 lib/emit_c.ml：常量
stream131_common_header_name =
"sa_stream131_common.h" 与
stream131_common_header_guard =
"SA_STREAM131_COMMON_H"，include 行由名
派生；6 处字面量全改引用常量，合法产物
逐字节不变。契约注释登记：固定名/固定
guard/out_dir 根与 chunk .c 同目录/多
chunk 恒产（含空 chunk）/carrier 与非
carrier 各 include 一次引号形/shard 与头
本身不 include/不在 link_order/manifest
无头名字段（字段项后续）/单 chunk 无头
（回退项后续）/stem 碰撞构造不可能/
symlink 占名换链接不动目标。bin/main.ml
零改、lib/compile.ml diff0、emit 逻辑
最小改（仅字面量->常量 + commit 预检）。

commit 预检（闭合半成品缺陷，沿段133
staging 口径）：rename 前按名序逐个查
staged 产物在 out_dir 的既有占位，lstat
为真目录（S_DIR；symlink 指向目录不算，
rename 换链接本身合法保留）即响亮
Emit_error 指名产物路径，删 staging
（新建空 out_dir 一并移除），out_dir
保持调用前状态、旧 manifest/stale 不动，
无一文件入位。预检全过才 rename，
manifest 最后不变。固定序：名序首个
碰撞者报告。

登记不改：manifest 无头名字段与引号 stem
JSON 损坏（manifest 字段项）、单 chunk
无 common（回退项）、大小写孪生 shard
guard 同形、两套产物同 out_dir 互覆
（段133 stale 口径）。不切流式默认；
held/SAB/47 类型差不碰。

## pin / 验证计划

新增 stream134 pin：common_name_contract
（常量值、guard 三行、carrier/非 carrier
各 include 一次、shard/头不 include、
link_order 无头名）；common_stem_no_collision
（两特殊 stem 合法产物集精确）；
common_product_dir_loud_atomic（目录占
common 名与占 runtime.c 均 Emit_error
指名且 out_dir 原样、symlink 占名合法
换链接目标不动）；common_single_and_default
（单 chunk 无 common、默认 emit 无 include）。
单跑 pin 先绿，suite 分段 + 478 mismatch
复核，hello 默认 md5 同段133，合成
2 chunk 产物 md5 同 probe（manifest
vm_hwm 除外）。
