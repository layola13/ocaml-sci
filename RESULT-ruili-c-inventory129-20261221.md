# RESULT ruili-c inventory129 symlink（2026-12-21）

段：ocaml-sci c 前端 inventory129，muse relay 74375 序22
（ococ 实际调用频次 16，前一名 inventory128 realpath 已完）。

## 基线与隔离

- 基线 inventory128 头
  `ae3d967d8d5032c90fbd90b8537ee8df294114f8`（隔离分支
  `ruili-c-inventory128` 已推 layola13/ocaml-sci 回读一致，
  全量 suite 1125/1 tls flaky）。
- 隔离 worktree `~/workspace/ocaml-sci-inventory129`，分支
  `ruili-c-inventory129`，自基线新建。主树
  `~/workspace/ocaml-sci`（ee5ca90 + resweep99 RESULT
  未提交）未动；远程 `ruili-c` 仍 f7ae4a0；合入等
  resweep99 放行后一起（muse 72303）。不碰 SAB，不用
  25027。
- checkpoint `eef0c52`（unproven 标注，3 文件 +286/-1）先于
  全量 suite 提交。
- 工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
  repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径
  执行（前段先例），在此登记。
- 本机 df avail 128,174,845,952 B。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（fixture 目录 + 文件）实测：

- target 字符串原样存入、从不解析：相对、绝对、dangling/
  不存在目标、尾斜杠 target、`.` target 全部成功 r=0、
  errno 预置 42 不动；readlink 往返存入字符串，lstat
  mode 0o120777、size=target 长度。
- 失败 -1 + errno：linkpath 已存在（文件/符号链接/目录
  皆然）EEXIST(17)；父目录不存在、target 或 linkpath
  空字符串、新 linkpath 尾斜杠 ENOENT(2)；父路径穿
  普通文件 ENOTDIR(20)；任一侧过长（4999 字节）
  ENAMETOOLONG(36)。
- NULL target 或 linkpath -1/EFAULT(14)；target 先于
  linkpath 存在性校验（NULL target + 已存在 linkpath
  回 EFAULT 而非 EEXIST）。

## fail-before / pass-after

- fail-before：interp rc1
  `unknown extern 'symlink' (not implemented by the ocaml-sci interpreter)`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'symlink'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`（C 端
  -O1），生成 C 带自声明
  `extern int symlink(const char *, const char *);`；
  pin 双端（interp / C -O1 / C -O2）逐字一致
  `fails=0 clean=0,0,0,0 e=42,42,17,17,17,2,20,2,2,2`。

## 实现

- `lib/interp.ml` 新增 symlink arm（link arm 之后）：
  两个 file_cstr 路径一次 Unix.symlink，link 形状、
  参数含义互换；成功 0 且 errno 不动，失败 -1 +
  unix_errno_code 模型 errno。NULL/野路径走 file_cstr
  响亮陷阱且 target 先查（与 glibc 校验序同序），
  link/stat/access 同口径安全侧分歧。fs 族无
  host-authority/policy 门，不新增。
- `lib/emit_c.ml`：symlink 入前置声明门控名单，
  realpath 旁自声明
  `extern int symlink(const char *, const char *);`；
  fs helper chunk 同名声明兼容。
- `test/test_sci.ml` 双端 pin + interp loud：相对
  target 成功 + readlink 往返 + lstat kind/size、
  dangling 成功 + readlink 往返、已存在三形 EEXIST、
  父不存在/空 target/空 linkpath/尾斜杠 linkpath
  ENOENT、穿文件 ENOTDIR，逐字
  `fails=0 clean=0,0,0,0 e=42,42,17,17,17,2,20,2,2,2`。

## 验证

- 全量 suite：**1128 passed; 1 failed; 0 skipped**
  （基线 1125 + 3 新：`emit_c symlink`、
  `interp symlink`、`interp symlink loud` 全 ok）。
  唯一失败名 `tls server asm 1302 mtls openssl`，
  已知 flaky 名单内，与本段无关。

## 残项与剩余

- 残项 19 逐项不变。
- 剩余未实现 interp libc direct 名 **46**（47-1）。
  下一名 lseek（序23，频次14）。
- 登记限制：NULL/野路径 glibc -1/EFAULT，interp
  file_cstr 响亮陷阱安全侧（校验序同序）；Windows 无
  symlink，CreateSymbolicLink 有特权形状且前置守卫
  无声明，登记。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
