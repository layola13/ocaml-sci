# RESULT ruili-c inventory130 lseek（2026-12-21）

段：ocaml-sci c 前端 inventory130，muse relay 74375 序23
（ococ 实际调用频次 14，前一名 inventory129 symlink 已完）。

## 基线与隔离

- 基线 inventory129 头
  `3d2522267735f8231e90989c912dee22ce2c9a94`（隔离分支
  `ruili-c-inventory129` 已推 layola13/ocaml-sci 回读一致，
  全量 suite 1128/1 tls flaky）。
- 隔离 worktree `~/workspace/ocaml-sci-inventory130`，分支
  `ruili-c-inventory130`，自基线新建。主树
  `~/workspace/ocaml-sci`（ee5ca90 + resweep99 RESULT
  未提交）未动；远程 `ruili-c` 仍 f7ae4a0；合入等
  resweep99 放行后一起（muse 72303）。不碰 SAB，不用
  25027。
- checkpoint `78c73e4`（unproven 标注，3 文件 +394/-1）先于
  全量 suite 提交。
- 工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
  repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径
  执行（前段先例），在此登记。
- 本机 df avail 128,061,128,704 B。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe（10 字节文件 + pipe/目录//dev/null/socket/
O_PATH/append/sparse）实测：

- SEEK_SET/CUR/END 成功回新 offset、errno 预置 42 不动；
  越 EOF、2^62、INT64_MAX offset 皆成功。
- 失败 -1 + errno、位置不变：负结果 offset、CUR/END
  溢出、目录 SEEK_END、非法 whence（5/-1/99）EINVAL(22)；
  坏/负/已关/O_PATH fd EBADF(9)；pipe/socket ESPIPE(29)。
- 校验序：fd 先于 whence（坏 fd + whence5/SEEK_DATA 仍
  EBADF；pipe + whence5 是 EINVAL 非 ESPIPE；目录、
  /dev/null 非法 whence 亦 EINVAL）。
- 目录 fd SET/CUR 成功；/dev/null 任意 whence/offset
  （含负）回 0；O_APPEND 可 seek、写仍落文件尾。
- SEEK_DATA/HOLE(3/4)：普通文件按 extent 图回答
  （sparse DATA 0 回首个 data extent、HOLE 0 回 0、
  越尾 DATA/HOLE -1/ENXIO(6)）；pipe/socket ESPIPE、
  目录 EINVAL、/dev/null 回 0、坏/O_PATH EBADF。

## fail-before / pass-after

- fail-before：interp rc1
  `unknown extern 'lseek' (not implemented by the ocaml-sci interpreter)`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'lseek'`。
- pass-after：同最小 probe（文件 fd SET 5）双端 rc0 逐字
  `r=5`（C 端 -O1），生成 C 带自声明
  `extern long lseek(int, long, int);`；pin 双端
  （interp / C -O1）逐字一致（见下）。

## 实现

- `lib/interp.ml` 新增 lseek arm（symlink arm 之后）：
  fd/whence 截 i32、offset 全 i64（read/dup 形，裸宿主
  fd 号）。whence 0/1/2 一次 Unix.LargeFile.lseek，内核
  offset 与别名/stdio 流共享同 C；成功回新 offset 且
  errno 不动，失败 -1 + unix_errno_code 模型 errno。
  whence 越界按实测校验序：先验 fd（fstat 失败或
  fdinfo O_PATH 位 → EBADF，fdopen 先例），非法 whence
  EINVAL；SEEK_DATA/HOLE 保留实测错误形（EBADF/
  ESPIPE pipe·socket/EINVAL 目录），glibc 需查 extent
  图处（普通/字符/块设备）响亮陷阱安全侧——OCaml Unix
  无此形，近似回答会静默错值。fs 族无
  host-authority/policy 门，不新增。
- `lib/emit_c.ml`：lseek 入前置声明门控名单，
  symlink 旁自声明 `extern long lseek(int, long, int);`；
  fs helper chunk 同名声明兼容。
- `test/test_sci.ml` 双端 pin + interp loud：SET 3 后
  read 落位字节、CUR/END、越 EOF、负结果 EINVAL 且
  位置不变、CUR 负越界、非法 whence、坏 fd、坏 fd +
  非法 whence 校验序、pipe ESPIPE 与 pipe + 非法
  whence EINVAL、目录 SET 成功/END EINVAL、2^62 与
  +1、INT64_MAX CUR 溢出 EINVAL、close 后 EBADF，
  逐字
  `fails=0 clean=0,0 r=3,6,6,15,-1,15,-1,-1,-1,-1,-1,-1,5,-1,4611686018427387904,4611686018427387905,-1,-1 e=42,42,42,42,22,42,22,22,9,9,29,22,42,22,42,42,22,9`；
  loud pin 为 /dev/null SEEK_DATA 响亮陷阱（普通文件
  同分支）。

## 验证

- 全量 suite：**1131 passed; 1 failed; 0 skipped**
  （基线 1128 + 3 新：`emit_c lseek`、`interp lseek`、
  `interp lseek loud` 全 ok）。
  唯一失败名 `tls server asm 1302 mtls openssl`，
  已知 flaky 名单内，与本段无关。

## 残项与剩余

- 残项 19 逐项不变。
- 剩余未实现 interp libc direct 名 **45**（46-1）。
- 登记限制：SEEK_DATA/SEEK_HOLE 在 glibc 查 extent
  图处 interp 响亮陷阱安全侧（错误形已对齐实测）；
  /proc 不可用时 O_PATH fd + 越界 whence 未验；
  Windows 无 lseek，_lseek 由 fs helper chunk 映射、
  前置守卫无声明，登记。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
