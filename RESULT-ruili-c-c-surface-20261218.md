# RESULT ruili-c 生成 C 表面小修（zigcc-targets 登记缺陷）2026-12-18

基线：ruili-c 头 541e4db99c8761cea67d093e81632f058ef5e8ce（已推送远程，
全量 676 passed; 0 failed）。承 RESULT-ruili-c-zigcc-targets-20261218.md
§4 登记三项：ioctl 自声明与 musl 原型冲突、windows _getpid 缺
process.h、生成头缺 -lm/-ldl 链接注释。

提交链：checkpoint e5d718ecde35f556805c7e0e2f7cfd35bb425c5a（探针
core_c_surface 入 test_sci，+79 行）→ 实现
7d1f517f82911727c85467ffef7068678912f962（lib/emit_c.ml +20/-1）
→ 本 RESULT 提交。

## 1. 修复清单

- ioctl：删 term/pty 块自声明 `extern int ioctl(int, unsigned long,
  ...)`，原型取自已 include 的 <sys/ioctl.h>（SA_CX_TM_POSIX 本就
  要求该头存在）。glibc request 为 unsigned long、musl 为 int，
  自声明必与一者冲突；调用点 cast unsigned long 对两原型均转换。
  glibc/musl strict C99 下头内原型均可见（实测 -Werror=
  implicit-function-declaration 通过）。
- windows process.h：生成 C 前导无条件（_WIN32 守卫）include
  <process.h>，覆盖 net peer-cred、proc id 等此前无 include 的
  _getpid 点；multipart/task 块自带 include 重复无碍。_getpid
  入 libc_externs，防用户声明同名时弱桩劫持。
- 链接注释：生成头恒带 link 注（-lm 当 sa_math_* 用、-ldl 当 dl*
  direct 用，windows 无 libdl 只 -lm，zig cc 三目标名）。原有
  math/mem 条件注释保留。

## 2. 探针与 fail-before

core_c_surface 5 检查（process_id>=1、term_winsize 坏句柄 2/out 0、
peer_cred 坏句柄 0/pid>=1），期望先经解释器 main.exe run 核实 ok。
手工 fail-before（探针 build-c 生成 C）：zig cc musl 报 conflicting
types for 'ioctl' exit 1；windows 报 _getpid undeclared exit 1；
host cc -std=c99 -pedantic-errors ok（glibc 原型与自声明一致故未爆）。

## 3. 三目标复测（90 例 sweep match，gnu99 -O2）

脚本/原始读数 ~/workspace/ocaml-sci-tmp/zigcc-eval/{eval3.py,
results3.jsonl}，口径同 zigcc-targets 段。

| 目标 | 修前 | 修后 | 二进制中位 | 编译耗时中位 |
|---|---|---|---|---|
| x86_64-linux-musl | 87/90 | 90/90 | 1,333,012 B | 1.355s |
| aarch64-linux-musl | 87/90 | 90/90 | 1,395,836 B | 1.535s |
| x86_64-windows-gnu | 64/90 | 90/90 | 221,184 B | 1.547s |

- musl 运行对拍：87 例与解释器一致；bcrypt_src、rsasign_src
  解释器 6s 超时、musl ok（非分叉，同前口径）；pty_src 首跑
  err、手工复跑 musl/host/解释器三路 ok，时序 flaky 登记。
- aarch64/windows 仅编译（无 qemu/wine，未运行验证，登记未变）。
- 探针手工：musl 运行 ok、arm 出静态 ELF、windows 出 PE32+；
  host -pedantic-errors 干净（仅既有 unused parameter 警告）；
  ASan/UBSan ok。

## 4. 全量

pass-after test_sci.exe：677 passed; 0 failed; 0 skipped，无新
失败名（基线 676/0 + 新探针 1 例）。

## 5. 残差

- strict C99 下 musl 隐藏 gethostbyname 未动，出货旗 gnu99 或
  feature-test 宏（zigcc-targets 登记未变）。
- sys/ioctl.h 在 strict 宏下隐藏 ioctl 原型的 libc 未见
  （glibc/musl 实测可见）；此类目标会隐式声明，登记。
- aarch64/windows 未运行验证；sub-cap over-read、recv 形 cap、
  abort-vs-sentinel、AGENTS.md deferred、emit_asm 分叉、
  json 空 key 未变；剩余 stub 仅已裁强符号/不镜像集。
