# RESULT ruili-c fileno 族 A（2026-12-19）

fileno-eval 选项 A 执行段。基线 ruili-c 头
040b93e48c90ebbd8baa93f7a2b2756f075e533a（已推送远程，全量 875/0），
本机 ~/workspace/ocaml-sci，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）。
探针 scratch ~/workspace/ocaml-sci-tmp/fileno-a/，glibc 语义三份 C 探针
顺序实测。

## 提交链

- checkpoint 53e90c48f9b1f3b5ec7dfcbd34e8e42ce2c45552（探针入 test_sci，+341 行）
- 实现 cc012120eeef73d7f6e080a6dfe3972b30820b8f（lib/interp.ml、
  lib/emit_c.ml 直连集三名 + POSIX 原型）
- 本 RESULT 提交为新头（见报告）

## 实现

解释器三分支 fileno/fdopen/freopen；emit_c libc 直连集补三名，
fileno/fdopen 为 POSIX 名、-std=c99 无声明，生成 C 在 stdio.h 后
自带原型两行（非 _WIN32，libc 已声明处为兼容重声明；freopen 为
C89 名无需）。

- fileno 直返流 fd。
- fdopen 包 fd：坏 fd 返 NULL（errno 记 Bad file descriptor）；
  mode/访问模式不符返 NULL（Invalid argument）——校验走
  /proc/self/fdinfo flags（OCaml Unix 无 fcntl F_GETFL；/proc
  不可用时退化为不验，登记）；"w" 不截断、位置与 fd 共享；
  "a" 追加（写前 seek 尾模拟，OCaml 无 fcntl 置 O_APPEND；
  fd 本带 O_APPEND 亦标记追加）；fclose 关 fd，fd 所有权转流，
  与 sa_std fd 混用（dup/close 后流悬空）登记。mode 解析与
  fopen 共用 file_mode（抽共用，fopen 行为不变），x/b/e 接受
  忽略（glibc 实测），未知字母响亮拒。
- freopen 原地重开：先关旧 fd 再开新 path，同 handle 同 fd 号
  返回，清 EOF/error 指示与 pushback，追加标记按新 mode；
  失败返 NULL 且流关闭（表项删除，后续用流响亮拒；glibc
  事后 fileno -1 为 UB 面，不镜像）；path NULL 响亮拒登记
  （glibc 保 fd 改模式，罕用）；未知 mode 字母响亮拒且流未动
  （glibc 返 NULL，分叉登记，同 fopen 先例）。
- 写路径统一 file_write_stream（fprintf/fputs/fputc/putc/
  fwrite）：丢 pushback，追加流写前 seek 尾；fopen "a" 本带
  O_APPEND，seek 为 no-op，行为不变。
- null/坏/已关闭 stream 响亮拒（安全侧，同既有 stdio 形）。

## 探针与全量

新探针三例（emit_c fileno_family C 差分、interp fileno family
同源、interp fileno loud 五形：fileno(0)、freopen null path、
freopen 坏 stream、fdopen 未知 mode、关闭后 fileno）。
差分面：fileno 非负、freopen 同流同 fd、失败 NULL、fdopen
坏 fd NULL、fdopen(fileno) 读与位置、fclose 关 fd、fdopen "a"
seek 后写仍追加（文件 abcQ）、mode 不符 NULL、freopen 清
EOF/pushback。

- 手工 fail-before：解释器 unknown extern 'fileno' rc1；
  build-c freopen 弱 stub 与 stdio.h conflicting types cc 失败。
- fail-before 全量 876 passed; 2 failed; 0 skipped，恰两新探针，
  loud 先绿，无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）逐字节 diff 一致 rc0，
  文件 abcQ 对。
- pass-after 全量 878 passed; 0 failed; 0 skipped，无失败名
  （878 = 基线 875 + 三新探针；suite 残留已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse 裁；
scanf C（getline/getdelim）与本段 POSIX 原型形同裁定点，
原型形已落地可复用；tmpnam 不推荐；perror errno 建模范围、
scanf 与 sa_std stdin 混用 pushback 跨界、fdopen 所有权混用、
freopen null path/未知 mode 分叉登记；recv sentinel 已裁保
不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
