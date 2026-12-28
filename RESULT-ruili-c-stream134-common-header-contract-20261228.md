# RESULT ruili-c 段134 common 头名契约（2026-12-28）

依据 muse relay 104183：「段133入账fb14857,
段134清单下一项自选。——muse」
接口待裁清单（RESULT 段133 第132-141行）剩余
8 项第一项 = common 头名 sa_stream131_common.h。
基线 fb14857，DESIGN checkpoint 87a194a，
实现 3444934，registry f24d0b9。

## probe：现形与缺陷（现读+实测）

头名硬编码 lib/emit_c.ml 共 6 处字面量
（非 carrier include、guard ifndef/define/
endif 三行、write_file 名、carrier include），
无单一真相源；改名漏改任一处 include 与
落盘名静默不一致，无校验兜底。bin/main.ml、
lib/compile.ml 不涉头名。
现行形状：多 chunk 头恒写 out_dir 根、与
chunk .c 同目录，名与 stem/dir/out_dir 无关；
carrier 与每非 carrier chunk .c 各引号
include 一次；shard .c 只 include 自身
`<stem>_tu_hNNNN.h`，shard 头与 common 头
本身不 include common；guard
SA_STREAM131_COMMON_H；link_order 不含头
（非 TU）；manifest 只有 header_bytes、无
头名字段（字段集属清单后续项）；单 chunk
回退 segment130 无 common（回退项后续）。
stem 碰撞构造不可能：产物后缀 `.c` /
`_tu_NNNN.c` / `_tu_hNNNN.h` 拼不出头名，
shard guard 形 `<STEM>_TU_HNNNN_H` 拼不出
guard；stem=sa_stream131_common 与
sa_stream131_common.h 实测均 rc0 产物互异。
实测缺陷（段133头二进制，131=1）：out_dir
预置目录占 sa_stream131_common.h（+ stale
+ 旧 manifest）rc1 `error: Is a directory`
Sys_error 不指名，且 commit 已把 5 文件
rename 入位、旧 manifest 残留冒充提交
标记、link_order 缺失；预置目录占
runtime.c 同形 7 文件入位、link_order/
manifest 缺失。即段133 staging 只保 emit
期，commit 期 rename 撞既有目录半成品
落盘。合法须保留：两空 chunk rc0 仍产
common 头 1483B；symlink 占 common 名 rc0
换链接本身目标不动；双重 include common
cc -fsyntax-only rc0（guard 生效）；引号
stem 时 common include 行恒定，但 manifest
JSON 因 chunk 名未转义损坏（登记 manifest
字段项）；大小写孪生 stem shard guard 同形
登记不改。

## 契约（真实现，3444934，不改名不改字节）

单一真相源 lib/emit_c.ml：
stream131_common_header_name /
stream131_common_header_guard /
stream131_common_header_include 常量 +
契约注释（固定名/guard/out_dir 根同目录/
多 chunk 恒产含空 chunk/carrier 与非
carrier 各 include 一次引号形/shard 与头
本身不 include/不在 link_order/manifest
无头名字段/单 chunk 无头/stem 碰撞构造
不可能/symlink 换链接），6 处字面量全改
引用常量，合法产物逐字节不变。
bin/main.ml 零改，lib/compile.ml diff0。

commit 预检（闭合半成品缺陷，沿段133
staging 口径）：rename 前按名序逐个 lstat
查 staged 产物既有占位，真目录（S_DIR；
symlink 指目录不算，rename 换链接本身
合法保留）即响亮 Emit_error 指名产物，
删 staging、新建空 out_dir 一并移除，
out_dir 保持调用前状态、旧 manifest/stale
不动、无一文件入位；预检全过才 rename，
manifest 最后不变。流式仍 shadow，
不切默认。

## bin 级复测 / 等价核

合法 2 chunk rc0 产物 9 文件 md5 逐字节
同 probe（manifest 仅 vm_hwm_kb 变），cc 按
link_order 链接运行 rc0；目录占 common 名
与占 runtime.c 均 rc1 Emit_error 指名
（`product '...' in out_dir '...' exists as
a directory`）且 out_dir 原样；特殊 stem、
两空 chunk、symlink 占名、单 chunk 同
probe。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段133。
语料 478 四模式 1452 份 md5 + dual 逐例同
段133 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream134 4 名（common_name_contract：
常量值+guard 三行+carrier/非 carrier 各
include 一次+shard/头不 include+link_order
无头名；common_stem_no_collision：两特殊
stem 产物集 9 文件精确；
common_product_dir_loud_atomic：目录占
common/runtime 均 Emit_error 指名且
out_dir 原样、symlink 占名合法换链接目标
不动；common_single_and_default：单 chunk
无 common、默认 emit 无 include），A4 含
4 名全 ok。pin 首版借 stream133 根、三层
目录残留致 A2/A3 清理 EEXIST，改独立根
递归清理后重跑定版。
suite 分段 2668/0/0 非 full（基线 2664 +4；
A450+450+450+879=2229/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A2
core_http_client 1 fail、单索引 533 重跑
ok 网络 flake；A1/A3/B/尾日志 md5 同段133
9d453a81/234c347d/c6cf2b7d/e8e34230，A4 含
stream134 4 名；test_sci.ml 还原 pin 版
md5 6294deaf；TMPDIR 落 .tmp/stream134/
tmpdir）。
478 全扫 match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；timeout 中 4 例单跑 30s interp/C
rc0 stdout 同（29755ec96b/e4bc24474d/
acfa451075/ad9bab9cfa），有效口径
match348/timeout7，同段133 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 172->173 末条
stream134-common-header-contract
ruling104183；evidence 9 行；validate
violations 空、generate 后 check-view diffs
空、gate --expect 23,0,18 ok，
registry_sha256
dc033af3cc4754fa7a752bdcd905b3bc060052902
9202055c0bf55cc94634d86。

## 冻结面

相对 fb14857：lib/emit_c.ml +83/-7（常量+
契约注释+字面量引用+commit 预检，emit
逻辑零改）、test/test_sci.ml +195（pin
4 名）；bin/main.ml、lib/compile.ml diff0。
其余为 DESIGN/RESULT/registry/evidence/
harness 同步。

## 接口待裁清单（剩余 7 项，原样登记）

common 头名 sa_stream131_common.h 本段定版
（如上）。剩余：carrier 规则（runtime 优先
否则首 chunk）、hook 命名
sa_reg_init__<stem>、dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；
47 pin 类型差待 BEAR；流式未切默认（接口
待裁如上）；manifest 无头名字段、引号 stem
JSON 损坏、manifest.json 损坏静默登记待
manifest 字段项；held（resweep99、
residual11/21/24/25、inventory166/169）与
SAB 未动；不合并 ruili-c；不推送不发 relay
不改水位/memory，待 watch 核推回读。
