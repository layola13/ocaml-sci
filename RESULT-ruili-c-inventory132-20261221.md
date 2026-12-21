# RESULT inventory132 tcgetattr（2026-12-21）

段：ocaml-sci inventory132 `tcgetattr`（muse relay 74375 序25，ococ 实际
调用频次 8；前一名 inventory131 connect 已完）。
基线：inventory131 头 `a50222b93e0966e376b9e859b600fef49f29411d`
（隔离分支 `ruili-c-inventory131` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1131/3 flaky）。
隔离：worktree `~/workspace/ocaml-sci-inventory132`，分支
`ruili-c-inventory132`，自基线 a50222b 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（posix_openpt pty 对 + /dev/null + pipe + 普通文件，
NULL/野指针形状在子进程里测）：

- `struct termios` 60 字节：c_iflag/c_oflag/c_cflag/c_lflag 在
  0/4/8/12，c_line 16，c_cc[32] 17，c_ispeed/c_ospeed 52/56
  （与 inventory126 tcsetattr 形状一致）。
- slave 与 master 均成功 0、errno 不动、镜像逐字节相同（默认
  iflag 1280、oflag 5、cflag 191、lflag 35387、speeds 15/15）。
- tcsetattr 写入往返精确：清 ECHO、VMIN=7、VTIME=3 读回一致；
  唯一例外是 c_cc 后的 padding 字节 49..51，glibc 不写、保持
  原值（170 预填实测），interp 写回镜像此分裂（只写 0..48 与
  52..59）。
- 非 tty fd（/dev/null、pipe、普通文件）-1/ENOTTY(25)，失败时
  缓冲逐字节不动；坏/负/已关闭 fd -1/EBADF(9)。
- 校验序与 tcsetattr 相反：fd 先于 termios 指针解引用——NULL
  配坏 fd 是 -1/EBADF、NULL 配 /dev/null 是 -1/ENOTTY，NULL/野
  指针配 tty 才 segfault（子进程信号 11 实测）。interp 先跑
  stub，失败按 errno 返回不看指针，成功后 NULL/野指针响亮
  Runtime_error（stat 缓冲形状），不静默错值。

## 实现

- `lib/pty_stubs.c`：新增 `sa_tcgetattr_bytes` stub（tcsetattr
  形状的逆向）：宿主 struct termios 读入零填结构，截断/零填到
  60 字节以字符串返回 `(rc, image)`，内核保留自身校验与
  errno；Unix.tcgetattr 的 terminal_io 记录会丢字段，不用。
- `lib/interp.ml`：external 声明 + `"tcgetattr"` arm（tcsetattr
  后）；fd 为原始宿主号（isatty 形状）不登记表；stub 先行，
  失败 -1/errno 与指针无关，成功后 NULL/野指针响亮
  Runtime_error；写回 0..48 与 52..59，padding 49..51 不动；
  短块按 slack 模型零增长（C 写相邻内存，登记）。
- `lib/emit_c.ml`：`tcgetattr` 入声明门控名单，lseek 旁自声明
  `extern int tcgetattr(int, struct termios *);` 带 guarded
  `<termios.h>` include（tcsetattr 形状）；term helper chunk
  的同名声明兼容。Windows 无 tcgetattr，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一），9 项：
  tcsetattr 写 sane 镜像（c_cflag 191、c_lflag 8=ECHO、VTIME 3、
  VMIN 7、speeds 15）、tcgetattr 读回逐字段核对含 padding
  170 不动、interior 指针、/dev/null ENOTTY 且缓冲不动、坏 fd
  EBADF、负 fd EBADF、NULL+坏 fd EBADF、NULL+/dev/null
  ENOTTY、已关闭 fd EBADF；errno 预置 42 逐项读回，双端逐字
  `fails=0 e=42,42,42,25,9,9,9,25,9`，pin 单跑双端（C -O1/-O2）
  逐字一致后才跑全量。

## 验证

- fail-before：interp rc1 `unknown extern 'tcgetattr'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'tcgetattr'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=-1`（坏 fd），C 端
  -O1/-O2 均然，自声明就位；pin 双端逐字一致（上）。
- 全量 suite：**1136 passed; 0 failed; 0 skipped**（基线
  1131/3 + 2 新 pin `emit_c tcgetattr`、`interp tcgetattr` 均
  ok；基线 3 个 flaky 本轮全过，无失败名）。
- checkpoint `a329e08`（unproven 标注，4 文件）；RESULT 提交
  见头号回报。
- 本地盘可用 127,922,974,720 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **43**
  （44-1）。
- 登记限制：NULL/野 termios 指针配 tty 响亮 Runtime_error
  （glibc segfault 不镜像）；短块 slack 零增长；Windows 无
  tcgetattr 无声明。
- 下一名按 74375 序表续派（序26 socketpair，频次 7），基线链 =
  本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
