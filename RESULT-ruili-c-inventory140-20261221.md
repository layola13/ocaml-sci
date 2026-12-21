# RESULT inventory140 gethostname（2026-12-21）

段：ocaml-sci inventory140 `gethostname`（muse relay 74375 序33，
ococ 实际调用频次 2；前一名 inventory139 gethostbyname 已完）。
基线：inventory139 头 `d7035799ebcc394a369b42650b8cffbf7226075b`
（隔离分支 `ruili-c-inventory139` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1151/1 tls flaky）。
隔离：worktree `~/workspace/ocaml-sci-inventory140`，分支
`ruili-c-inventory140`，自基线 d703579 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮（本机主机名长 12，缓冲预填 0xAA；NULL/野指针
形状在 fork 子进程测，fortify 关闭后复测一致）：

- len 大于主机名长：返回 0，写主机名 + NUL，NUL 之后字节不动，
  errno 不动。len 恰为名长+1 同形成功。
- 0 < len <= 名长：返回 -1，errno=36 (ENAMETOOLONG)，且已把
  主机名前 len 字节写入缓冲（无 NUL；len=名长时整名无 NUL，
  len=1 只写首字节），其余字节不动。
- len=0：返回 -1，errno=36，缓冲逐字节不动；NULL 缓冲 len=0
  同为 -1/36（长度检查在先，不解引用）。
- NULL 或野指针（0x1000）len>0：子进程段错误（信号 11）。
- len=(size_t)-1（负 i64 形）：成功返回 0，errno 不动，只写
  名 + NUL。

## 实现

- `lib/interp.ml`：`"gethostname"` arm（gethostbyname 后）。
  len=0 先行 -1/36（NULL 缓冲亦然，镜像 glibc 校验序）；
  否则 decode_ptr 取缓冲（NULL/非指针响亮 Runtime_error，
  野块/负偏移 check_bounds 陷阱，glibc 段错误登记），
  `Unix.gethostname` 取真实主机名（sa_env_hostname 同源）；
  len 按 size_t 无符号比较：大于名长写名 + NUL 返回 0、
  errno 不动，内点指针含；len 不大于名长写前 len 字节
  （无 NUL）返回 -1/36。只写实际字节数，不按 len 扩块。
- `lib/emit_c.ml`：`gethostname` 入外层声明门，gethostbyname
  旁自声明 `extern int gethostname(char *, size_t);`；net
  helper chunk 的同名自声明兼容。Windows 仅 winsock 有此名，
  登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp）+ interp
  loud 检查：大缓冲成功（名长 0<len<200、远端预置字节不动）、
  恰好 len=名长+1 成功逐字一致且 NUL 后不动、len=名长
  -1/36 整名无 NUL 且后字节不动、len=1 -1/36 首字节、
  len=0 -1/36 缓冲不动、NULL+0 -1/36、len=-1 成功逐字一致、
  内点指针成功且前缀不动，errno 预置 42 逐项读回。双端逐字
  `fails=0 e=42,42,36,36,36,36,42,42`；NULL+256 loud 检查通过。

## 验证

- fail-before：interp rc1 `unknown extern 'gethostname'`；
  生成 C 无声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'gethostname'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0 e=42 b0=104`；
  pin 双端逐字 `fails=0 e=42,42,36,36,36,36,42,42`。
- 全量 suite：**1155 passed; 0 failed; 0 skipped**（基线
  1151/1 + 3 新 pin `emit_c gethostname`、
  `interp gethostname`、`interp gethostname loud` 均 ok；
  基线 tls flaky 本轮通过，无失败名）。
- checkpoint `8d13d45`（unproven 标注，3 文件 +291/-1）；
  RESULT 提交见头号回报。
- 本地盘可用 127,214,223,360 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **35**
  （36-1）。
- 登记限制：NULL/野指针 len>0 glibc 段错误，interp 响亮
  陷阱；主机名内容随宿主，pin 只钉形状不钉字符串（名长
  须 0<len<200）；Windows 仅 winsock；sethostname 不在本段
  范围（序表外另名）。
- 下一名按 74375 序表续派（序34 recv 起，读 inventory108
  RESULT 序表核对），基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
