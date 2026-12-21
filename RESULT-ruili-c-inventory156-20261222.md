# inventory156 getifaddrs 真实现（2026-12-22）

muse relay 74375 序49（ococ 频次 0，gethostbyaddr
之后）。基线 inventory155 头
`9c3d84a657f111e021c7c87932522a54966136a4`
（全量 suite 1196/0），隔离 worktree
`~/workspace/ocaml-sci-inventory156`，分支
`ruili-c-inventory156`。主树与远程 `ruili-c f7ae4a0`
未动；合入等 resweep99 放行后一起（muse 72303）。
repo AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。本段兑现 inventory153 登记的
freeifaddrs 接口边界：引入链表注册表，非空分支换成
真释放 + double-free 形状。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

- 成功返回 0、errno 不动、链表头经 ifap 写回；
  struct ifaddrs 56 字节，偏移 ifa_next 0、ifa_name 8、
  ifa_flags 16、ifa_addr 24、ifa_netmask 32、
  ifa_broadaddr 40、ifa_data 48。
- 本机链 7 项：lo/host0 AF_PACKET（ifa_data 为
  96 字节 rtnl_link_stats、netmask NULL、broadaddr 为
  link sockaddr 20 字节）、AF_INET（sockaddr_in
  16 字节、data NULL）、AF_INET6（sockaddr_in6
  28 字节、broadaddr/data NULL）。
- getifaddrs(NULL) 在 fork 子进程内段错误（SIGSEGV），
  不是 EFAULT 返回。两张活链表地址互异。
- freeifaddrs 活链表无返回、errno 不动；NULL 无操作
  可重复；二次 free abort（double free，SIGABRT）；
  free 链中间节点 abort（free(): invalid pointer）。

## 实现

- interp `"getifaddrs"` arm（gethostbyaddr 后）+
  `lib/pty_stubs.c` 新增 `sa_getifaddrs` stub：以调用者
  errno 预置真调 glibc，链表快照编码拷出（名、flags、
  addr/netmask/broadaddr/data 四个长度前缀字节串，
  sockaddr 按族大小拷：AF_INET 16、AF_INET6 28、
  AF_PACKET 20、未知族 16 字节 struct sockaddr 基形
  登记；ifa_data 按实测 96 字节），宿主链表随即以真
  freeifaddrs 释放，不泄漏进解释器。interp 在自有
  block 中重建 56 字节节点链（sockaddr block 为
  128 字节零填、族形镜像在基址，glibc 分配 slack
  实测多为零），头经 ifap 写回，并登记
  `ifaddrs_lists`：头 block id → 全链 block id。
  NULL/非指针 ifap 响亮 Runtime_error（glibc 段错误
  的安全侧）；失败时 rc/errno 透传、*ifap 不写
  （glibc 出错时未定义，登记）。
- interp `"freeifaddrs"` arm 换真释放（inventory153
  接口边界兑现）：NULL 无操作 errno 不动；已登记的
  活链表头真释放（注册表项与全链 block 及 overlay
  一并移除，errno 不动）；二次 free、链中间节点、
  野指针、全零缓冲均非已登记头，走响亮
  Runtime_error（glibc abort/段错误的安全侧；全零
  缓冲走空链表形状仍登记未镜像）。
- emit_c 外层声明门 + gethostbyaddr 旁自声明：受守卫
  `<ifaddrs.h>` include（freeifaddrs 形状）+
  `extern int getifaddrs(struct ifaddrs **);`，net
  chunk 同头文件兼容；Windows 无此形状登记。C 端为
  真 libc getifaddrs/freeifaddrs。
- 双端 pin 逐字 `fails=0 e=42,42,42,42`（递归走链
  count>2、头名/flags/地址族/第二节点、free 后
  errno 不动、整周期重复、free NULL）；fail-before
  双端确认（interp unknown extern rc1、生成 C 隐式
  声明 -Werror 失败——注意同程序带 freeifaddrs 时
  其 `<ifaddrs.h>` 会掩盖缺口，故 fail-before 用
  getifaddrs-only 探针），pass-after 最小 probe 双端
  逐字 `r=0 e=42 ok=1`（C -O1/-O2 均同）。另加
  三条响亮 pin：getifaddrs(NULL)、freeifaddrs
  double-free、freeifaddrs 中间节点。

## 读数

- checkpoint `c86188a`（unproven 标注，3 文件
  +416/-34）先行，pin 与 RESULT 提交在后。
- 全量 suite：**1201 passed; 0 failed; 0 skipped**
  （基线 1196/0 + 5 新 pin `emit_c getifaddrs`、
  `interp getifaddrs`、`interp getifaddrs loud`、
  `interp freeifaddrs double-free loud`、
  `interp freeifaddrs interior loud` 全 ok，
  无失败名）。
- 本地盘可用 125,881,163,776 B。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **19**（20-1）。下一名序50 getpeername（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
