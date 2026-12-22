# RESULT residual12 fdopen/freopen/getline 三分叉（2026-12-22）

裁定：残项表 #12 fdopen 所有权混用 / freopen
null path·未知 mode / getline cap 具体值保登记，
验证关闭（inventory62 残差全表 #12；源 fileno-a /
scanf-c RESULT 登记）。muse relay 81405 自查纠正令：
残项11 held 台账登记不空等，残项12 照探针设计
（hidden_files/residual12/PROBE-DESIGN-…，146 行
md5 5a762a56）今晚直接执行。基线修正：残项11
held 未完工，故不自 11 头续，改自残项10头
a0c9ff29f863b2a74a45418416c121a2bb70e398（suite
1293/1 tls flaky，隔离分支 ruili-c-residual10 已推
回读），新建隔离 worktree
~/workspace/ocaml-sci-residual12、分支
ruili-c-residual12 自该头续。主树与远程 ruili-c
不动；本段不推送、不发 relay，完工回报父级核推。
残项11/inventory166/169、resweep99、ococ hello 等
用户本人放行维持不碰；未碰 SAB。

## 结论

现形与登记逐项一致，无静默错值，无实现改动
（lib/ 零改）。混用格 interp 与 glibc 逐字同形
（明确 EBADF 错误形，非静默陈旧）；freopen 两格
interp 响亮拒（安全侧强于 glibc 的 NULL+关流）；
getline cap 两端具体值并列不逐值对齐，cap>=need
与内容/EOF 形全成立。pin 缺口十处已补，suite
+10。残项11 仍 held；残项12 关账与否待 muse
入账，不自称残余已降。

## 三分叉逐项核验（手工探针同源小程序三端）

探针在 worktree .tmp/probe12/（不提交）：a1/a2/b/c/
d1/d2/e1/e2/e3(+b/c)/g1/errno1/asm_* 及 pin 同源
pin1/pin2/pin3，interp（main.exe run）与 emit_c
（build-c + cc -std=c99）逐格实测，asm build-asm
+ as/ld。混用格全程 setvbuf _IONBF 无缓冲，排除
缓冲陈旧字节干扰。

### 分叉1 fdopen 所有权混用

| 格 | interp 实测 | emit_c（glibc） | 判定 |
|---|---|---|---|
| a 外部 close(fd) 后 fread | fr=0 fe=1 e=9，fclose=-1 | 同左逐字 | 明确错误形，非静默陈旧 |
| a 外部 close(fd) 后 fwrite | fw=0 fe=1 e=9 | 同左逐字 | 写不静默丢失，有诊断 |
| b 同 fd 双 fdopen，关一留一读 | fc1=0 fr=0 fe=1 e=9 fc2=-1 | 同左逐字 | 同 a |
| c dup 后 fclose 原流 | dup fd 读 4 字节 b0='0'，原 fd read=-1 e=9，close(dup)=0 | 同左逐字 | 所有权只及原 fd，可同源断言 |
| d double fclose | Runtime_error "fclose: bad stream" rc1 | double free abort rc134 | interp 响亮，glibc UB，安全侧 |
| d 关闭后 fread | Runtime_error "fread: bad stream" rc1 | segfault rc139 | 同上 |
| 附 errno | 坏 fd NULL e=9；mode/访问不符 NULL e=22 | 同左逐字 | 登记成立 |

### 分叉2 freopen null path / 未知 mode

| 格 | interp 实测 | emit_c（glibc） | 判定 |
|---|---|---|---|
| null path | Runtime_error "freopen: null path" rc1（既有 loud pin 复核） | same=1 fdsame=1 pos=0（原 pos=1 重置），改 "r" 后 fwrite=0 ferr=1 e=9，fgetc='0'，errno 预置 42 在 freopen 本身保留 | 登记分叉本体，分别钉 |
| 未知 mode "q" | Runtime_error "freopen: unsupported mode \"q\"" rc1 | rnull=1 e=22 fd2=-1 pos=-1 fc=-1（流已关） | interp 响亮且流未动（见下），强于 glibc |
| 失败（path 不存在） | rnull=1 e=2；后续 fgetc/fclose 均 Runtime_error bad stream | rnull=1 e=2 fc=-1，fgetc=-1 ferr=1 | NULL/ENOENT 同形，后续 interp 响亮 |

