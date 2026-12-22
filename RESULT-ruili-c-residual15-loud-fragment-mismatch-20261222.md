# RESULT residual15 loud 碎片 mismatch（2026-12-22）

裁定：残项表 #15 loud 碎片 mismatch 42 已登记非缺陷，
验证关闭（inventory62 残差全表 #15，出路「解释器严于
libc，安全侧分叉」）。muse relay 81657 派单：残项14
关账、残余 6，残项15。基线残项14 头
adbb5dd33944cdb50524b0c1f1753a870f3e9ec9（分支
ruili-c-residual14，suite 1333/1 ssh flaky，已推回读），
新建隔离 worktree ~/workspace/ocaml-sci-residual15、
分支 ruili-c-residual15 自该头续。主树与远程 ruili-c
不动；本段不推送、不发 relay、不更新水位，完工回报
父级核推。残项11（held）/inventory166/169、resweep99
收尾、ococ hello 维持不碰；未碰 SAB。lib/ 零改动。

## 结论

登记的 42 在现基线下逐例成立，且无合法程序静默错值。
现语料 mismatch 总数已随语料增长变为 101，分类全为
响亮安全侧 / 双端响亮 panic 编码 / cap·errno 值分叉 /
pty flaky，无一例静默错值。pin 缺口五处已补（C 侧形、
cap 双端、asm 响亮陷阱），suite +5。残项15 关账与否
待 muse 入账，不自称残余已降（派单口径残余 6）。

## 语料现读数（resweep 口径，口径变化明示）

扫法同 resweep98：sweep.py 抽 test/test_sci.ml 内嵌含
@main/@ffi_wrapper main 程序 + examples/ 3 例，逐例
解释器 sa run 对 sa build-c + cc -std=c99 -O1 -lm
运行，exit/stdout 逐字比对，5s 超时，4 线程。唯一
口径变化：ROOT/WORK 改指本 worktree（.tmp/sweep15/，
不提交），脚本逻辑未改。语料已随 inventory63-175 与
残项 pin 增长：285 -> 474 程序。

| 类 | resweep98 (285) | 现 (474) | 其中旧 285 子集 |
|---|---|---|---|
| match | 132 | 259 | 132 |
| match_stub | 18 | 20 | 18 |
| stub_surface | 12 | 12 | 12 |
| emit_reject | 71 | 71 | 71 |
| timeout | 9 | 11 | 9 |
| mismatch | 43 | 101 | 43 |
| cc_fail/buildc_fail | 0/0 | 0/0 | 0/0 |

旧 285 子集与 resweep98 逐类读数完全相同：42 loud
安全侧 + 1 pty flaky 逐 hash 仍 mismatch，interp/C
exit 形不变。新增 189 例（match 127、mismatch 58、
timeout 2、match_stub 2）来自其后入集的 loud/cap
pin 程序本身——mismatch 增长是语料增长，不是新缺陷。

## mismatch 101 逐例分类

逐例清单落盘 .tmp/probe15/mismatch101.tsv（hash/名/
双端 rc/分类/interp 错误原文，不提交）。分类：

- **94 例 interp 响亮安全侧**：interp Runtime_error
  exit 1（错误原文逐例在清单），C 侧续跑 rc 0 共 53
  例、SIGSEGV (-11) 35 例、SIGABRT (-6) 6 例。旧 42
  例十族（printf %n/unknown 2、snprintf 4、file model
  3、file pos 5、file rest 4、sscanf 7、scanf b 4、
  fileno 5、scanf c 5、remove 3）全在内；新 52 例为
  inventory 期 loud 族（freopen 4、fdopen closed 2、
  sendto 2、freeifaddrs 3、readdir 2、socket 2、
  ioctl 2，及 accept/access/chmod/chown/chroot/
  clock_gettime/closedir/execvpe/fcntl/gethostbyaddr/
  gethostbyname/gethostname/getifaddrs/global huge/
  if_nametoindex/inet_addr/inet_ntop/link/lseek/lstat/
  mkdir/mkfifo/open/pipe/poll/recv/rmdir/select/send/
  setgroups/stat/symlink/unlink/waitpid 各 1）。
  全部是误用面（null/bad stream/未知 mode/不支持
  转换/无 DIR 源等）解释器响亮拒、真 libc 崩溃或
  续跑——严于 libc，安全侧。
- **2 例双端响亮 panic 编码分叉**：abort_src interp
  PANIC 134 exit 134、C SIGABRT (-6)，stdout 同为
  "before"（suite 双端 pin 134/134 已有，sweep 以
  subprocess rc 记 -6）；getenv_src 未设环境时解引用
  null，interp PANIC 105 exit 233、C panic 101
  exit 229，双端响亮停。
