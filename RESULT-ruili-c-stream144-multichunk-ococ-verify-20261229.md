# RESULT ruili-c 段144 多 chunk ococ 全量验真（2026-12-29）

依据 muse relay 105022：「段143入账。段144
多chunk ococ验真实现带测试推报号,仍不切
默认。」基线段143头
af0183af1b30620c57ac6507ad42e9988bdf7065，
DESIGN checkpoint 0ca414c，实现+pin+gate
faf17f1，pin 修正 74177e4，registry
c462817。流式仍 shadow/env 门控，未切默认；
held（resweep99、inventory166/169、
residual11/21/24/25）、SAB、47 类型差未动；
不合并 ruili-c。

## 输入与发射

units ~/workspace/komodo-c-chain-20261228/
out/ococ194-lset.units 373 份 .sa，src
166895318B，insts 5289363；整 SA
161854581B，extern130。工具
tools/stream144_ococ_gate.py（可复跑、断点
续跑，staging .tmp/stream144/ 不提交产物）。

STREAM131 发射 rc0，墙钟 309.04s，峰值 RSS
414928KB，stdout/stderr 空（段143 静默）；
产物 1802 文件，C 1086 份，总 535858388B；
manifest chunks373、carrier runtime、
c_bytes 535754296、header 4048750、
union_defs 492、union_bytes 188962、
deduped_pieces 111522、conflicts []、
hooks 371、link_order 1086、缺失 []。

## 验真发现三真缺陷（红→绿）

1. vtable foreign 槽位裸名：@const vtable
   槽位命名 body-less @export 时发裸名，
   引用 chunk 未声明，38 份 part chunk
   （Cli/Codemode_exec/Config_load/
   Generate_ops/Runner_provider/Server_gap/
   Server_handlers/Tui_app/Tui_dialog/
   Tui_message/Tui_pixel/Tui_wiring/
   Unicode_norm 各 part）cc 失败 1047/1085。
   修：槽位用 extern_c_name，与 foreign
   原型/调用点同 sa_<name>；默认/单 chunk
   extern_c_name=裸名不变。改后文件恰
   38 part C + common header + manifest，
   重编 1085/1085 ok。
2. plain provider 链接/根：runtime chunk
   184 个 sa_ocaml_* 普通（非 @export）
   定义被用户 chunk foreign 声明，却
   static 或被 per-chunk shrink 剪掉，nm
   未满足 184。修：stream130_providers
   全 chunk foreign 名并集（驱动发射前
   设置），provider 定义外部链接 + shrink
   根（原型/定义/seg79/shadow125/prepare
   五处同判），仅多 chunk；单 chunk 并集
   置空。
3. 重复 @const 强符号：part chunk 共享
   字符串池，1950 个 sa_const_* 在多
   chunk 强定义（体相同），多 TU 外部化
   后链接碰撞，nm dup_strong 1950。修：
   stream130 激活时 const 定义 SA_WEAK
   合并（vtable/large/空/普通四形同
   const_linkage），默认/单 chunk static
   字节不变。

synthetic（gate synthetic，STREAM130/131
各形）：provider/vtable_provider/
plain_provider/const_dup 发射 rc0、链接
rc0、运行 rc0；no_provider/
vtable_no_provider 链接 rc1 undefined
sa_rt_add（无 stub 形守段143 裁定）。

## 全量编译/符号/链接/运行

编译 cc -std=c99 -O0 -c 按 link_order
1086/1086 ok，fail []，.o 总 336268496B，
jobs2 分批断点续跑（-O0 验编译/链接/运行
面，不宣称 -O1 性能）。

nm 对账：objs1086、defined38042、
weak_defined81661、undefined119339、
未满足 111 全 libc/libm/pthread/GOT
（malloc/free/memcpy/pthread_create/
__stack_chk_fail/_GLOBAL_OFFSET_TABLE_
等），零 sa_* 名；dup_strong 0；main 强
定义。extern130：weak_def 122（carrier
weak stub）、strong_def 3、undefined_only
5（memcmp/memmove/memset/mmap/mprotect，
libc 满足）、absent 0。

全量链接 cc 全部 .o -lm -lpthread -ldl
rc0，墙钟 16.15s，峰值 RSS 624248KB，
二进制 208219368B，stderr 空。抽掉
provider runtime_tu_0000.o 链接 rc1，
undefined sa_ocaml_lit_string_h/
sa_ocaml_modify_st/sa_ocaml_run_bounce
等，provider 面成立。

