# RESULT inventory139 gethostbyname（2026-12-21）

段：ocaml-sci inventory139 `gethostbyname`（muse relay 74375 序32，
ococ 实际调用频次 2；前一名 inventory138 getuid 已完）。
基线：inventory138 头 `29732c167f400771812f865c9e3ec98189fd8de2`
（隔离分支 `ruili-c-inventory138` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1148/1 flaky）。
隔离：worktree `~/workspace/ocaml-sci-inventory139`，分支
`ruili-c-inventory139`，自基线 29732c1 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 四轮（只用本机解析，不依赖外网 DNS 语义）+ OCaml
`Unix.gethostbyname` 同形 probe 一轮。`struct hostent` 32 字节：
h_name ptr +0、h_aliases ptr +8、h_addrtype i32 +16、h_length i32
+20、h_addr_list ptr +24（offsetof 实测）。

- numeric（inet_aton）名成功：`127.0.0.1`、`1.2.3`（→1.2.0.3）、
  `127.1`、`0177.0.0.1`（八进制）、`2130706433`、`0`、
  `4294967295`、`1.2.65535`、`1.16777215` 均成功，h_name 为输入
  原样，aliases 空，单地址，addrtype=2、length=4，errno 与
  h_errno 均不动。
- numeric 形但非法返回 NULL，errno 不动、h_errno=1
  (HOST_NOT_FOUND)：`256.1.1.1`、`1.2.3.4.5`、`08.0.0.1`、
  `1..2`、`4294967296`、`1.2.65536`、IPv6 字面量 `::1`、
  `fe80::1`、`::ffff:127.0.0.1`。
- NSS 名成功：`localhost`（大小写不敏感）h_name=localhost，
  aliases=[ip6-localhost, ip6-loopback]，地址
  [127.0.0.1, 127.0.0.1]（本机 /etc/hosts v4/v6 两行合并形状）；
  `ip6-localhost` 规范名回 localhost。成功后 errno 被置 0，
  h_errno 残留 1。
- NSS 名拒绝返回 NULL，errno 置 0：空串 h_errno=3
  (NO_RECOVERY)；含空格、`..`、`-bad-`、超长名 h_errno=1。
  本机 DNS 对未知合法名有通配解析（198.18.x.x），故拒绝形状只
  以非法名实测，不依赖外网。
- 静态存储：两次成功返回同一指针，第二次覆写后经旧指针读到
  新 h_name。失败后静态缓冲被覆写成垃圾（实测旧 h_name 变
  残片/空串），内容未定义。
- NULL 名子进程段错误（信号 11）。
- OCaml `Unix.gethostbyname` 字段形状与 glibc 全一致，但失败
  抛 Not_found 且不报 errno 形状，故不用它做镜像。

## 实现

- `lib/pty_stubs.c`：新增 `sa_gethostbyname(name, preset)` stub
  （realpath/utimes 先例）：以调用者 errno 预置安装后调真
  gethostbyname，hostent 内容在下一次调用覆写前拷出，返回
  (found, errno_after, h_name, aliases NUL 连接, h_addrtype,
  h_length, 地址原始字节拼接)。NSS/DNS 与 errno 形状均为
  glibc 自持。
- `lib/interp.ml`：`"gethostbyname"` arm（getuid 后）+ 外部声明
  + 状态字段 `hostent_block`。file_cstr 取名（NULL 响亮陷阱，
  glibc 段错误登记）；errno 按 stub 回报设置（numeric 不动、
  NSS 置 0 均精确）；失败返回 NULL；成功组装 32 字节 hostent
  于一块复用块（errno_slot 形，静态覆写形状：同指针、旧指针
  读新内容），指针字段经 overlay 往返，h_name/aliases/地址
  子块逐次新建、两数组 NULL 结尾。失败保留旧内容（glibc
  覆写垃圾，登记分歧）。
- `lib/emit_c.ml`：`gethostbyname` 入外层声明门，getuid 旁
  guarded `<netdb.h>` + 自声明
  `extern struct hostent *gethostbyname(const char *);`；
  net helper chunk 的同名头文件兼容。Windows 仅 winsock 有此
  名，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp
  loud 检查：numeric 字段逐项（h_name 字节、addrtype/length、
  aliases 空、地址字节、两数组 NULL 结尾）、localhost 规范名
  与首地址、静态同指针覆写、badnum/空/::1/空格名 NULL，
  errno 预置 42 逐项读回。双端逐字
  `fails=0 e=42,0,42,42,0,42,0`；NULL 名 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'gethostbyname'`；
  生成 C 无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'gethostbyname'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=1 e=42`；pin
  interp/C -O1/C -O2 三端逐字
  `fails=0 e=42,0,42,42,0,42,0`。
- 全量 suite：**1151 passed; 1 failed; 0 skipped**（基线
  1148/1 + 3 新 pin `emit_c gethostbyname`、
  `interp gethostbyname`、`interp gethostbyname loud` 均 ok；
  唯一失败名 `tls server asm 1302 mtls openssl`，已知 flaky，
  与本段无关）。
- checkpoint `fe4ac41`（unproven 标注，4 文件 +431/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 127,310,389,248 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **36**
  （37-1）。
- 登记限制：h_errno 无 SA 表面不建模（拒绝 1、空名 3、NSS
  成功残留 1 均实测登记）；失败覆写静态缓冲为垃圾，interp
  保留旧内容；NULL 名 glibc 段错误，interp 响亮陷阱；
  Windows 仅 winsock；gethostbyname2/gethostbyaddr 不在本段
  范围（序表外另名）；地址/别名内容随宿主 NSS，pin 只钉
  localhost/numeric 的本机形状。
- 下一名按 74375 序表续派（序33 起，读 inventory108 RESULT
  序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