- **4 例 cap/errno 值分叉（双端 rc 0）**：send cap 与
  sendto cap interp 把长度截到分配界（n=8,8），C 真
  libc 越界读续发（n=100,109632）；write short interp
  截到 4 字节，C 写满 10 字节含越界字节；open
  accmode3 双端同 -1 失败，errno interp 22 (EINVAL)
  vs glibc 21 (EISDIR)。前三例解释器严于 libc（不
  越界读），第四例失败形一致仅 errno 值分叉；均非
  合法程序静默错值（长度超分配界/非法 flags 本为
  误用面），且 interp 侧已有 expect_run pin
  （interp send cap / sendto cap / write short /
  open accmode3）。
- **1 例 pty_src flaky**：本扫 interp ok / C err，
  手工双端各 3/3 exit 0、stdout ok 逐字一致，同
  resweep98 登记形（残差 #16 族）。

timeout 11 例 = 旧 9（网络/慢 7 + cpu_ns_src/
asm_mirror_src 结构性 2）+ thr_mt_src/thr_sig_src 2，
非 emit_c 缺陷。stub 诊断 distinct 59 名（旧 57 +
sa_test_opendir/sa_std_missing_fallible 形），全在
已裁不镜像面。

## 「解释器严于 libc」逐类举证（三端实测）

手工探针 .tmp/probe15/（不提交）：

- 代表臂合并程序 forks.sa（remove null / sscanf 尾 %
  / printf %q / fopen mode "q" / fclose 后 fileno/
  ftell / open accmode3）：interp 首臂 Runtime
  "remove: null string" exit 1；emit_c 编译运行
  rc 0，stdout "%\nrem=-1 ssc=0 pr=2 foq=1 d=-1
  t=-1 acc=-1 e=21"；asm rc 99 响亮陷阱。
- 旧十族代表 hash（printf %n c37f02ce62、remove
  3cbaef8c01、sscanf 234e63f585、fopen q e28d763336、
  closedir 0222a233a8、abort d49c0efa46）asm 端
  逐例 rc 99 响亮（abort 先打印 before 后 99），
  无静默续跑。
- cap 合并程序 cap.sa（send len 100 于 8 字节 buf、
  write count 10 于尾 4 字节）：interp
  "sendgt=0 sendn=8 wr=4" rc 0；C
  "sendgt=1 sendn=100 wr=10" rc 0——分叉方向为
  解释器截断、C 越界，安全侧。
- pty 双端各 3/3 ok（见上）。

## Pin 覆盖核与补钉（test/test_sci.ml，suite +5）

既有覆盖：94 例 loud 程序名逐族有 interp * loud
check（60 余名，含 global null 九臂）；cap/errno
interp 侧四 pin 已有；abort 双端 134 已有。缺口在
跨端形：C 侧续跑值、cap C 侧、asm 响亮形此前无 pin。

新增（残项14 pin 后）：

- emit_c loud_fragment_forks：代表臂合并 C 形一行
  逐字（rem/ssc/pr/foq/d/t/acc/e）。
- interp loud fragment arms：remove/sscanf/printf/
  fopen 四臂 Runtime_error 消息逐字（printf 未知
  转换消息含字面换行，实测修正预期一轮）。
- emit_c loud_cap_forks / interp loud cap forks：
  同一 cap 程序双端读数（C 1/100/10、interp 0/8/4）。
- asm loud fragment trap：forks 程序 asm rc 99。

首跑一红为 pin 预期误（printf 消息字面换行），手工
探针实测先行已证现形，修正预期后重跑；非实现问题，
lib/ 未动。

## Suite

全量 ./_build/default/test/test_sci.exe（dune build
全量先行，TMPDIR 指 worktree .tmp，日志
.tmp/suite15b.log）：1339 passed; 0 failed; 0 skipped，rc0，无失败名（新 pin 五名全 ok；基线唯一失败 ssh pubkey interop 本跑 ok，登记 flaky 族）。基线 1333/1；
总数 1334 -> 1339 恰新 pin 五名。判失败看名字。

## 提交

- checkpoint(unproven) 860bdff：test/test_sci.ml
  pin 五处。checkpoint(unproven) c3bd5a7：printf
  消息预期修正。
- 本 RESULT 收尾提交（见 git log 头）。
- bundle 更新 ~/workspace/ocaml-sci-residual15.bundle
  （prerequisite 残项14 头 adbb5dd）。
- 未推送（父级核推）；未发 relay；未更新水位。
- 工作树干净（.tmp/ 探针与扫目录除外，不提交；
  sweep.jsonl、mismatch101.tsv、探针 .sa/.c/.bin
  与 suite 日志均在 .tmp/sweep15、.tmp/probe15、
  .tmp/suite15*.log）。
