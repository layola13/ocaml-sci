# RESULT residual8 partial override D/E（2026-12-22）

裁定：残项表 #8 partial override D/E 随 runtime，
头注已明示整族/whole-archive/槽 ABI，C 不做已裁。
原文 partial-override-eval（2026-12-18）三组选项：
partial 一组 D=运行时注册握手（家族分组表+构造器
约定，~300–500 行，需 runtime 配合）、E=core 改回
static 取消覆盖（不推荐）；narrow 一组 D=发射
runtime 原型签名块、E=ABI 版本符号
sa_runtime_abi_slot_v1；builtin 一组 D=argc/argv
亦 weak+全局导出。muse 64822 裁 partial 按 A+B
（保现状+头注整家/whole-archive）、narrow 按 A+D
（头注槽 ABI+已声明 core 签名块）、builtin 按 A
（保 static 不可覆盖），runtime-override-header
段已落地生成 C 头注（lib/emit_c.ml 头部注释+
declared core runtime signatures 块）。D 注册握手、
E 版本符号随 runtime 约定面未做，C 句柄标记/
调用点掩码不做。本段不改裁、不做 C 侧新机制：
探针核现形 + 补 pin 缺口 + 登记关闭。
基线：残项7头 d6606635f13e6d4f4879ee74965f90ca8448265d
（suite 1277/0），隔离 worktree
~/workspace/ocaml-sci-residual8、分支
ruili-c-residual8。主树与远程 ruili-c 不动；本段
不推送、不发 relay，完工回报父级核推。

## 结论

现形与裁定逐项一致，无偏离裁定的静默错值，无实现
改动（lib/ 零改）。生成 C 头注整族/whole-archive/
槽 ABI/builtin 不可覆盖四项俱在，签名块与包装
同源（slot_type/core_ret_type/core_params 共用）；
生成 C 无 sa_runtime_abi 版本符号、无注册握手
（D/E 未做如裁）；core 定义 SA_CORE_LINK 在
GNU/Clang 为 weak（nm 实测 sa_fmt_* 为 W），非
GNU 退 static；builtin sa_print_bytes 为 static。
pin 缺口五处已补，suite 1277 -> 1282。
残余 12 -> 11（#8 随 runtime 关闭；下述登记面
不新增残项）。

## 探针读数（三端同源小程序 + 假 runtime）

fmt 族（fmt_i64(42,10) -> data/len/free，打印
data，rc=dnull*100+n*10+(f==-1)）：

| 形 | interp | emit_c | emit_asm |
|---|---|---|---|
| plain | 20「42」 | 20「42」 | 20「42」 |
| 整族 rt（h=7,data=zz,len2,free 槽 -1） | — | 21「zz」 | — |
| producer-only rt（h=7） | — | 100（dnull1 n0，无输出） | — |
| reader-only rt（data=zz） | — | 20「zz」（len 内联 2） | — |
| 碰撞（内联 u64 h1=「42」，rt i64 返 1 本意「99」） | 12「99」 | plain 12「99」/碰撞 11「42」 | 「99」（句柄指针形） |
| rt 在 archive | — | 20「42」（未拉入，未覆盖） | — |
| rt archive + --whole-archive | — | 100（producer-only 形） | — |

modstate（set(12345,42) -> get，rc=st*1000+g，
mod 256）：plain 三端 42；get-only rt 99（set 内联
42、get 返 99，状态分裂）；set-only rt 136
（st5、内联 get 0）；整族 rt 179（st5、g43，
rt 自家状态自洽）。

槽 ABI（声明 len(h:i32)->i32、free(h:u64)->i32，
len(2^32+3)、free(1)，rc=k(r=2^32+3)*100+
k(f=-1)*10+k(f=2^32-1)）：plain interp/emit_c 0
（len 无效句柄 0、free 非 -1）；槽形 rt
（uint64_t len 回声全槽参、uint64_t free 返 -1）
110；自然窄形 rt（int32_t len/free 返 -1）1
（参截为 3、f=00000000ffffffff，x86-64 实测，
高位 ABI 未定如评估登记，不 pin 此形）。
签名块实测：窄声明 len/free 仍
`uint64_t sa_fmt_buffer_len(uint64_t sa_p0);` /
`uint64_t sa_fmt_buffer_free(uint64_t sa_p0);`，
与头注槽 ABI 一致。

三档后果与评估逐格一致：丢数据（producer-only
dnull/n0 可检）、状态分裂（modstate get/set-only）、
错内容（碰撞读回「42」不可检），全程无诊断——
即 A+B 只降误用率的已裁面，D/E 未做不另开残项。
interp 单实现无覆盖面；emit_asm 句柄为指针形、
族内自洽，无强符号覆盖面。

登记（不扩面、不新增残项）：emit_asm
sa_fmt_buffer_len 对未生产句柄（2^32+3）段错误
rc139，interp/emit_c 返 0；free(1) asm 正常。
非 override 面，asm 无效句柄既有形，报父级知悉。

## Pin 覆盖核与补钉（test/test_sci.ml，+165 行，suite +5）

既有覆盖：core_override_fmt_family（整族 fmt）、
core_override_modstate（get-only 分裂）、
core_override_println、builtin_no_override、
hybrid_strong_override、core_stub_ruled_strong_
override、emit-text「emit_c runtime override
header note」（whole family/--whole-archive/slot
ABI/cannot be overridden + 签名块窄声明槽形）。
缺口：producer-only/reader-only/碰撞三档、
modstate 整族自洽、槽 ABI 窄声明合规形均无 pin；
archive 拉入面 run_case 直链对象不可 pin，
头注文已 pin。

新增（emit_c run_case ~rt，core_override 组后）：

- core_partial_override_producer：rt 只给
  fmt_i64 返 7，内联 data/len 读 dnull=1、n=0。
- core_partial_override_reader：rt 只给 data
  「zz」，内联 len=2，输出 zz+ok。
- core_partial_override_collision：内联 u64
  先建 h1「42」，rt i64 返 1，读回「42」非「99」。
- core_override_modstate_whole：rt set/get 整族，
  st=5、g=43 自洽（对照 get-only 既有 pin）。
- core_slot_abi_narrow：窄声明下槽形 rt 全槽参
  回声 2^32+3、free 槽返 -1 全 f。

## Suite

全量 ./_build/default/test/test_sci.exe（TMPDIR
指 worktree .tmp）：1282 passed; 0 failed;
0 skipped，rc0（基线 1277/0，+5 新 pin；判失败
看名字，无 FAIL，新 pin 五名 ok）。suite 残留
已清理，工作树干净（.tmp/ 探针目录除外，
不提交）。

## 提交

- checkpoint(unproven) 2e132bf：test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- bundle ~/workspace/ocaml-sci-residual8.bundle
  （d660663..HEAD 增量，md5 见回报）。
- 未推送（父级核推）；inventory166/169、resweep99、
  ococ hello 等用户本人放行维持不碰；未碰 SAB。
