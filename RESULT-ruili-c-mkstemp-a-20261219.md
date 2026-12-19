# RESULT ruili-c mkstemp A（2026-12-19）

tmpnam 评估选项 A 落地。基线
`eeb3644047575c8b3367d78b433016578653b5c4`（已推送远程，
全量 893/1 tls flaky），本机 `~/workspace/ocaml-sci`，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连
25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按派工走）。探针 scratch
`~/workspace/ocaml-sci-tmp/mkstemp-a/`。

## 实现

解释器 `interp_mkstemp` 分支（lib/interp.ml +66 行含
注释）：模板须以 XXXXXX 结尾，否则 -1 并置 modelled
errno "Invalid argument"（EINVAL 形）；随机后缀
（pid+时间种子、62 字符集）O_RDWR|O_CREAT|O_EXCL
mode 600 原子创建，EEXIST 重试至多 1000 次，目录
缺失等失败 -1 置 errno 消息（ENOENT 形）；成功原地
改写模板尾六字节、返真实 fd（与 read/write/close
直连面同 fd 空间，fdopen 可接），成功不改 errno。
登记分叉：仅成功改写模板（glibc 失败后模板内容
未定、可能已改）；null 模板响亮失败（glibc 段
错误形不镜像，同 file 模型先例）。

emit_c（lib/emit_c.ml）：直连集补 mkstemp，POSIX
自声明原型 `extern int mkstemp(char *);`（!_WIN32
守卫，fileno/fdopen 先例形；Windows 无 mkstemp，
同 fileno 面登记）。

tmpnam/tempnam 保登记不镜像（glibc 自警告
dangerous，tmpnam-eval 选项 B/C 不取）。

## 探针与全量

新探针两例（interp mkstemp a、emit_c mkstemp a
同源差分，避具体随机名）：模板改写（尾六字节
changed、长度 31 不变）、fd>=0、fdopen "r+" 写
"hi" rewind 读回 104/105、remove 改写名成功；
坏模板 -1 + perror "bad: Invalid argument"，
目录缺失 -1 + perror "nodir: No such file or
directory"，stderr 分开捕获。

- fail-before 全量 **893 passed; 3 failed; 0
  skipped**，失败名恰两新探针 +
  `tls server asm 1302 mtls openssl` 既往 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c
  （cc -std=c99 -pedantic-errors）stdout/stderr
  逐字节 diff 一致 rc0，/tmp 无残留。
- pass-after 首跑 894/2（`emit_c core_http_client`
  与 tls flaky，两 mkstemp 探针 ok），重跑
  **896 passed; 0 failed; 0 skipped**，无失败名
  （896 = 基线 894 + 两新探针）。

## 提交链

- checkpoint `a8ae3c3`（探针入 test_sci，+161 行）
- 实现 `886223d`（interp 分支 + emit_c 直连/原型）
- 本 RESULT 提交收尾（新头见报告）

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点
待 muse 裁；tmpnam/tempnam、__errno_location 保
登记；recv sentinel 已裁保不变（63269）；剩余
stub 209 名全已裁集，待镜像 0。
