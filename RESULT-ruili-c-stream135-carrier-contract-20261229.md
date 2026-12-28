# RESULT ruili-c 段135 carrier 规则契约（2026-12-29）

依据 muse relay 104417：「00:00整点检查放行
派活：段134已完工8750195，不等入账裁定空转。
立即开段135清单下一项自选，真实现带测试，推后
报小节名与号；held与SAB不碰。——muse」
接口待裁清单（RESULT 段134 末尾）剩余 7 项
第一项 = carrier 规则（runtime 优先否则首
chunk）。基线 8750195，DESIGN checkpoint
512828d，实现 c5317ee，registry 7eebacf。

## probe：现形与缺陷（现读+实测 33 形）

carrier 选择现形 staged 内联一处
`if List.mem "runtime" stems then "runtime"
else List.hd stems`，无单一真相源、无契约
注释；bin/main.ml、lib/compile.ml 不涉。
stems 序 = stream130_chunk_names 序：manifest
存在时 manifest 内 .sa 出现序 + 未列名 plain
文件名序，无 manifest 时 runtime* 前缀优先 +
文件名序。carrier 文件最后写 = banner +
common include + 本 chunk local + runtime
union 全部 + hook 声明 + sa_reg_init
dispatcher；非 carrier 只 local 面；manifest
carrier 字段与 link_order 首行一致；
segments/inits 不影响选择；单 chunk 不选
carrier 委托 segment130。
合法实测保留：runtime+main carrier=runtime
（dispatcher/banner/sa_reg_init 定义与 union
仅 carrier 一份）；aaa+zzz carrier=aaa；
manifest 明列 main 前 runtime 后 carrier 仍
runtime；明列 aaa 前 runtime2 后 carrier=aaa；
空 runtime carrier=runtime，union+dispatcher
落空文件，cc 按 link_order 链接运行 rc0；
两空 chunk carrier=aaa dispatcher 空调用定义
一份；Runtime+runtime+aaa carrier=runtime
（精确小写）；单 chunk 回退无 carrier；
runtime.sa symlink 指真文件 carrier=runtime；
runtime.sa 目录忽略 carrier 落首 chunk；
断链 symlink rc1 指名路径 out_dir 未建。
缺陷一 manifest 存在静默翻转 carrier：无
manifest runtime2+aaa carrier=runtime2
（runtime* 排序抢首），runtime-bar+runtime-foo
+aaa carrier=runtime-bar；manifest.json 只要
存在（垃圾内容或只有 segments/inits）未列名
改 plain 序，同一组 chunk carrier 静默翻
aaa，union+dispatcher 搬文件无提示，且与
段130自述「文件名序 runtime 优先」不一致。
缺陷二重复登记双调双链：segments=
[main,main,runtime] 时 link_order main TU
两行、dispatcher 对 sa_reg_init__main 声明+
调用两次、hooks 含重复名；inits 重复同形。
登记不改：引号/反斜杠 carrier stem manifest
JSON 损坏读回截断（字段项）；carrier
c_bytes 只计 shard、空 carrier 记 0（字段
项）；换 chunk 集重跑旧 carrier 残留带
dispatcher（段133 stale 口径）；两 @main 双
定义链接期爆；dispatcher 调用序随 segments/
inits、carrier hook 不必首调（dispatcher 项）。

## 契约（真实现，c5317ee）

