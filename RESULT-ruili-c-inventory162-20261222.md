# inventory162 inet_addr 真实现（2026-12-22）

muse relay 74375 序55（ococ 频次 0，if_nametoindex 之后）。
用户本人 2026-12-22 09:49 CST 令「你继续做你的工作」放行续派。
基线 inventory161 头 `3051c7c416a7418440233b02d13476518f0c5683`
（全量 suite 1211/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory162`，分支
`ruili-c-inventory162`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮（45 形）：

- inet_aton 语法：四段 `127.0.0.1`、缩写 `127.1`/`127.0.1`/
  单数 `2130706433` 均 127.0.0.1；每段 hex `0x`、octal 前导
  `0`（`0x7f.1`、`0177.0.0.1`、`1.2.3.04`）；末段超宽跨剩余
  字节（`1.2.300`=1.2.1.44、`1.70000`=1.1.17.112）。
- 尾随空白及其后任意垃圾被忽略（`1.2.3.4 `、`1.2.3.4 x`、
  `1 .2.3.4` 按 `1` 解析均成功）。
- 失败返回 INADDR_NONE `0xffffffff`，与 `255.255.255.255`
  同位不可分：空串、垃圾、首空格、段越界（`256.0.0.1`、
  `1.2.65536`、`4294967296`）、octal 非法 `08`/`09`、五段、
  `1..2.3`、尾点、负号、`0x` 无数字均失败。
- errno 成功失败均不动（预置 42 全程 42）。
- NULL 段错误（fork 子进程实测 signal 11），非 EFAULT。

## 实现

- interp `"inet_addr"` arm（if_nametoindex 后）：`file_cstr`
  取名（NULL 走响亮陷阱，gethostbyname 形），经
  `lib/pty_stubs.c` 新增 `sa_inet_addr_errno` stub 以建模
  errno 预置真调 glibc，返回 (地址位零扩展 int64,
  errno_after) 写回 errno 槽；inet_aton 语法与 errno 形状
  均为 glibc 自身，不自创解析。零扩展与生成 C 对 unsigned
  返回的 cast 一致（i32 声明下 INADDR_NONE 打印 -1、
  两端 eq 自洽）。
- emit_c 外层声明门 + if_nametoindex 旁自声明
  `extern unsigned int inet_addr(const char *);`，与 net
  helper chunk 受守卫 `<arpa/inet.h>` 同名原型（in_addr_t
  即 unsigned int）并存兼容。Windows 有 winsock inet_addr，
  非此形状，登记。
- 双端 pin（emit_c + interp 各一，另 interp loud 一）：
  127.0.0.1/255.255.255.255/256.0.0.1/127.1/0x7f000001/
  空串/`1.2.3.4 ` 七项 errno 预置 42 逐项读回。
  双端逐字
  `fails=0 e=42,42,42,42,42,42,42 r=16777343,-1,-1,16777343,16777343,-1,67305985`。

## 验证

- fail-before：interp rc1 `unknown extern 'inet_addr'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'inet_addr'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=16777343 e=42`
  （C -O1/-O2 同）；pin 双端逐字见上。
- checkpoint `9e1c2b4`（unproven 标注，4 文件 +190/-1）
  先行，RESULT 提交在后。
- 全量 suite **1214 passed; 1 failed; 0 skipped**
  （基线 1211/1 + 3 新 pin `emit_c inet_addr`、
  `interp inet_addr`、`interp inet_addr loud` 全 ok）；
  唯一失败名 `tls server asm 1302 mtls openssl`，已知
  flaky，与本段无关。suite 残留已清，工作树干净。
- 本地盘可用 125,260,517,376 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **13**（14-1）。下一名序56 inet_ntop（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。
