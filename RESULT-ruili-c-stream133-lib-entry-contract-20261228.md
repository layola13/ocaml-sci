# RESULT ruili-c 段133 lib 入口契约（2026-12-28）

依据 muse relay 104019：「段132入账a00cdc3
suite2660,下一段清单第二项自选推进。——muse」
接口待裁清单（RESULT 段132 第131-141行）剩余
第一项 = lib 入口 emit_c_stream131_dir。
基线 a00cdc3，DESIGN checkpoint 6aff387，
实现 4290716，registry 9e1c7e8。

## probe：现形与缺陷（现读+实测）

签名（lib/emit_c.ml，无 .mli）：
`shrink:bool -> constpool:bool -> dir:string ->
out_dir:string -> string`。调用点全集：
bin/main.ml do_build_c 一处（env 门控
Stream131，Emit_error -> exit 1，manifest 打
stdout）、test stream131 pin 两处；lib 内无
调用，lib/compile.ml 不涉。dir 顶层非目录
`.sa` 为 chunk（子目录 x.sa/.SA/其他文件
忽略，空 chunk 合法），manifest.json 可选；
out_dir 单层 mkdir 或复用，stale 不动同名
覆盖，dir=out_dir 允许；返回 manifest JSON
同文落盘；多 chunk 产物每 chunk `<stem>.c`
+ shard + sa_stream131_common.h +
stream131_link_order.txt +
stream131_manifest.json（最后写），单 chunk
委托 stream130。

实测缺陷（段132头二进制，131=1）：dir 不
存在/是文件/空/无 .sa 已 Emit_error rc1 且
不建 out_dir；但 out_dir 父缺失 Unix_error
未捕获 Fatal rc2，out_dir 普通文件 mkdir
EEXIST 被吞后 Sys_error rc1，坏第 3 chunk
Trap rc1 却留前两 chunk 半成品（无
manifest），x.sa + x_tu_0000.sa 时 shard
x_tu_0000.c 被 chunk 文件静默覆盖、
link_order 同名两行 rc0，空 stem `.sa` rc0
产 `.c`。a-b.sa + a_b.sa 小 chunk 无 hook
rc0（hooks[]），不可预拒 sanitize 同形；
manifest.json 损坏静默当无（字段项后续）。

## 契约（真实现，4290716，不改名不改签名）

单一真相源 lib/emit_c.ml 入口契约注释 +
校验 + staging；bin/main.ml 零改，
lib/compile.ml diff0，emit 逻辑零改，合法
产物字节零变化。

非法形固定序响亮 Emit_error，且不建
out_dir、不产任何文件：dir 非目录；无 .sa
chunk；空 stem；shard 名碰撞（一 stem 等于
另一 stem ^ "_tu_" ^ 至少 4 位数字）；out_dir
空、已存在非目录、或父非既有目录（单层
mkdir 语义登记，不递归建）。

失败原子性：emit 写 out_dir 内 staging 子
目录 `.stream131-staging-<pid>`，成功后
rename 入位、manifest 最后作提交标记；任一
异常删 staging 后原样重抛（Trap/Emit_error/
Sys_error 类型与消息不变，bin rc 口径不变），
本次新建的空 out_dir 一并移除，失败时
out_dir 保持调用前状态（stale/旧产物不动）。
单 chunk 委托 stream130 同经 staging，产物
逐字节不变，仅补失败原子性（回退形状仍
清单后续项）。sanitize 同形只在两 chunk
真发 hook 时走原 hook 碰撞 Emit_error，
由 staging 清理兜底。流式仍 shadow，不切
默认。

## bin 级复测 / 等价核

合法 2 chunk rc0 产物 9 文件逐字节同 probe
（manifest 仅 vm_hwm_kb 变）；nodir/文件
dir/空/无 .sa/out_dir 文件/out_dir 父缺失/
空 stem/shard 碰撞全 rc1 Emit_error 指名且
out_dir 未建；坏 chunk rc1 Trap
error[ForbiddenSyntax] 且 out_dir 未建（旧：
半成品）；a-b/a_b、空 chunk、dir=out_dir
rc0；stale 保留。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 同段132；
hello 单 chunk segment130，c md5 同默认。
合成 3 chunk c_bytes 45610、header 7850、
union 85 定义/27313B、deduped 232、
conflicts 空，同段132，cc 按 link_order
链接运行 rc0 stdout「mid\nok\n」。
语料 478 四模式 1452 份 md5 + dual 逐例同
段132 final diffs0；fam_aligned
94388/94606 uncovered218；默认 17616826、
逃生 32390255、shrink_only 17620004、
pool_only 32385693。

## pin / suite / 478 / registry

pin stream133 4 名（entry_legal_products：
产物集 9 文件精确 + manifest 返回同文件 +
无 staging 残留；entry_illegal_loud_no_products：
9 非法形逐个 Emit_error 且 out_dir 未建/
文件不变；entry_failure_atomic：坏 chunk
Trap 重抛、既有 stale+旧 manifest 原样、
新建 out_dir 移除；entry_default_zero_change），
A4 含 4 名全 ok。
suite 分段 2664/0/0 非 full（基线 2660 +4；
A450+450+450+875=2225/0，B426/0，尾13/0，
67 调用恰覆盖一次，stdin</dev/null；A1/A2/
A3/B/尾日志 md5 同段132 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4 f3aafb91 含
stream133 4 名；test_sci.ml 还原 pin 版 md5
f32ae536；TMPDIR 落 .tmp/stream133/tmpdir）。
478 全扫 match343/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout12，
silent0；timeout 中 5 例单跑 30s interp/C
rc0 stdout 同（29755ec96b/9167d8f1f9/
e4bc24474d/acfa451075/ad9bab9cfa），有效
口径 match348/timeout7，同段132 有效口径。
registry entries/candidates/tombstones
23/0/18 不变，change_log 171->172 末条
stream133-lib-entry-contract ruling104019；
evidence 11 行；validate violations 空、
generate 后 check-view diffs 空、gate
--expect 23,0,18 ok，registry_sha256
3259b4549c5ca5ed0afeda477a40ce78b39a74c2e
b2ba3abf57bde437e34d733。

## 冻结面

相对 a00cdc3：lib/emit_c.ml +215/-2（入口
契约注释+校验+staging 包装，emit 逻辑零
改）、test/test_sci.ml +179（pin 4 名）；
bin/main.ml、lib/compile.ml diff0。其余为
DESIGN/RESULT/registry/evidence/harness 同步。

## 接口待裁清单（剩余 8 项，原样登记）

lib 入口 emit_c_stream131_dir 契约本段定版
（如上）。剩余：common 头名
sa_stream131_common.h、carrier 规则
（runtime 优先否则首 chunk）、hook 命名
sa_reg_init__<stem>、dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；
47 pin 类型差待 BEAR；流式未切默认（接口
待裁如上）；manifest.json 损坏静默当无
登记待 manifest 字段项；held（resweep99、
residual11/21/24/25、inventory166/169）与
SAB 未动；不合并 ruili-c；不推送不发 relay
不改水位/memory，待 watch 核推回读。
