# inventory163 inet_ntop 真实现（2026-12-22）

muse relay 74375 序56（ococ 频次 0，inet_addr 之后）。
授权：用户 2026-12-17 主动令 + 2026-12-20「非必要不要
弹出授权/你自己决定」+ 2026-12-22 09:49「继续做你的
工作」。基线 inventory162 头
`53942591cd6c1dcc2b7ae1e6c9a0e0e50226c4c2`（全量 suite
1214/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory163`，分支
`ruili-c-inventory163`。主树与远程 `ruili-c f7ae4a0`
未动；合入等 resweep99 放行后一起（muse 72303）。
repo AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。纸面探针规格（prep-inventory162-163
2026-12-22 03:00）已参考，语义以实测为准。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮（哨兵字节 `X` 填 dst，逐项读回
返回值/errno/dst 内容，NULL 形 fork 子进程）：

- 成功返回 dst 本身，写文本加 NUL、NUL 之后不动，
  errno 不动：AF_INET `127.0.0.1`/`0.0.0.0`/
  `255.255.255.255`；AF_INET6 `::1`/`::`/`fe80::1`/
  `2001:db8::1`/`2001:db8:85a3:8d3:1319:8a2e:370:7334`
  全形/`::ffff:127.0.0.1` v4-mapped/`2001::1`。
  size 恰好 strlen+1 成功。
- size 差一字节、size 1、size 0 均失败 NULL +
  ENOSPC(28)，dst 逐字节全不动，无部分写入。
  size -1（socklen_t 截断为巨大值）成功。
- 未知 af（999/AF_UNIX/0/-1）失败 NULL +
  EAFNOSUPPORT(97)，dst 不动；af 检查最先：
  坏 af + size 0 仍 97，坏 af + NULL src/dst
  仍 97 不崩。
- 合法 af 下 NULL src 段错误（signal 11），
  size 0 亦然（先格式化后查 size）；NULL dst
  文本放得下时段错误，size 0 时返回 ENOSPC
  失败不崩。均非 EFAULT。

## 实现

- interp `"inet_ntop"` arm（inet_addr 后）：af 先
  截断 i32、size 截断 u32（socklen_t 形，负 i64
  成巨大 bound 与生成 C cast 一致）。未知 af 不碰
  src/dst 直接经 stub 得 97；合法 af 读 src 原始
  4/16 字节（NULL 走响亮陷阱，gethostname 形），
  经 `lib/pty_stubs.c` 新增 `sa_inet_ntop_errno`
  stub 以建模 errno 预置真调 glibc 格式化，返回
  (Some 文本 | None, errno_after) 写回 errno 槽；
  失败返 0 且 dst 不动（NULL dst + size 0 的
  ENOSPC 形自洽），成功只写文本加 NUL 并返回
  dst 本身（NULL dst 走响亮陷阱）。文本形状与
  errno 形状均为 glibc 自身，不自创格式化；
  stub 内 size 封顶 64（结果至多 46 字节，封顶
  不改变成功/ENOSPC 判定）。
- emit_c 外层声明门 + inet_addr 旁自声明
  `extern const char *inet_ntop(int, const void *, char *, unsigned int);`，
  与 net helper chunk 受守卫 `<arpa/inet.h>` 同名
  原型（socklen_t 即 unsigned int）并存兼容。
  Windows 有 ws2tcpip inet_ntop，非此形状，登记。
- 双端 pin（emit_c + interp 各一，另 interp loud
  一）：127.0.0.1/::1/fe80::1/::ffff:127.0.0.1
  成功四项（r=dst、memcmp 逐字、NUL 后哨兵）、
  size 9/size 0 ENOSPC 两项（dst 哨兵不动）、
  af 999、af 999+NULL+size 0、NULL dst+size 0、
  size -1 共十项 errno 预置 42 逐项读回。
  双端逐字
  `fails=0 e=42,42,42,42,28,28,97,97,28,42`。

## 验证

- fail-before：interp rc1 `unknown extern 'inet_ntop'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'inet_ntop'`。
- pass-after：同最小 probe 双端 rc0 逐字
  `r=127.0.0.1 e=42`（C -O1/-O2 同）；pin 双端
  逐字见上。
- checkpoint `ce4b838`（unproven 标注，4 文件）
  先行，RESULT 提交在后。
- 全量 suite **1218 passed; 0 failed; 0 skipped**
  （基线 1214/1 + 3 新 pin `emit_c inet_ntop`、
  `interp inet_ntop`、`interp inet_ntop loud`
  全 ok，本轮 tls flaky 未现）；失败名无。
  suite 残留已清，工作树干净。
- 本地盘可用 125,176,246,272 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **12**（13-1）。下一名序57 nanosleep（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。
