# RESULT ruili-c 段145 sa_std runtime provider chunk（2026-12-29）

依据 muse relay 105207：「段144入账。裁定:做
sa_std runtime provider chunk段145,目标
--version真跑通,真实现带测试推报号,不切
默认。」muse 105411：「BEAR确认段144全量
链接1086/1086。seg145 runtime继续。」
基线段144头 c4ed7e2，DESIGN checkpoint
0651171，实现+pin+gate 3cead1d，arity 修正
ae5f019，bear fd-handle shape overrides
b506d0c，registry 54a106a。流式仍
shadow/env 门控，未切默认；held
（resweep99、inventory166/169、
residual11/21/24/25）、SAB、47 类型差未动；
不合并 ruili-c。

## 实现

段144 probe：extern130 中 82 名 core 真定义、
8 名 libm、3 名 builtin、5 名 libc，真缺口
恰 31 名 weak stub（sa_access/alarm/chmod/
dup2/fchmod/fcntl/fd_close/fd_read/fstat/
ioctl/lstat/pipe/pty_master_fd/
pty_spawn_cwd/signal_default/ignore/watch/
stat/term_restore_install/set_active/
thr_detach/exit/unix_execve/fork/getpgid/
getsid/kill/lockf/setpgid/setsid/waitpid）。
pty handle 表、signal pending mask、thr 表
都在 carrier union static 面，故 provider
落 carrier union，不加新文件。

lib/emit_c.ml：stream145_provider_active
仅 stream131 多 chunk staged 发射期间置
true，发射后复位（含异常路径）；31 名真
POSIX 定义强符号、union 按名去重，arity
不符回落 weak stub 响亮，未知 extern 仍
weak stub（守段143 裁定）；fs/term/epoll
core 名 bear fd-handle shape overrides 仅
provider 模式。单 chunk fallback、
stream130、默认路径永不置，字节不变
（478 diffs0 + hello md5 证明）。
bin/main.ml、lib/compile.ml diff0。

## ococ194 全量重验

units373（src 166895318B，insts 5289363），
工具 tools/stream145_ococ_gate.py，staging
.tmp/stream145/ 不提交产物。

STREAM131 发射 rc0，墙钟 307.73s，峰值 RSS
429280KB，stdout/stderr 空；产物 1802
文件，C 1086 份，总 535858586B；manifest
chunks373、carrier runtime、c_bytes
535754494、header 4049529、union_defs 495、
union_bytes 187023、deduped_pieces 111568、
conflicts []、hooks 371、link_order 1086、
缺失 []。对段144 同 1797 文件，改恰 5
（runtime.c、runtime_tu_h0000.h、
runtime_tu_h0001.h、sa_stream131_common.h、
stream131_manifest.json），复用 .o 1085。
carrier weak stub 原文 0。

编译 cc -std=c99 -O0 1086/1086 ok，fail []，
.o 总 336264208B。nm：objs1086、
defined38092、weak_defined81615、
undefined119349、未满足 121 全
libc/libm/pthread/GOT，零 sa_* 名；
dup_strong 0；main 强定义。extern130：
weak_def 76、strong_def 49、undefined_only
5（memcmp/memmove/memset/mmap/mprotect，
libc 满足）、absent 0。

全量链接 rc0，墙钟 10.75s，峰值 RSS
622852KB，二进制 208220096B，stderr 空。

运行（timeout 30s，stdin /dev/null）：
--version rc0 墙钟 3.97s，stdout 原文
「opencode v2.6.6」，stderr 空；
--help rc0 墙钟 2.18s，stdout 首行
「DESCRIPTION / OpenCode command line
interface (opencode-fast 0.1.194)」，stderr
空。终版二进制亲核复跑同（--version rc0
opencode v2.6.6，--help rc0）。段144 rc1
weak stub sa_fd_read 缺口关闭，目标达成。

## 默认对照 / synthetic

整 SA build-c rc1，stderr 原文 161854581
bytes over 67108864-byte source cap；units
目录无 env rc1「Is a directory」。不抬
cap、不切默认。hello 默认 md5
c522e7de0392ba0f47aab8e55550d8fc 35049B
同段144。

synthetic：provider/vtable_provider/
plain_provider/const_dup × STREAM130/131
发射/链接/运行 rc0；no_provider/
vtable_no_provider 链接 rc1 undefined
sa_rt_add；provider_chunk STREAM131 链接/
运行 rc0，STREAM130 单 chunk 运行 rc1
weak stub 默认形；provider_unknown_loud
两形运行 rc1。

## pin / suite / 478 / registry

pin stream145 5 名：provider_chunk_carrier、
provider_version_path、provider_unknown_loud、
provider_single_chunk_default、
provider_fd_handle_shape，A4 含 5 名全 ok。

suite 分段 2721/0/0 非 full（基线
2716+5；A450+450+450+932=2282/0，B426/0，
尾13/0，67 调用恰覆盖一次，stdin
</dev/null，TMPDIR 落 .tmp/stream145/tmpdir；
A1/A2/A3/B/尾日志 md5 同段144
9d453a81/1ffaca1d/234c347d/c6cf2b7d/
e8e34230，A4 ff9cb017 含 stream145 5 名）。
前 worker 未提交 test 改动系分段脚手架
（OC1_LO/HI + 调用子集），非实现，已还原
pin 版后补跑 a3/a4/B/尾，tracked 干净。

478 四模式 1452 份 md5 + dual 逐例同
段144 final diffs0；fam_aligned
94388/94606 uncovered218；默认
17616826、逃生 32390255、shrink_only
17620004、pool_only 32385693，默认与
单 chunk 字节不变。478 全扫
match344/mismatch0/emit_reject115/
match_stub5/stub_surface3/timeout11，
silent0；单跑 30s 四例解决，有效口径
match348/timeout7 同段144；
b035b476ae thr_sig interp 30s 仍
timeout、C rc8 stdout 同 1 字节。

registry entries/candidates/tombstones
23/0/18 不变，change_log 183->184 末条
stream145-provider-chunk-ococ-version
ruling105207；evidence 12 行；validate
violations 空、generate 后 check-view
diffs 空、gate --expect 23,0,18 ok，
registry_sha256
7817419bde0df5adc108803f436e177be52ca961d
7528a0898b946f5e8fb1310。

## 冻结面 / 结论

相对 c4ed7e2：lib/emit_c.ml provider chunk
+ fd-handle overrides（全门控 stream131
多 chunk provider 模式）；bin/main.ml
diff0；lib/compile.ml diff0。其余 test pin、
gate 工具、DESIGN/RESULT/registry/evidence/
harness 同步。

sa_std runtime provider chunk 关闭 ococ194
运行缺口：units373 多 chunk 发射、编译
1086/1086、链接 rc0、--version/--help
真跑通 rc0。流式仍 shadow/env 门控，
未切默认。fam_uncovered218、47 类型差、
刀五与切默认正交登记不变。held 与 SAB
未动；不合并 ruili-c；不推送不发 relay
不改水位/memory，待 watch 核推回读。
