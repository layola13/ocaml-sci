# DESIGN ruili-c 段133 lib 入口 emit_c_stream131_dir 契约（2026-12-28）

依据 muse relay 104019：「段132入账a00cdc3
suite2660,下一段清单第二项自选推进。——muse」
接口待裁清单（RESULT 段132 第131-141行）剩余
第一项 = lib 入口 emit_c_stream131_dir。
基线 a00cdc3（段132头），suite2660/0/0 分段，
478 mismatch0，fam94388/94606 uncovered218，
change_log171。

## probe 现读

签名（lib/emit_c.ml:68127，无 .mli）：

    val emit_c_stream131_dir :
      shrink:bool -> constpool:bool ->
      dir:string -> out_dir:string -> string

调用点全集（grep lib/bin/test）：bin/main.ml
do_build_c 一处（env 门控 Stream131 时
~dir:path ~out_dir:out，out 缺省 path^".stream131"，
捕获 Emit_error -> `error: build-c stream131:`
exit 1，manifest 打 stdout）；test/test_sci.ml
stream131 pin 2 处（3 chunk + 单 chunk）。
lib 内无调用；lib/compile.ml 不涉。

入参语义现行：dir = chunk 目录，顶层非目录
`.sa` 文件为 chunk（子目录 `x.sa`、大写 `.SA`、
非 .sa 文件忽略），manifest.json 可选（chunk
序/inits/segments，字段契约属清单后续项）；
shrink/constpool 透传 emit；out_dir 缺失则
mkdir 0o755（单层），已存在则复用。
返回值 = manifest JSON 文本（多 chunk
segment131 / 单 chunk 回退 segment130），同文
写 out_dir/stream131_manifest.json（单 chunk
为 stream130_manifest.json）。
产物集（多 chunk）：每 chunk `<stem>.c` +
`<stem>_tu_NNNN.c` / `<stem>_tu_hNNNN.h` shard、
sa_stream131_common.h、stream131_link_order.txt、
stream131_manifest.json（最后写）。
与 stream130 关系：单 chunk 逐字节委托
emit_c_stream130_dir；多 chunk 复用其定序/
foreign 扫描/stream130_active 链接面。
默认路径不经此入口（env 门控段132已定版），
hello 默认 md5 c522e7de0392ba0f47aab8e55550d8fc。

## probe 实测（段132头二进制，131=1）

合法 2 chunk：rc0，产物 9 文件如上，manifest
stdout segment131 carrier runtime hooks[]。
单 chunk：rc0 segment130 产物 runtime.c +
stream130_manifest.json。
已响亮且不建 out_dir：dir 不存在 / dir 是文件
（Emit_error `stream131: '...' is not a chunk
directory` rc1）；空目录 / 无 .sa（子目录 x.sa
+ UP.SA + readme 仍无 chunk，`no .sa chunks`
rc1）。
缺陷（静默/半成品/崩溃）：
1. out_dir 父目录缺失：Unix.Unix_error ENOENT
   未捕获，Fatal error rc2（bin 只捕获
   Emit_error/Sys_error/Trap）。
2. out_dir 是普通文件：mkdir EEXIST 被吞，
   首写 Sys_error Not a directory rc1（消息
   不指 out_dir 本身）。
3. 坏 chunk（第 3 个 parse 失败）：Trap
   error[ForbiddenSyntax] rc1，但前两 chunk
   shard/main.c 已落 out_dir 半成品，无
   common/link/manifest。
4. shard 名静默覆盖：chunk x.sa + x_tu_0000.sa，
   x 的 shard x_tu_0000.c 被后者 chunk 文件
   覆盖，link_order 同名两行，rc0 静默丢产物。
5. 空 stem：chunk `.sa` rc0，产物 `.c` +
   `_tu_0000.c`，hook 形 sa_reg_init__。
现行合法须保留：a-b.sa + a_b.sa（sanitize 同
形）小 chunk 无 hook 时 rc0 正常（hooks[]），
不可预拒 sanitize 同形；空 .sa chunk（0 insts）
rc0；dir=out_dir rc0 产物落 chunk 目录；
out_dir 既有 stale 文件不动、同名覆盖；
manifest.json 损坏静默当无（字段项后续裁，
本段只登记不改）。

## 契约设计（不改名不改签名）

单一真相源：lib/emit_c.ml 入口上方契约注释
（签名/入参/产物/返回值/异常/失败原子性），
校验与原子落盘在入口内真实现，bin 不改或仅
注释，lib/compile.ml diff0，emit 逻辑零改，
产物字节零变化（合法形）。

入参校验（顺序固定，任一非法 Emit_error 响亮，
且不建 out_dir、不产任何文件）：
1. dir 存在且为目录（现行消息不变）。
2. 至少一个顶层 .sa chunk（现行消息不变）。
3. 每 chunk stem 非空（`.sa` 拒，消息指名）；
   无 shard 名碰撞：任一 stem 不得等于另一
   stem ^ "_tu_" ^ 至少 4 位数字（shard .c
   名形；消息指两 stem）。
4. out_dir 形：已存在须为目录；不存在时父
   目录须存在且为目录（单层 mkdir 语义登记，
   不递归建）。消息指 out_dir。
校验全过后才 mkdir out_dir（Unix_error 转
Emit_error）；emit 全程写 out_dir 内 staging
子目录 `.stream131-staging-<pid>`，成功后逐
文件 rename 入 out_dir（manifest 最后 =
提交标记），删 staging；任一异常删 staging
全部文件并原样重抛（Trap/Sys_error/Emit_error
类型与消息不变，bin rc 口径不变），本次新建
的空 out_dir 一并移除。失败时 out_dir 保持
调用前状态（既有产物/stale 不动）。单 chunk
委托 stream130 同样经 staging（产物逐字节
不变，仅失败原子性补齐；回退形状本身仍属
清单后续项）。hook 名碰撞等 emit 期错误由
staging 清理兜底，不预拒 sanitize 同形。

登记不改：manifest 损坏静默、stale 文件不动、
dir=out_dir 允许、空 chunk 合法、chunk 序/
carrier/hook/dispatcher/manifest 字段/
link_order/inits-segments/单 chunk 回退形状
仍清单后续项原样登记。不切流式默认；
held/SAB/47 类型差不碰。

## pin / 验证计划

新增 stream133 pin：合法形产物集+manifest
返回、非法形逐个响亮且 out_dir 未建/无半成品
（nodir/文件 dir/空/无 chunk/空 stem/shard
碰撞/out_dir 文件/out_dir 父缺失）、坏 chunk
失败后 out_dir 无半成品且既有 stale 不动、
默认零变化（emit_c_opt 字节不变形）。
单跑 pin 先绿，suite 分段 + 478 mismatch
复核，hello 默认 md5 同段132，合成 chunk
产物 md5/c_bytes 同 probe 前。
