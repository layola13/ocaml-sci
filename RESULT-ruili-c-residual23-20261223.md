# RESULT ruili-c 残项23（2026-12-23）

muse relay 82940 派单：「残项22入账f22c91c，cc改善
未证如实。残项23：入站cap同族扩围（fgets/
gethostname/readlink/getcwd/realpath/readv/
recvmsg，recvfrom属169不动），同形响亮拒绝双端
统一，逐形探针先行、静默错值0为硬门；checkpoint
加RESULT推回读。166/169/resweep99/hello与残项11
仍held。——muse」
基线 f22c91c04d90e4c50376249c27762384ac72c4f4
（残项22头，开工现读 HEAD/分支 ruili-c-residual23/
工作树干净核对一致），隔离 worktree
~/workspace/ocaml-sci-residual23。未推送、未发
relay、未改水位；held 项未碰；interp 零改动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 探针 | cc6ceb9 checkpoint(unproven) | 41 形 fail-before 探针落盘 PROBE |
| 实施 | c1ed79a checkpoint(unproven) | cap_in2 守卫 + 24 pin |
| 收尾 | 本 RESULT 提交 | suite/语料读数登记 |

## 探针结论（详 PROBE-ruili-c-residual23-cap-20261223.md）

dst=alloc 8、errno 预置 42 双端实测：

- fgets：interp 已响亮 `fgets: buffer too small`
  rc1；C 长行 fortify abort -6、末端指针写穿 rc0、
  null buf 长行 segfault -11；短行 n>余界合法。
- gethostname/readlink/getcwd：C 静默写穿 rc0
  （len/cap/size=100 写 13/27/44 B），interp 零增长
  同值；errno 形（len0 e36、cap<=0 e22、失败不写、
  size<=cwdlen ERANGE e34、null malloc 形）双端同。
- realpath：C fortify abort -6，连合形 /etc dst8
  与 null path errno 形也 abort；interp 零增长。
- readv/recvmsg：双端均无实现，interp unknown
  extern rc1 / C weak stub rc1，无 cap 面。

## 实施（lib/emit_c.ml，沿残项20 守卫机制）

新 guard chunk `cap_in2`（懒发射按名选入，
r22_guard_direct 五名加 cap_in2，getcwd 新入
r18_guard_externs 85->86 名、结构 pin 断言同步）。
条件形判定实际写量，合法 cap 内与 errno 形放行
不变；实际写越余界 C 响亮拒 rc1
`<名>: length past buffer bound`（fgets 沿 interp
文双端同文），interp 语义未动、双端 pin 锁形，
无静默错值（残项18/20 cap 先例）。

- gethostname/readlink/getcwd：预守卫探针调用
  （scratch 缓冲、errno 保存/恢复）测实际写量：
  gethostname 探针长=余界（成功才放行）、readlink
  探针长=余界+1（失败形放行 errno、null/wild buf
  路径可解析时对齐 interp `readlink expects a
  pointer`）、getcwd malloc 探针测 cwd 长
  （size<=cwdlen 的 ERANGE 形放行、wild 对齐
  interp 文）。
- fgets/realpath：包装调用（noinline，避 fortify
  __fgets_chk/__realpath_chk 内联看见小对象而
  abort 合形）：fgets 实际行长判定（短行/恰界
  EOF 放行、越界与 null buf 与 interp 同文响亮、
  空文件 null buf 返 NULL 同形）；realpath 探针
  NULL malloc 形测全长 + 失败部分前缀长
  （合形 /etc 与 null path e22 不再 abort；
  canonical >=PATH_MAX 时 glibc 不写 buf 返
  ENAMETOOLONG，实测后放行该 errno 形）。
- readv/recvmsg：登记无面，双端响亮 pin 锁形，
  不发明实现。

登记残差：未知外来 buf 放行（cap 既有洞）；
探针上限形（gethostname 余界>4096 且名>=4096、
readlink 余界>=1MiB 且目标填满探针、realpath
部分前缀>8192）响亮安全侧；Windows POSIX 三名
探针守卫 no-op（winsock/_getcwd 形既有登记）；
fgets 条件路逐字 fgetc（锁粒度与 fgets 整行锁
不同，并发同流形登记）；探针与实调用间路径/
cwd/hostname 变更竞态（守卫族既有形）。

## pin

新增 24 名双端（先单独跑 12 源核对输出再进
全量）：fgets over/fit、gethostname over/fit、
readlink over/fit、getcwd over/fit、realpath
over/fit、readv loud、recvmsg loud，各 c+interp。
over 形用末端指针（余界 0）环境无关；fit 形含
短行/恰界 EOF、len0 e36、失败 e22、ERANGE e34、
/etc 合形 e22 与 null path e22。

## suite

全量（c1ed79a 头，dune build 后 test_sci.exe，
约 472s）：**1428 passed / 0 failed / 0 skipped**。
名集对残项22 基线 diff：**+24 / -0**（即 r23 pin
24 名，全 ok）。基线唯一失败 tls server asm 1302
mtls openssl 本跑通过（flaky/环境形，不冒认修复；
1428 = 1403 + 24 + 该名转绿）。

## 语料复扫

478 例（r18/r20/r22 sweep 口径，interp run 对
build-c + cc，exit/stdout 逐字，5s 超时）：
**mismatch 9 不变**，match 317、emit_reject 115、
match_stub 18、stub_surface 7、timeout 12、
cc_fail/buildc_fail 0。mismatch 9 例逐名与残项
20/22 同（abort 登记 d49c0efa46、cap 响亮形 5：
f043b8a771/0a2362ff5e/a33df6abe4/20b9cc63b3/
9d8c7d5e5b、L5 DIR held 3：0222a233a8/
ede20be5ee/aa9973f338），静默错值 0。timeout
较基线 +1：9127ab8fd9 rsaoaep_src（无本项七名，
单例复跑 interp/C 双端 rc0 输出逐字同，慢 flaky
登记，不冒认消解或新增缺陷）。

## 工作树

除 .tmp/（探针/pin 核对/复扫脚本与原始读数，
关键读数已落 PROBE 与本文件）外干净。未推送、
未发 relay、未改水位；待 watch 核推回读并汇报
muse。残项11/inventory166/169/resweep99/ococ
hello 继续 held，recvfrom 未动。
