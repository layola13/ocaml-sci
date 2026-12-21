# inventory148 chown 真实现（2026-12-21）

muse relay 74375 序41（ococ 频次 0，abort 之后）。基线
inventory147 头 `1a58d3b7bde8437a9db9449858ff0789e4cfdadc`
（全量 suite 1174/0），隔离 worktree
`~/workspace/ocaml-sci-inventory148`，分支
`ruili-c-inventory148`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，root，errno 预置 42，-fno-builtin）

- 成功 0、errno 不动，uid/gid 精确设置（1000/1001 读回）；
  任一侧 -1 保持该侧（-1/-1 全保持、0/-1 只改 uid）；
  uid/gid 传 4294967295 与 -1 同形（保持不变）。
- 符号链接跟随：经链接 chown 改目标（1234/1235 读回）。
- 内核在 chown 时清 setuid/setgid 位：04755、02755 均
  读回 0755。
- dangling 链接、不存在、空串 -1/ENOENT(2)；穿文件
  -1/ENOTDIR(20)；超长 -1/ENAMETOOLONG(36)；NULL 路径
  -1/EFAULT(14)。

## 实现

- interp `"chown"` arm（mkfifo 后，chmod 形状）：
  file_cstr 路径、uid/gid i32 截断（C 声明 ABI cast，
  OCaml stub 恢复位形）、一次 `Unix.chown`，失败 errno
  经 unix_errno_code；NULL/野指针 file_cstr 响亮陷阱
  （glibc EFAULT，安全侧分歧，同 chmod/mkfifo 登记）。
  fs 家族 interp 无 host-authority/policy 门，不新增。
- emit_c 外层声明门 + mkfifo 旁自声明
  `extern int chown(const char *, unsigned int, unsigned int);`；
  fs helper chunk 同声明兼容。Windows 无 chown 登记。
- 双端 pin 9 项逐字
  `fails=0 clean=0,0,0 e=42,42,42,42,2,2,2,20,42`
  （含 metadata uid/gid 读回、链接跟随、setuid 位清除）；
  fail-before 双端确认（interp unknown extern rc1、生成 C
  隐式声明 -Werror 失败），pass-after 最小 probe 双端
  逐字 `r=0`。

## 读数

- checkpoint `9125926`（unproven 标注，3 文件）先行，
  RESULT 提交在后。
- 全量 suite：**1176 passed; 1 failed; 0 skipped**
  （基线 1174/0 + 3 新 pin `emit_c chown`、
  `interp chown`、`interp chown loud` 全 ok）。唯一失败名
  `emit_c core_http_client`，已知 flaky，与本段无关。
- 本地盘可用 126,537,564,160 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **27**（28-1）。下一名序42 chroot（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