单一真相源 lib/emit_c.ml：
stream131_carrier_runtime_stem = "runtime" +
stream131_carrier_of_stems（精确小写 runtime
在 stems 中则 carrier 之，否则 chunk 序首
chunk；空表响亮 Emit_error）+ 契约注释
（选择规则/首 chunk 定义与 chunk 序构成/
segments-inits 不影响选择/carrier 文件构成
最后写/恰一份 dispatcher 与 union/link 首行
与 manifest carrier 一致且 link 恰一次/空
carrier 合法/单 chunk 无 carrier 回退后续
项/runtime.sa 目录忽略与断链响亮沿段133）。
staged 内联选择改调用该函数。
缺陷一闭合：stream130_chunk_names 两分支共用
stream130_chunk_name_compare（runtime* 优先后
文件名序），manifest 未列名 rest 亦用之；
明列序不变、精确 runtime 仍优先于 manifest
序；仅「manifest 存在未列全且未列名含
runtime*」形 chunk 序对齐段130自述，carrier
不再因 manifest 存在翻转（stream130 同函数
受益，默认路径不进此函数）。缺陷二闭合：
segment_order 与 dispatcher 表
stream131_dedup_first 首次去重；manifest
inits/segments 原文与 match 标志不变，hooks/
link_order/dispatcher 每名至多一次。
bin/main.ml 零改，lib/compile.ml diff0；
流式仍 shadow/env 门控，不切默认。

## bin 级复测 / 等价核

probe 33 形复测产物 md5 与改前比对 225+57
份（manifest vm_hwm 除外）：无 manifest、
manifest 列全及无重复登记合法形逐字节不变；
差异仅变化形 Z/AA（垃圾/segments-only
manifest carrier aaa->runtime2，banner+union
搬家）、F（link 尾序 runtime2 前移）、M/N/O
（chunk 序 runtime 前移，common 头/union 片序
与 chunk_list 序对齐）、AE/AF（重复声明/调用/
link 行删除）与 AI（片序对齐）。段134头二
进制对照等价核：变化文件排序行集等价，除
Z/AA carrier banner+union 搬家与 AE/AF 重复
行删除；manifest 差异仅 carrier/chunk_list
序/hooks 去重/link 去重；cc 按 link_order
链接运行均 rc0，stdout 同改前（ok/空）。
hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段134。
语料 478 四模式 1452 份 md5 + dual 逐例同
段134 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream135 5 名（carrier_rule_contract：
函数值+空表响亮+合法形 banner/dispatcher/
union 唯一/link 首/manifest 一致；
carrier_first_chunk_order：aaa 首 chunk、
runtime2 无 manifest/垃圾/segments-only
manifest 同 carrier、明列序定首、精确
runtime 优先明列序、未列名 runtime* 前移；
carrier_empty_and_case：空 runtime dispatcher
调 main hook、两空 chunk、大小写精确；
carrier_no_duplicate_dispatch_link：segments/
inits 重复原文登记但 hooks/dispatcher/link
去重；carrier_single_and_default：单 chunk
无 carrier、默认无 banner），A4 含 5 名全 ok。
suite 分段 2673/0/0 非 full（基线 2668 +5；
A450+450+450+884=2234/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A1/A3/
B/尾日志 md5 同段134
9d453a81/234c347d/c6cf2b7d/e8e34230，A2
1ffaca1d 同段133口径无 flake，A4 a56e9cc0
含 stream135 5 名；test_sci.ml 还原 pin 版
md5 7956cc93；TMPDIR 落 .tmp/stream135/
tmpdir）。
478 全扫 match345/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout10，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match348/timeout7，
同段134 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 173->174 末条
stream135-carrier-contract ruling104417；
evidence 9 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
41c505b8e3194b12f56fa8d503b1bb6028e2250ab
897896a5d1172bcb589adf9。

## 冻结面

相对 8750195：lib/emit_c.ml +131/-43（carrier
单一真相源+契约注释+chunk 序比较器+去重
接线，emit 逻辑其余零改）、test/test_sci.ml
+254（pin 5 名）；bin/main.ml、lib/compile.ml
diff0。其余为 DESIGN/RESULT/registry/
evidence/harness 同步。

## 接口待裁清单（剩余 6 项，原样登记）

carrier 规则本段定版（如上）。剩余：hook
命名 sa_reg_init__<stem>、dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（接口待裁如
上）；manifest 引号 stem JSON 损坏、carrier
c_bytes 只计 shard 登记待 manifest 字段项；
held（resweep99、residual11/21/24/25、
inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
