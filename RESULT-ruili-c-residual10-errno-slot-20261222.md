# RESULT residual10 errno 槽五分叉（2026-12-22）

裁定：残项表 #10 errno 槽五分叉保登记，验证
关闭（inventory62 残差全表 #10；源 errno-loc-a
RESULT 登记）。muse relay 80962 派侦察、recon
已报 id 80971、muse 80972 确认「验证关闭口径
照拟面实施，探针与登记不符或静默错值停报」。
本段不改语义、不真实现五分叉：探针三端核现形
逐项合登记 + 补 pin 缺口 + 登记关闭。基线：
残项9头 8504776b9754a08879405635316b30994d54014a
（suite 1287/1 tls flaky，隔离分支
ruili-c-residual9 已推回读），新建隔离 worktree
~/workspace/ocaml-sci-residual10、分支
ruili-c-residual10 自该头续。主树与远程 ruili-c
不动；本段不推送、不发 relay，完工回报父级
核推。inventory166/169、resweep99、ococ hello
等用户本人放行维持不碰；未碰 SAB。

## 结论

现形与登记逐项一致，无静默错值，无实现改动
（lib/ 零改）。interp 8 字节槽块（i32 码 + pad）
为权威源（lib/interp.ml errno_slot/errno_set/
errno_get，头注即登记原文）；emit_c 直连真
errno（__errno_location 在 libc_externs，
!_WIN32 守卫自声明原型）；emit_asm 无槽，
__errno_location stub exit 99 响亮。pin 缺口
六处已补，suite +6（1287/1 -> 1293/1）。残余 10 -> 9
（#10 保登记关闭；下述登记面不新增残项）。

## 五分叉逐项核验（探针同源小程序三端）

| # | 分叉（登记） | interp 实测 | emit_c | emit_asm |
|---|---|---|---|---|
| 1 | pad 字节定义零/陈旧（glibc 邻字节未定） | 初值 pad0=0；程序写 p+4=287454020 后 perror/fopen 置码（只写低 i32）pad 恒陈旧保留 pad1=pad2=287454020 | 直连真 errno，无 pad 面 | stub exit 99 |
| 2 | free 槽后下次使用重置 0（glibc 未定义） | free(p) 后 __errno_location 返新址（same_old=0）、值 0、pad 0，后续同址 same_new=1 | 直连真 errno，free 槽为 UB 面不镜像 | stub exit 99 |
| 3 | 单槽 vs glibc TLS（单线程不可区分，任务模型同步） | 恒同址 same=1，初值 0，写槽随动 strerror/perror（既有 pin） | 真 TLS errno 直连 | stub exit 99 |
| 4 | windows _errno 名未镜像 | unknown extern '_errno' 陷阱 rc1 | weak stub 诊断 + exit 1，无 _errno 原型自声明 | stub exit 99 |
| 5 | glibc 首 perror 覆写 EINVAL，interp 恒保值 | 首 perror 后槽保 13（after_perror=13），串 w13: Permission denied 正确 | 直连 glibc：本机 glibc 2.39 实测 errno=13 首 perror 后 22、次 perror 保 13，与登记一致；既有差分 pin 首 perror 后不读槽，两端同过 | stub exit 99 |

逐项对照登记：五分叉全在安全侧——pad/free
两项 interp 行为定义化（glibc 未定/未定义面
给确定值，不返错码）；单槽单线程不可区分；
_errno 三端响亮不静默；首 perror 分叉只差
槽后读值、perror 串面两端皆对，登记明示
探针避开首 perror 后读槽（既有差分 pin 即
此形）。无一项需改语义或新开面。

## Pin 覆盖核与补钉（test/test_sci.ml，+151 行，suite +6）

既有覆盖：「interp/emit_c errno location a」
（初值 0、同址、fopen 置 2、写 13 随动
strerror/perror、成功 fopen 不改槽、fdopen
置 9、写 -5 Unknown error）；五分叉本体
（pad/free/_errno/首 perror 保值/decl 门/asm
响亮）此前零 pin。

新增（errno location a pin 后）：

- interp errno slot forks：pad 初值 0/陈旧
  保留、首 perror 保 13、fopen 置 2 pad 不动、
  同址、free 后新址重置 0/pad 0/后续同址，
  stdout/stderr 逐字。
- interp _errno loud：Runtime_error unknown
  extern '_errno'。
- emit_c errno location decl gate：生成 C 含
  `#if !defined(_WIN32)` + `extern int
  *__errno_location(void);`、直连调用、无
  weak stub；_errno weak stub 签名 + 诊断文、
  无原型自声明。
- emit_c _errno_stub_exit：c99 编过、运行
  exit 1 无 stdout。
- asm __errno_location exit99 / asm _errno
  exit99：stub 文在 asm、as/ld 运行 exit 99。

## Suite

全量 ./_build/default/test/test_sci.exe（TMPDIR
指 worktree .tmp）：1293 passed; 1 failed;
0 skipped，失败名 tls server asm 1302 mtls
openssl（既往 tls flaky，基线同名失败）。
过程：首跑同为 1293/1 但失败名 tui pty interp
(main.exe not found)——只建 test 未建 bin 的
构建缺口，非实现问题；dune build 全量补建后
第二跑被运行时重启打断（日志 1150 ok 无尾行，
不取数），第三跑如上。六新 pin 六名 ok
（判失败看名字）。
suite 残留已清理，工作树干净（.tmp/ 探针
目录除外，不提交）。

## 提交

- checkpoint(unproven) e8ce247：test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- 未推送（父级核推）；未发 relay。
