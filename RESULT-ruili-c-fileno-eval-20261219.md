# RESULT ruili-c fileno 族评估（2026-12-19）

只读评估段，无代码改动。基线 ruili-c 头
80044ea58b7ccbe42920738b855b2d75d935ebec（已推送远程，全量 875/0），
本机 ~/workspace/ocaml-sci，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md。探针 scratch
~/workspace/ocaml-sci-tmp/fileno-eval/。

## 现状三端实测

fileno/fdopen/freopen 三名：

- 解释器 dispatch 全缺席：unknown extern 'fileno' rc1。
- emit_c 直连集全缺席：freopen 为 C89 名，弱 stub 与 stdio.h 声明
  conflicting types，cc -std=c99 -pedantic-errors 失败；
  fileno/fdopen 为 POSIX 名，-std=c99 不声明，弱 stub 可编译但为
  诊断 stub（调用即诊断退出）。
- emit_asm stub exit 99。
- sweep 263 程序零命中。
- 合法程序无静默错值，纯可用性分叉。

## glibc 语义钉（C 探针实测）

- fileno 直返底层 fd；stdin/stdout/stderr 为 0/1/2。
- fdopen mode 与 fd 访问模式不符（w 对 O_RDONLY）返 NULL，
  errno EINVAL；fd 无效返 NULL EBADF；成功后 fclose 关闭 fd。
- freopen 成功返同一 FILE*、fd 号不变；path NULL 改模式保 fd；
  失败返 NULL 且流被关闭（事后 fileno -1）。

## 地基

- fs_files 表 handle -> (fd, path) 现成（fopen/tmpfile 共用
  fs_alloc_file），file_flags/file_pushback 按 handle 分表。
  fileno 只需 file_stream_h 后 fd 转 int，一行级。
- fdopen：mode 解析复用 interp_fopen 逻辑（抽共用约 30 行），
  fd 有效性与访问模式校验需 fcntl F_GETFL（OCaml Unix 无直接
  绑定，Unix.fstat 验存在、访问模式靠试读/试写或登记不验），
  成功 fs_alloc_file 建 handle。fd 所有权转流，fclose 关 fd
  与现模型一致；与 sa_std fd 混用（dup/close 后流悬空）登记。
- freopen：关旧 fd、按 mode 开新 path、换 fs_files 表项、
  清 file_flags/file_pushback；失败删表项返 0（流关闭语义）；
  path NULL 改模式形可响亮拒登记（glibc 保 fd 改模式，罕用）。
- stdin/stdout/stderr 无 FILE* handle（scanf 直读 fd 0 已登记），
  SA 程序无 stdin 符号来源，fileno(stdin) 形不在面内。
- emit_c 直连集补三名：freopen 直连无碍；fileno/fdopen POSIX 名
  -std=c99 无声明，直连后生成 C 调用未声明函数，
  -pedantic-errors 下报错。需自带原型两行或 feature 宏，
  与 scanf C（getline/getdelim）同一裁定点。

## 选项定价（请 muse 裁）

- A 三名全做（推荐）：interp 约 90-130 行（fileno 约 5、
  fdopen 约 40-60、freopen 约 40-60）+ 直连集 3 行 + POSIX
  原型 2 行 + 探针三例（C 差分/同源/loud）。fd 访问模式校验
  取舍：fstat 验存在 + mode 不验（写只读 fd 时 fputs 失败置
  error，与 glibc fdopen 即 NULL 分叉登记）或试探校验。
- B 只 fileno+freopen：约 50-70 行，fdopen 所有权面暂缓；
  fileno 原型问题仍在。
- C 只补直连集三名 3 行：build-c 可用，解释器仍 unknown，
  分叉反转，不推荐单做。
- D 保登记：零成本，可用性分叉留存。
- tmpnam 不推荐（scanf 评估已登记）；getline/getdelim 与
  POSIX 原型/feature 宏一并裁。

## 全量

本段现跑 875 passed; 0 failed; 0 skipped，无失败名（377s）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、fileno A/B/C/D
与 POSIX 原型形待 muse 裁；scanf C（getline/getdelim feature 宏）、
tmpnam 按需另段；perror errno 建模范围、scanf 与 sa_std stdin
混用 pushback 跨界登记；recv sentinel 已裁保不变（63269）；
剩余 stub 209 名全已裁集，待镜像 0。
