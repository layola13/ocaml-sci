# inventory153 freeifaddrs 真实现（2026-12-21）

muse relay 74375 序46（ococ 频次 0，fchown 之后）。基线
inventory152 头 `97eacc7c8d9909a084e0af05a9dd9741f5e68175`
（全量 suite 1187/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory153`，分支
`ruili-c-inventory153`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

- getifaddrs 活链表（本机 7 项，首项 lo）freeifaddrs
  无返回、errno 不动。
- freeifaddrs(NULL) 无操作、errno 不动，可重复。
- 同一链表二次 freeifaddrs 在 fork 子进程内 abort
  （double free，SIGABRT）；野指针（0x1000）segfault
  （SIGSEGV）；全零堆缓冲被当空链表走完并释放，不崩。

## 实现

- interp `"freeifaddrs"` arm（fchown 后）：interp 内尚无
  ifaddrs 来源——getifaddrs 序49 同序表内仍是 unknown
  extern，core sa_std_net 接口地址名返回 JSON、从不返回
  struct ifaddrs 链表——故合法程序今天能传的唯一指针是
  NULL，精确镜像无操作、errno 不动。非空指针走响亮
  Runtime_error 陷阱，是 glibc 对非链表值 abort/segfault
  的安全侧（全零缓冲走空链表形状登记为未镜像）；
  getifaddrs 段必须引入链表注册表并把此分支换成真释放
  与 double-free 形状，此处登记为接口边界，不得静默错值。
- emit_c 外层声明门 + fchown 旁自声明：原型需要
  struct ifaddrs，带受守卫的 `<ifaddrs.h>` include
  （closedir 形状），net helper chunk 的同头文件在旁兼容
  （include guard）。Windows 无此形状登记。C 端为真
  libc freeifaddrs。
- 双端 pin 逐字 `fails=0 e=42,42`（NULL 两次、errno
  预置 42 读回不动）；fail-before 双端确认（interp
  unknown extern 'freeifaddrs' rc1、生成 C 隐式声明
  -Werror 失败），pass-after 最小 probe 双端逐字
  `e=42`（C -O1/-O2 均同）。

## 读数

- checkpoint `70396cf`（unproven 标注，3 文件
  +122/-1）先行，RESULT 提交在后。
- 全量 suite：**1190 passed; 1 failed; 0 skipped**
  （基线 1187/1 + 3 新 pin `emit_c freeifaddrs`、
  `interp freeifaddrs`、`interp freeifaddrs loud` 全 ok；
  唯一失败名 `tls server asm 1302 mtls openssl`，
  已知 flaky，与本段无关）。
- 本地盘可用 126,130,823,168 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **22**（23-1）。下一名序47 getgid（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
