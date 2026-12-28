# DESIGN ruili-c 段135 carrier 规则契约（2026-12-29）

依据 muse relay 104417：「00:00整点检查放行
派活：段134已完工8750195，不等入账裁定空转。
立即开段135清单下一项自选，真实现带测试，推后
报小节名与号；held与SAB不碰。——muse」
接口待裁清单（RESULT 段134 末尾）剩余 7 项
第一项 = carrier 规则（runtime 优先否则首
chunk）。基线 8750195，suite2668/0/0 分段，
478 mismatch0，fam94388/94606 uncovered218，
change_log173。

## probe 现读

carrier 选择现形 lib/emit_c.ml staged 内一处
内联：`if List.mem "runtime" stems then
"runtime" else List.hd stems`，无单一真相源、
无契约注释；bin/main.ml、lib/compile.ml 不涉
carrier。stems 序 = stream130_chunk_names 序：
manifest.json 存在时 manifest 内 .sa 名出现序
（去重、须在盘上）+ 未列名 plain 文件名序；
无 manifest 时 runtime* 前缀优先 + 文件名序。
carrier 产物：<carrier>.c 最后写 = carrier
banner + common include + 本 chunk local 面 +
runtime union 全部定义 + hook 前置声明 +
sa_reg_init dispatcher；非 carrier chunk .c
即时写 = banner + include + local 面。manifest
"carrier" 字段 = carrier stem；link_order 首行
= <carrier>.c 后跟其 shard，再 segment 序其余
chunk。segments/inits 不影响 carrier 选择
（只影响 link 尾序与 dispatcher 调用序）。
单 chunk 不选 carrier，委托 segment130。

## probe 实测（段134头二进制，131=1，33 形）

合法须保留：runtime+main carrier=runtime，
dispatcher/banner/sa_reg_init 定义仅 runtime.c
一份，link_order 首 runtime.c，manifest
carrier 一致；无 runtime aaa+zzz carrier=aaa
（文件名序首）；manifest 明列 main 在前、
runtime 在后 carrier 仍 runtime（精确名优先
于 manifest 序）；manifest 明列 aaa 在前、
runtime2 在后 carrier=aaa（明列序定首
chunk）；空 runtime+main carrier=runtime，
union+dispatcher 落空 chunk 文件，cc 按
link_order 链接运行 rc0 stdout ok；两空
chunk carrier=aaa dispatcher 空调用、定义
仅一份；Runtime+runtime+aaa carrier=runtime
（精确小写，Runtime 为普通 chunk）；单
runtime / 单 aaa 均 segment130 回退无
carrier 字段无 link_order；runtime.sa 为
symlink 指真文件 carrier=runtime；stem=
stream131_manifest carrier 文件
stream131_manifest.c 与 manifest.json 互异；
const chunk 形 hook 落各 chunk 文件、
dispatcher 仅 carrier 一份、union 定义
（sa_panic）仅 carrier 一份，cc 链接运行
rc0。runtime.sa 为目录时按段133口径忽略、
carrier 落首 chunk aaa；runtime.sa 为断链
symlink rc1 指名路径且 out_dir 未建（响亮，
登记不改）。

缺陷一（manifest 存在静默翻转 carrier）：
无 manifest 时 runtime2+aaa carrier=runtime2
（runtime* 前缀排序抢首），runtime-bar+
runtime-foo+aaa carrier=runtime-bar；但只要
manifest.json 存在——哪怕垃圾内容、哪怕只有
segments/inits 无 .sa 名——未列名改 plain
文件名序，同一组 chunk carrier 静默翻为
aaa。加一份与 chunk 序无关的 manifest 就把
union+dispatcher 搬到另一 chunk 文件，无
任何提示；且与段130自述「文件名序 runtime
优先」不一致（manifest 分支 rest 未用该
序）。manifest 明列序定首 chunk 是明示意图
须保留，翻转只发生在未列名排序两分支不
一致。

