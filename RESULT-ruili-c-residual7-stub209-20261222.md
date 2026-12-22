# RESULT residual7 stub 209（2026-12-22）

裁定：muse relay 80647「残项6入账残余13，派残项7。」
残项表 #7 stub 209 已裁不镜像，runtime 强符号覆盖为
既定路线（abort C hybrid muse 63932；评估 RESULT
abort-sentinel-eval，登记源 stub-inventory）。本段不改
裁、不镜像任何 stub 名：探针核现形 + 补 pin 缺口 +
登记关闭。
基线：残项6头 67f8ebed59a03a39ca6014be0bc99152434862c4
（suite 1273/0），隔离 worktree ~/workspace/ocaml-sci-residual7、
分支 ruili-c-residual7。主树与远程 ruili-c 不动；本段
不推送、不发 relay，完工回报父级核推。

## 结论

现形与裁定逐项一致，无偏离裁定的静默错值，无实现
改动（lib/ 零改）。pin 缺口四处已补，suite
1273 -> 1277。残余 13 -> 12（#7 已裁不镜像关闭；
下述登记面不新增残项）。

## 计数现读（与 209 一致，零消名）

口径同 abort-sentinel-eval：interp call_builtin 主
match 臂名（含括号臂/跨行续名）集差 emit_c 四名单。

| 类 | 现值 | inventory62 时 |
|---|---|---|
| interp dispatch 全集 | **1542** | 1375 |
| core 镜像（core_externs） | 1135 | 1135 |
| libc 直连（dispatch 内） | 170 | 15 |
| builtin inline | 8 | 8 |
| sa_math libm 直连 | 20 | 20 |
| **剩余 weak stub** | **209** | **209** |

算术闭合：1135+170+8+20+209=1542。dispatch 增长
+167 = libc 真实现入 dispatch +155（inventory63-175）
+ core +16 − fd/parse_float 4 名入 core 前的 stub
213->209；209 名本身零消名、零新增。族分布与
inventory62 逐项同：tls42/ssh23/quic13/http3 10/
dtls7/http2 4/ws11/db61（mysql30/pg28/sqlite3 3）/
ts34/keyring4，全带 ruled_stub_prefixes 12 前缀其一，
集差无前缀外名。libc_externs 全集 172 名中 opendir/
recvfrom 不在 dispatch（emit_c 直连 libc，interp 未知
名响亮 trap，既有面）。

机制现形：emit_c emit_weak_stub 发 SA_WEAK 定义 +
stderr 诊断一行「sa: unimplemented extern <名> (weak
stub; link the sa_std runtime to override)」；已裁族
保哨兵（signed -1、unsigned/ptr/float 0、fallible
status 1、void 继续），未知/arity 回落诊断后 exit(1)；
生成 C 头注 runtime override 段明示强符号整族覆盖、
--whole-archive、槽 ABI（残项8 面，不动）。interp
209 名全真实现；emit_asm 多名有真实现、未实现名
loud stub exit 99。

## 探针读数（三端同源小程序）

ruled 三名（http2_supported(&slot preset77) +
ts_available + keyring_available，rc=三值+slot 和）：

| 形 | interp | emit_c | emit_asm |
|---|---|---|---|
| 未覆盖 | 1（0/1/0/0） | 74（-1/77/-1/-1，stderr 诊断 3 行） | 1（真实现） |
| 强符号覆盖 http2（返0 写1） | — | 255（0/1/-1/-1，强胜 weak） | — |

哨兵形状（ws void / pg u64 / quic ptr / dtls f64，
前缀内探针拼写）：emit_c void 继续、u64=0、ptr=0、
f64=0.0，ok rc0，stderr 诊断逐名一行。fallible
（ssh 前缀 -> i64!）：stub 返 {status 1, 0}，? 传播，
main rc1。未知 sa_std_missing_thing：interp trap
exit1「unknown extern」、emit_c 诊断后 exit1（既有
pin）、emit_asm stub exit99。sqlite3_step(1)：interp
1、emit_asm 真实现 1。

登记（不扩面、不新增残项）：emit_asm sa_mysql_supported
单声明形无 stub 亦无定义，ld undefined reference
响亮失败（db 实现块由 mysql_connect/pg_connect/fmt
等触发名门控）；非静默错值，asm 面既有门控形，
报父级知悉。

## Pin 覆盖核与补钉（test/test_sci.ml，+117 行，suite +4）

既有覆盖：hybrid_ruled_sentinel（五名 signed 哨兵）、
hybrid_ruled_prefix_unknown、stub_capability_http2_supported、
hybrid_strong_override（未知 fatal 名强覆盖）、未知/
arity exit1 八 pin 翻转、emit-text「emit_c hybrid stub
exit」钉诊断文。缺口：已裁族名强覆盖、已裁哨兵非
signed 形状、已裁 fallible、asm stub exit99 均无 pin。

新增：

- core_stub_ruled_strong_override（emit_c run_case ~rt）：
  sa_std_http2_supported 强定义返1 写41，和 42，非
  哨兵 -1/槽不动。
- core_stub_ruled_sentinel_shapes：void 继续、u64/ptr/
  f64 哨兵 0。
- core_stub_ruled_fallible：status1 经 ? 传播，rc1，
  stdout 恰首个 ok。
- asm core_stub_exit99（run_asm_src）：未知名 stub
  exit99 + stub 注释文。

## Suite

全量 ./_build/default/test/test_sci.exe：1277 passed;
0 failed; 0 skipped（基线 1273/0，+4 新 pin；判失败
看名字，无 FAIL，新 pin 四名 ok）。注：首跑 /tmp
tmpfs 被既往 suite 残留占满（No space left），清理
/tmp/ocaml_sci_* 残留后重跑得上数；中间一跑 39 个
fs 名 FAIL 全为 /tmp 满所致（wf=-1 类），非本段面。
suite 残留已清理，工作树干净（.tmp/ 探针目录除外，
不提交）。

## 提交

- checkpoint(unproven)：test/test_sci.ml（见 git log）。
- 本 RESULT 收尾提交（见 git log 头）。
- bundle ~/workspace/ocaml-sci-residual7.bundle
  （67f8ebe..HEAD 增量，md5 见回报）。
- 未推送（父级核推）；inventory166/169、resweep99、
  ococ hello 等用户本人放行维持不碰；未碰 SAB。
