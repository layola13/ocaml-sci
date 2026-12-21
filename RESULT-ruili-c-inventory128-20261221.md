# RESULT ruili-c inventory128 realpath（2026-12-21）

段：ocaml-sci c 前端 inventory128，muse relay 74375 序21
（ococ 实际调用频次 17，前一名 inventory127 access 已完）。
用户 2026-12-21 16:25 放行续派128。

## 基线与隔离

- 基线 inventory127 头
  `0e129890a9c37b40d7f109a24e361051620e0431`（隔离分支
  `ruili-c-inventory127` 已推 layola13/ocaml-sci 回读一致，
  全量 suite 1123/0）。
- 隔离 worktree `~/workspace/ocaml-sci-inventory128`，分支
  `ruili-c-inventory128`，自基线新建。主树
  `~/workspace/ocaml-sci`（ee5ca90 + resweep99 RESULT
  未提交）未动；远程 `ruili-c` 仍 f7ae4a0；合入等
  resweep99 放行后一起（muse 72303）。不碰 SAB，不用
  25027。
- checkpoint `c4f24f2`（unproven 标注，4 文件 +422/-1）先于
  全量 suite 提交。
- 工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
  repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径
  执行（前段先例），在此登记。
- 本机 df avail 128,265,375,744 B。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42/7，-fno-builtin）

独立 C probe（fixture 目录 + 文件 + 链接 + dangling +
链接环）实测：

- 成功返回 resolved 指针本身，写规范路径 + NUL，NUL 后
  字节不动；`.`/`..` 消解、符号链接链展开、目录尾斜杠
  去掉；`/`→`/`，`.`→cwd，`..`→父目录，
  `/proc/self/exe` 展开为真实路径，`//tmp`→`/tmp`。
- 成功时 errno 不保证不动：glibc 内部 readlink 的 EINVAL
  (22) 泄漏到 errno——普通形状（/tmp、普通文件/目录、
  链接、目录尾斜杠、NULL resolved）成功后 e=22；仅无
  组件形状（`/`、`.`、`..`）保持预置值（42/7 均验）。
- NULL resolved 为 malloc 形式：返回新分配块，调用方
  free；失败返回 NULL。
- 失败返回 NULL + errno：不存在/空路径/dangling 链接
  ENOENT(2)，链接环 ELOOP(40)，穿文件与文件尾斜杠
  ENOTDIR(20)，过长 ENAMETOOLONG(36)。
- 失败时 resolved 内容分两形：不存在/dangling 写部分
  规范前缀并 NUL 结尾（实测为 would-be 目标全路径，
  深层不存在只写到首个不存在组件）；链接环/空路径/
  穿文件/文件尾斜杠/过长则 resolved 逐字节不动
  （预置 'Z' 全保留）。
- NULL 路径返回 NULL/EINVAL(22)（非 EFAULT），resolved
  不动；NULL/NULL 同样 EINVAL。
- resolved 缓冲太小：glibc 不查大小直接写全路径
  （fortified 构建 __realpath_chk 检出并 abort，实测；
  去 fortify 后写满全路径、返回同指针）。

## fail-before / pass-after

- fail-before：interp rc1
  `unknown extern 'realpath' (not implemented by the ocaml-sci interpreter)`。
  C 端在 glibc 默认特性集下已被前置 `<stdlib.h>` 声明，
  `-Werror=implicit-function-declaration` 可过、运行
  `r=/tmp`——与 access 不同，realpath 在 stdlib.h 内；
  本段仍加自声明覆盖严格 ISO/Windows 形状。
- pass-after：同最小 probe 双端 rc0 逐字 `r=/tmp`，生成 C
  带自声明 `extern char *realpath(const char *, char *);`。

## 实现

- `lib/pty_stubs.c` 新增 `sa_realpath` 通用 stub：Unix 无
  realpath 绑定，规范化走 glibc 本身，解析/校验序/errno
  全由 glibc 决定。调用方 errno 预置值传入并在调用前
  安装（为精确镜像成功时 EINVAL 泄漏与无组件形状保持
  预置）；resolved 用 PATH_MAX 栈缓冲、首字节预置 NUL，
  区分「失败写部分前缀」与「失败不动」两形。返回
  (ok, errno_after, contents)。
- `lib/interp.ml` 新增 realpath arm（access 之后）：
  NULL 路径先于 file_cstr 精确镜像 NULL/EINVAL 且
  resolved 不动；野路径走 file_cstr 响亮陷阱
  （stat/access 形状）。成功写全路径+NUL 并返回
  resolved 本身（interior 指针含），NULL resolved 新建
  blocks 表块（getcwd 形状，可 free）；失败写部分前缀
  （contents 非空时）或不动，返回 NULL；errno 一律按
  stub 回报值设置（含成功泄漏）。非指针 resolved
  Runtime_error、野块 check_bounds 陷阱（getcwd 形状）；
  缓冲太小由 check_bounds 零增长安全落全路径，不溢出。
  fs 族无 host-authority/policy 门，不新增。
- `lib/emit_c.ml`：realpath 入前置声明门控名单，access
  旁自声明 `extern char *realpath(const char *, char *);`；
  fs helper chunk 同名声明兼容。
- `test/test_sci.ml` 双端 pin + interp loud：/tmp/../tmp、
  /、/dev/null interior 指针、不存在与深层不存在部分
  前缀、空路径/穿文件/文件尾斜杠不动、目录尾斜杠、
  NULL 路径、NULL resolved 成功+free 与失败，逐字
  `fails=0 clean=0 e=22,42,22,2,2,2,20,20,22,22,22,2`。
  symlink 本身为序22 未实现，链接展开/dangling/环形状
  靠 probe 实测、未入 pin。

## 验证

- 全量 suite：**1125 passed; 1 failed; 0 skipped**
  （基线 1123 + 3 新：`emit_c realpath`、`interp realpath`、
  `interp realpath loud` 全 ok）。唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky 名单内，
  与本段无关。

## 残项与剩余

- 残项 19 逐项不变。
- 剩余未实现 interp libc direct 名 **47**（48-1）。
  下一名 symlink（序22，频次16）。
- 登记限制：野 resolved 指针 glibc 直接写穿，interp
  响亮陷阱安全侧；resolved 缓冲太小 glibc 溢出/
  fortified abort，interp 零增长安全落全路径；野路径
  file_cstr 响亮陷阱（glibc 形状未测，与 stat/access
  同口径）；Windows 无 realpath，_fullpath 不要求存在、
  失败形状不同，无前置声明，登记。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