缺陷二（重复登记双调双链）：segments=
[main,main,runtime] 时 segments_match=true，
link_order main.c/main shard 各两行，
dispatcher 对 sa_reg_init__main 声明+调用
两次（const 形实测 hooks 列表含重复名）；
inits=[main,main,runtime] 同形双调。重复
登记静默致 init 双跑、TU 双链，carrier
dispatcher 与 link_order 均无去重兜底。

登记不改（属后续清单项）：carrier stem 含
引号 a"b 时 manifest JSON 损坏、carrier 值
读回截断，反斜杠 stem JSON 读回变控制字符
与 link_order 文件不一致（manifest 字段
项）；manifest chunk 表 carrier 的 c_bytes
只计 shard 不计 <carrier>.c 本身（空
carrier 记 0、总 c_bytes 含之，字段项）；
同 out_dir 换 chunk 集重跑旧 carrier 文件
残留带 dispatcher，glob *.c 消费者见双
sa_reg_init（段133 stale 口径）；两 chunk
同 @main 双 main 定义链接期才爆（chunk
契约面）；dispatcher 调用序随 segments/
inits、carrier hook 不必首调（dispatcher
项）；hook 命名（hook 项）。

## 契约设计（真实现）

单一真相源 lib/emit_c.ml：
stream131_carrier_runtime_stem = "runtime" +
stream131_carrier_of_stems（精确小写 runtime
在 stems 中则 carrier=runtime，否则 stems
首个；空表响亮 Emit_error，调用方多 chunk
保证非空）+ 契约注释（选择规则/首 chunk
定义=chunk 序首个，chunk 序构成/segments-
inits 不影响选择/carrier 文件构成与最后
写/恰一份 dispatcher 与 union/link_order
首行与 manifest carrier 一致/空 carrier
合法/单 chunk 无 carrier 回退后续项/
runtime.sa 目录忽略与断链响亮沿段133）。
staged 内联选择改调用该函数，合法产物逐
字节不变。bin/main.ml 零改、lib/compile.ml
diff0。

缺陷一闭合：stream130_chunk_names 两分支
共用同一比较器 stream130_chunk_name_compare
（runtime* 前缀优先、其后文件名序），
manifest 未列名 rest 亦用之。manifest 明列
序不变（明示首 chunk 仍定 carrier，精确
runtime 仍优先）；无 manifest 序不变；仅
「manifest 存在但未列全 + 未列名含 runtime*
chunk」形 chunk 序与段130自述口径对齐，
carrier 不再因 manifest 存在翻转。此形
chunk_json 序/link 尾序/dispatcher 尾序随
序对齐（union 集合不变，同名异文冲突保
首份的「首」随序，conflicts 登记不变）；
stream130 同函数同受益，默认路径不进此
函数零变化。

缺陷二闭合：segment_order 与 dispatcher
调用表按首次出现去重
（stream131_dedup_first）；manifest
inits/segments 原文登记与 match 标志不变，
hooks/link_order/dispatcher 每名至多一次，
carrier 在 link_order 恰一次且居首。无
重复登记的合法形逐字节不变。

不切流式默认（仍 shadow/env 门控）；held
（resweep99、residual11/21/24/25、
inventory166/169）与 SAB、47 类型差不碰；
不合并 ruili-c。

## pin / 验证计划

新增 stream135 pin：carrier_rule_contract
（函数值+合法形 carrier/banner/dispatcher/
union 唯一/link 首/manifest 一致）；
carrier_first_chunk_order（无 runtime 首
chunk、runtime2 无 manifest 与垃圾/segments-
only manifest 同 carrier、manifest 明列序、
精确 runtime 优先 manifest 序）；
carrier_empty_and_case（空 runtime carrier
dispatcher 调 main hook、两空 chunk、大小写
精确）；carrier_no_duplicate_dispatch_link
（segments/inits 重复去重、link 无重复行）；
carrier_single_and_default（单 chunk 无
carrier、默认 emit 无 carrier banner）。
单跑 pin 先绿；probe 33 形复测产物 md5 与
改前比对（仅缺陷形 Z/AA/AE/AF/M/N 预期
变化，manifest vm_hwm 除外）；suite 分段 +
478 mismatch 复核；hello 默认 md5 同段134
c522e7de0392ba0f47aab8e55550d8fc。
