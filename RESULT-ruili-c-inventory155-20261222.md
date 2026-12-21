# RESULT inventory155 gethostbyaddr（2026-12-22）

段：ocaml-sci inventory155 `gethostbyaddr`（muse relay 74375 序48，
频次 0；前一名 inventory154 getgid 已完）。
基线：inventory154 头 `4ede9b783458f49fb8da766d6b76e7cca2c3a869`
（隔离分支 `ruili-c-inventory154` 已推 layola13/ocaml-sci 回读一致，
全量 suite 复跑 1193/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory155`，分支
`ruili-c-inventory155`，自基线 4ede9b7 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，h_errno 预置 99，-fno-builtin）

独立 C probe 三轮（只用本机解析，不依赖外网 DNS 语义；危险组合在
fork 子进程内测）。`struct hostent` 32 字节，布局与 inventory139
gethostbyname 实测一致（h_name +0、h_aliases +8、h_addrtype i32 +16、
h_length i32 +20、h_addr_list +24）。

- 校验先于地址解引用：合法组合只有 (type 0, len 4)、
  (type AF_INET=2, len>=4)、(type AF_INET6=10, len>=16)；其余
  （len 3、len 0、len 4 配 AF_INET6、type 999、type 1、type 0 配
  len 5/16、type -1）返回 NULL，errno=EAFNOSUPPORT(97)，
  h_errno=-1。NULL 地址配非法组合同样安全返回 NULL/97/-1。
- len 超过地址大小仍成功：len 5/16/100 配 AF_INET、len 17 配
  AF_INET6 均成功，h_length 为所给 len，地址字节读过输入缓冲
  （实测读到相邻字节）；len 100000 读过小缓冲段错误。
- 解析成功：127.0.0.1 → h_name=localhost，别名空，单地址，
  addrtype=2、length=4；::1 → localhost，别名
  [ip6-localhost, ip6-loopback]，addrtype=10、length=16。
  成功后 errno 置 0，h_errno 不动（残留 99）。
- 未解析（203.0.113.99、10.255.254.253、0.0.0.0、255.255.255.255、
  v6 未知）返回 NULL，errno 置 0，h_errno=1 (HOST_NOT_FOUND)。
- 静态存储：两次成功返回同一指针，第二次覆写旧指针读到的
  h_name；与 gethostbyname 的静态缓冲互不覆写（两指针不同，
  交叉调用后各自 h_name 保持）；失败后静态缓冲被覆写成垃圾
  （实测旧 h_name 变残片），内容未定义。
- NULL 地址配合法组合、负 len 配 AF_INET：子进程段错误（信号 11）。

## 实现

- `lib/pty_stubs.c`：新增 `sa_gethostbyaddr(addr, len, type,
  nulladdr, preset)` stub（sa_gethostbyname 形状）：以调用者 errno
  预置安装后调真 gethostbyaddr，hostent 内容在下一次调用覆写前
  拷出，返回同一 7 元组。NULL 地址仅在非法组合时透传（glibc
  校验先于解引用，实测安全），其余形状不进 stub。
- `lib/interp.ml`：`"gethostbyaddr"` arm（getgid 后）+ 外部声明
  + 状态字段 `hostent_addr_block`（与 gethostbyname 的
  `hostent_block` 分开，镜像两静态缓冲互不覆写）。len/type i32
  截断；合法组合下 NULL 地址或 len>4096 响亮陷阱（glibc 段错误
  形状登记）；地址字节经 funnel 读（过块零填充，glibc 读相邻
  内存，登记分歧）；errno 按 stub 回报设置（成功/未解析置 0、
  非法组合 97 均精确）；失败返回 NULL 并保留旧内容（glibc 覆写
  垃圾，登记分歧）；成功组装 32 字节 hostent 于复用块，指针字段
  经 overlay 往返，子块逐次新建、两数组 NULL 结尾。
- `lib/emit_c.ml`：`gethostbyaddr` 入外层声明门，getgid 旁
  guarded `<netdb.h>` + 自声明
  `extern struct hostent *gethostbyaddr(const void *, unsigned int, int);`；
  net helper chunk 的同名头文件兼容。Windows 仅 winsock 有此名，
  登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp loud
  检查：127.0.0.1 字段逐项、::1 同指针覆写与别名首字节、
  type 0 len 4、未知地址 NULL、len 3/type 999/NULL 非法组合
  NULL，errno 预置 42 逐项读回，len 5 成功 h_length=5。双端逐字
  `fails=0 e=0,0,0,0,97,97,97,0`；NULL 合法组合 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'gethostbyaddr'`；
  生成 C 无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'gethostbyaddr'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=1 e=0`（interp/C
  -O1/C -O2 一致）；pin 三端逐字
  `fails=0 e=0,0,0,0,97,97,97,0`。
- 全量 suite：**1196 passed; 0 failed; 0 skipped**（基线
  1193/0 + 3 新 pin `emit_c gethostbyaddr`、
  `interp gethostbyaddr`、`interp gethostbyaddr loud` 均 ok，
  无失败名）。
- checkpoint `b56c9a5`（unproven 标注，3 文件）；RESULT 提交见
  头号回报。
- 本地盘可用 125,980,717,056 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **20**
  （21-1）。
- 登记限制：h_errno 无 SA 表面不建模（未解析 1、非法组合 -1、
  成功不动均实测登记）；失败覆写静态缓冲为垃圾，interp 保留
  旧内容；NULL/负 len 合法组合 glibc 段错误，interp 响亮陷阱；
  len 上限 4096（glibc 大 len 读过缓冲段错误），过块地址字节
  零填充 vs glibc 读相邻内存；Windows 仅 winsock；地址/别名
  内容随宿主 NSS，pin 只钉 localhost/::1 的本机形状。
- 下一名序49 getifaddrs（频次 0），基线链 = 本段头推回读后；
  freeifaddrs 段（153）登记的接口边界在此段处理（链表注册表 +
  真释放）。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