「未知 mode 流未动」口径修正：响亮拒是
Runtime_error 陷阱，程序即终止，拒后流状态在
程序内不可观测，原设计「拒后仍可读/fileno 不变」
pin 形不成立。改以代码序为据：lib/interp.ml
interp_freopen 先解析 path（null 即 raise）、再
file_mode 解析 mode（未知字母 raise），其后才
Unix.close oldfd——拒发生在动流之前，流未动由
构造保证。pin 只钉响亮本身，RESULT 明记此修正，
不冒认实测了拒后状态。

### 分叉3 getline cap 具体值

同组程序（短行/200 字节长行/8 字节小缓冲读长行/
EOF 已有缓冲/空文件无缓冲/getdelim ';' 150 字节段）：

| 格 | n | interp cap | glibc cap | need |
|---|---|---|---|---|
| 空缓冲首读短行 "hi\n" | 3 | 120 | 120 | 4 |
| 长行（已有 cap 120 扩容） | 201 | 202 | 240 | 202 |
| 小缓冲 cap=8 读长行 | 201 | 202 | 202 | 202 |
| EOF 零字节（已有缓冲） | -1 | 202 不变，ptr 同，内容首字节 'Z' 不变，feof=1 | 240 不变，其余同 | — |
| 空文件无缓冲 | -1 | 120，ptr 非空，feof=1 | 120，同 | 1 |
| getdelim ';' 长段 | 151 | 152 | 240 | 152 |

interp cap 形 = max(120, need) 恰容纳（lib/interp.ml
interp_getdelim newcap），glibc 120 起步、扩容
步进至 240；小缓冲格两端恰同 202。断言只钉
cap>=need、内容逐字（首/尾字节 + 短行全串）、
EOF 形，cap 具体值上表并列不逐值对齐，照登记。
无 cap<need、截断或 EOF 改 cap。

### 附带核

- asm 端：fdopen/freopen/getline 三名均为 stub
  （"stub for extern <name>: exits 99" 在 asm 文），
  as/ld 运行 exit 99，预期成立，无登记滞后。
- errno 格：fdopen 坏 fd e=9、mode 不符 e=22 两端
  同（上表）；未知 mode 响亮拒不改 errno 一格因
  陷阱终止不可观测，同「流未动」口径不冒认。

## Pin 覆盖核与补钉（test/test_sci.ml，+606 行，suite +10）

既有覆盖：fileno_family 差分 + interp 同源 +
loud 五形、scanf_c 差分 + interp 同源 + loud
五形；混用格、freopen glibc 形、getline cap 形、
asm 三名此前零 pin。

新增（errno 槽 pin 后，残项10 之后）：

- emit_c fdopen_ownership / interp fdopen
  ownership：a/b/c 三格 + errno 三格（坏 fd/
  不符/freopen 缺失 NULL）同源同预期逐字。
- interp fdopen closed loud：double fclose、
  关闭后 fread 两形 Runtime_error。
- emit_c freopen_glibc：null path 保 fd 改模式、
  未知 mode NULL/EINVAL/流关、缺失 NULL/ENOENT
  三格 glibc 形。
- interp freopen loud：null path、未知 mode、
  缺失后 fgetc、缺失后 fclose 四形 Runtime_error。
- emit_c getline_cap / interp getline cap：capok
  （cap>=need）六格同源同预期，内容首尾字节，
  EOF ptr/cap/内容不变，空文件分配。
- asm fdopen/freopen/getline exit99：stub 文在
  asm、as/ld 运行 exit 99。

## Suite

全量 ./_build/default/test/test_sci.exe（dune build
全量先行，TMPDIR 指 worktree .tmp，日志
.tmp/suite12.log）：1304 passed; 0 failed;
0 skipped。基线 1293/1（失败名 tls server asm
1302 mtls openssl，tls flaky）；本跑该名通过，
总数 1294 -> 1304 恰新 pin 十名（emit_c/interp
fdopen ownership、interp fdopen closed loud、
emit_c freopen_glibc、interp freopen loud、
emit_c/interp getline cap、asm fdopen/freopen/
getline exit99）全 ok，失败名集为空集，无新增
失败。

## 提交

- checkpoint(unproven) 0594025e06c326c4a43066da1a4338bebc46948d：
  test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- 未推送（父级核推）；未发 relay。
- 工作树干净（.tmp/ 探针目录除外，不提交；
  探针 .sa/.bin 与 suite 日志均在 .tmp/probe12、
  .tmp/suite12.log）。