运行（timeout 30s，stdin /dev/null）：
--version rc1 墙钟 0.46s、--help rc1 墙钟
0.16s，stdout 均空，stderr 原文同：
「sa: unimplemented extern sa_fd_read
(weak stub; link the sa_std runtime to
override)」。extern130 系 runtime-prelude
@extern sa_* 运行时名，units373 无
provider chunk，carrier 按段115 发 weak
stub，启动先撞 sa_fd_read，未达
--version/--help 处理。如实登记，非通过；
剩余缺口为 sa_std 运行时链接裁定（补
provider chunk 或 core 真定义面），不在
本段发明语义。

## 默认对照

整 SA build-c rc1，stderr 原文：
161854581 bytes over 67108864-byte
source cap（SA_MAX_SOURCE_BYTES）；
units 目录无 env rc1「Is a directory」。
不抬 cap、不切默认。hello 默认与
STREAM131 单 chunk 同 md5
c522e7de0392ba0f47aab8e55550d8fc
35049B，cc rc0、运行 rc0、stdout
「hello, saasm」，streaming stdout/
stderr 空、manifest 文件在。

## pin / suite / 478 / registry

pin stream144 5 名紧随 stream143：
vtable_foreign_slot、vtable_foreign_
no_provider、vtable_single_chunk_default
（单 chunk 裸名槽位 + SA_WEAK 类型签名
stub，段143 默认形）、plain_provider_
linkage、const_dup_weak。先范围
1950-2100 单跑 151/0 含 5 名，A4 含
5 名全 ok（首跑单 chunk 断言误写
uint64_t 签名致 1 FAIL，亲核产物为
SA_WEAK int64_t rt_add(int64_t sa_p0
后修正 74177e4，范围与 A4 重跑全绿）。

suite 分段 2716/0/0 非 full（基线
2711+5；A450+450+450+927=2277/0，
B426/0，尾13/0，67 调用恰覆盖一次，
stdin</dev/null，TMPDIR 落
.tmp/stream144/tmpdir；A1/A2/A3/B/尾
日志 md5 同段143 9d453a81/1ffaca1d/
234c347d/c6cf2b7d/e8e34230，A4
a78e0f19 含 stream144 5 名；内存紧
A 段分四次调用各 <10 分钟）。

478 四模式 1452 份 md5 + dual 逐例同
段143 final diffs0；fam_aligned
94388/94606 uncovered218；默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693，默认与
单 chunk 字节不变。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；单跑 30s 四例解决
（29755ec96b/acfa451075/ad9bab9cfa
interp/C rc0 stdout 同，e4bc24474d
interp rc0、C 重编运行 rc0「ok」），
有效口径 match348/timeout7 同段143；
b035b476ae thr_sig interp 30s 仍
timeout、C rc8 stdout 同 1 字节。

registry entries/candidates/tombstones
23/0/18 不变，change_log 182->183 末条
stream144-multichunk-ococ-verify
ruling105022；evidence 12 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
b95e9cf1b6c98ed2b2711d0082c4b05c97b6c7e
24809dabedf694b1d1d1c0b6b。

## 冻结面

相对 af0183a：lib/emit_c.ml +88/-13
（stream130_providers/const_linkage/
vtable extern_c_name 三处，全门控多
chunk stream130_active；默认/单 chunk
字节不变由 478 diffs0 + hello md5
证明）；bin/main.ml diff0；
lib/compile.ml diff0。其余 test pin、
gate 工具、DESIGN/RESULT/registry/
evidence/harness 同步。

## 结论

多 chunk ococ 验真关闭：units373
STREAM131 全量发射、cc -O0 编译
1086/1086、nm 未满足仅 libc 面、
dup_strong 0、全量链接 rc0，三真缺陷
（vtable 槽位、plain provider、重复
const）修复带 pin。剩余缺口：ococ194
运行撞 extern130 weak stub sa_fd_read
（units 无 sa_* 运行时 provider，
--version/--help rc1 原文登记），待
sa_std 运行时链接裁定；流式仍 shadow/
env 门控，未切默认。fam_uncovered218、
47 类型差、刀五与切默认正交登记不变。
held 与 SAB 未动；不合并 ruili-c；
不推送不发 relay 不改水位/memory，
待 watch 核推回读。
