# RESULT ruili-c 段141 单 chunk 回退契约（2026-12-29）

依据 muse relay 104752：「段140入账。段141自选
清单最后一项单chunk回退，真实现带测试推后报号，
流式默认等裁定不自切。」接口待裁清单
（RESULT 段140 末尾）剩余 1 项 = 单 chunk
回退。基线 047faa3，DESIGN checkpoint
6572521，实现 06dd1e5，registry cc639ce。

## probe：现形与缺陷（现读+实测 66 形+5 核）

判定散三处：入口 List.length>1 决定
link_order stem 校验与 inits/segments 抽取
校验，staged 体 =1 委托 emit_c_stream130_
dir，无谓词无契约注释；130 manifest 两处
内联 Printf、chunk 名未转义，tu manifest
原样拼名。bin/main.ml、lib/compile.ml 不涉。
合法恒：恰 1 个顶层非目录 .sa 时回退段130
形——<stem>.c（分片时加 tu shard/header/
tu manifest）+ stream130_manifest.json，
segment130/chunks1，stdout=manifest 文件
字节，hook 原名 sa_reg_init 或无，无
carrier/改名/dispatcher/公共头/link_order/
131 manifest；字段 8 顶层（含 chunk_list，
前段 7 口径不含之）+chunk 5 字段，c_bytes
计全部 emit_c_files_opt 产物含 tu manifest
不含 130 manifest，vm_hwm 唯一抖动。250/
256 worker 单文件、257 起 2 shard
c_files6，300 worker+main 被剪单文件；
runtime/产品名/shard 形/空格/café 等特殊
stem 照常不撞；manifest 合法/未知/畸形/
垃圾/BOM/为目录全部不读两表产物不变
（段139/140 pin 定版忽略，无排序产物可
损坏），换行/CR stem 照常，子目录 .sa 与
.SA 忽略，空 stem/零 chunk/源 cap 响亮，
产品目录占位/坏 chunk 旧产物不动，陈旧
131 产物不删不改，dir=out_dir 照常。等价：
main.c 与 130 直入、与默认同源逐字节同
（无 foreign）；foreign 发外部声明无 weak
stub（默认发 stub，段130 语义）；shrink/
constpool 透传，SINGLE_TU/TU_FUNCS 经文件
集 API 单 chunk 生效、多 chunk 硬 cap256
不读；双 env 131 胜仍 130 形；默认目录
响亮。cc 链接运行 rc0 17 形。
缺陷：130 manifest chunk 名未转义——tab/
引号/换行/CR/控制字符 stem JSON 解析
损坏，反斜杠解析成退格被改（段138/139
残差）；分片 tu manifest 同病（runtime/
shard/header/compile_files），共用模板
默认多 TU 同病。均 rc0 静默发出损坏
manifest。

## 契约（真实现，06dd1e5）

单一真相源 lib/emit_c.ml：
stream131_single_chunk 谓词+契约注释
（判定/委托段130/产物集/无 carrier-改名-
dispatcher-公共头-link_order-131 manifest/
账目/两表与 link stem 不校验理由/foreign
差异/分片与 TU 环境面/原子性/空 stem 零
chunk 响亮）；stream130_manifest_name/
fields（8 名序）/chunk_fields（5 名序）/
text/chunk_text，chunk 名 JSON 转义；
转义上移共用 stream_json_escape，
stream131_json_escape 保留别名，tu
manifest 四处改走转义。入口/staged 改走
谓词，段131/133/137 注释待裁清单删单
chunk 回退一项（清单归零），段130 头
注释 manifest 字段改注段141 定版。
bin/main.ml 零改，lib/compile.ml diff0；
流式仍 shadow/env 门控，不切默认。合法
形逐字节不变，仅此前 manifest 损坏/值
被改形变可解析保真。

## bin 级复测 / 等价核

probe 66 形复测：改前/改后各 202 份
产物，raw diffs 61 全 manifest，vm_hwm
归一化 diffs 14 全转义形 manifest（11 份
130 + 3 份 tu，c_bytes 随转义后 tu
manifest 长度），非 manifest diffs0；
转义形 manifest 改后均可 JSON 解析、chunk/
runtime/file/header 值保真；cc 链接运行
rc0 17 形同改前。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段140。
语料 478 四模式 1452 份 md5 + dual 逐例
同段140 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream141 5 名（single_fallback_shape：
谓词+字段表/文本定值+产物集/原名 hook/
账目；single_fallback_equivalence：131 单
=130 直入=默认字节、foreign 外部声明无
stub；single_fallback_manifest_escape：
引号/反斜杠/tab/换行 130 manifest 转义+
大引号 tu manifest 转义；single_fallback_
ignored_lists：畸形表/换行 stem/runtime
stem/空 chunk/子目录 .sa/manifest 为
目录；single_fallback_atomicity：产品目录
占位/坏 chunk 旧产物不动、空 stem 响亮
无产物、默认无），先 gate 范围 1800-2200
单跑 401/0 含 5 名，A4 含 5 名全 ok。
suite 分段 2703/0/0 非 full（基线 2698 +5；
A450+450+450+914=2264/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A 链
首跑外层 540s 中断于 A3，test_sci.ml 暂留
门控版，已 git checkout 还原 md5 核对后
A3/A4 分开重跑定版；A1/A2/A3/B/尾日志
md5 同段140 9d453a81/1ffaca1d/234c347d/
c6cf2b7d/e8e34230，A4 49aee01c 含
stream141 5 名；test_sci.ml 还原 pin 版
md5 8420bdc4；TMPDIR 落 .tmp/stream141/
tmpdir）。
478 全扫 match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；timeout 中 3 例单跑 30s interp/C
rc0 stdout 同（e4bc24474d/acfa451075/
ad9bab9cfa），有效口径 match347/timeout8，
同段140；b035b476ae thr_sig interp 30s
仍 timeout、C rc8 stdout 同 1 字节，时序
抖动（语料 md5 不变）。
registry entries/candidates/tombstones
23/0/18 不变，change_log 179->180 末条
stream141-single-chunk-fallback-contract
ruling104752；evidence 9 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
2f449e492de3c972b1d09ef25bb90103e319d40
ad0149e204ce7c4e54270ae63。

## 冻结面

相对 047faa3：lib/emit_c.ml +188/-54
（单 chunk 谓词+130 manifest 真相源+转义
共用与 tu manifest 转义+接线，emit 逻辑
其余零改）、test/test_sci.ml +319（pin 5
名）；bin/main.ml、lib/compile.ml diff0。
其余为 DESIGN/RESULT/registry/evidence/
harness 同步。

## 接口待裁清单（剩余 0 项）

单 chunk 回退本段定版（如上），清单归零。
流式默认仍等裁定，不自切。

## 残差

刀五仍未做；fam_uncovered 218 不变；47 pin
类型差待 BEAR；流式未切默认（清单已归零，
切默认等裁定）；引号 stem shard include
损坏、数字首 stem shard guard（段128
邻面）、130 直入入口原子性/空 stem 登记
不改；held（resweep99、residual11/21/24/
25、inventory166/169）与 SAB 未动；不合并
ruili-c；不推送不发 relay 不改水位/memory，
待 watch 核推回读。
