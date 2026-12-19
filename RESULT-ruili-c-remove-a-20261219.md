# RESULT ruili-c remove A（2026-12-19）

remove+rename 两分支完工 PASS。基线
`4eaffa59e6d6a7fbe27979f32020431a72d000c9`（已推送远程，
全量 887/0），本机 `~/workspace/ocaml-sci`，工作树干净，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，
未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工
走）。先读 remove 评估 RESULT，执行选项 A。探针 scratch
`~/workspace/ocaml-sci-tmp/remove-a/`。

## 提交链

- checkpoint `d86e9a2549384e17138be7b4fd0e2559d1f40ea9`
  （探针入 test_sci，+225 行）
- 实现 `5112a40bb61e3d2b7a725a06da8585727418eb74`
  （lib/interp.ml +57、lib/emit_c.ml 直连集补 remove）
- RESULT 本提交（新头）

## 实现

解释器两分支 remove/rename；emit_c libc 直连集补 remove
（rename 已在集内），弱 stub 与 stdio.h 冲突消除。glibc
形：rename 覆盖替换、缺失源 -1 置 ENOENT、成功不改 errno；
remove 文件 0、缺失 -1 置 ENOENT、空目录 unlink 失败
EISDIR 后 rmdir 回退成功且 errno 残留 EISDIR（镜像
glibc）、非空目录 -1 置 rmdir 的 ENOTEMPTY。失败经
file_errno 消息串模型（errno A 后 perror 面对齐）。
null 路径响亮拒（file_cstr）。tmpnam 保登记（glibc 自
警告 dangerous，不推荐面）。

## 探针与全量

新探针三例（interp remove a、emit_c remove a 同源差分、
interp remove loud 三形），stderr 分开捕获断言（errno A
形）。glibc 语义 C 探针顺序实测钉（空目录残留 errno、
非空 ENOTEMPTY、rename 覆盖/缺失）。

- 手工 fail-before：解释器 unknown extern 'remove' rc1；
  build-c remove 弱 stub 与 stdio.h conflicting types，
  cc -std=c99 -pedantic-errors 失败。
- fail-before 全量 **888 passed; 2 failed; 0 skipped**，
  恰两新探针（interp/emit_c remove a），loud 先绿，
  无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）stdout/stderr 逐字节
  diff 一致 rc0，/tmp 无残留。
- pass-after 全量首跑 888/2（asm e2e pty、tls server
  asm 1302 mtls openssl 两已知 flaky，三新探针 ok），
  重跑 **890 passed; 0 failed; 0 skipped**，无失败名
  （890 = 基线 887 + 三新探针；suite 残留已删未提交）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse
裁；tmpnam 保登记、errno B/C 按需另段；recv sentinel
已裁保不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
