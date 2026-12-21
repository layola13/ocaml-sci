# inventory161 if_nametoindex 真实现（2026-12-22）

muse relay 74375 序54（ococ 频次 0，htons 之后）。
基线 inventory160 头 `9c458d4774b34568208d0f96370c65f4d4c974e5`
（全量 suite 1208/1 tls flaky），隔离 worktree
`~/workspace/ocaml-sci-inventory161`，分支
`ruili-c-inventory161`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮：

- `"lo"` 返回索引 1（本机），重复调用同值，errno 不动。
- 未知接口 `nosuchif99`、空串、尾空格名、15/16/63 字节
  超长名均返回 0，errno ENODEV（19）。
- NULL 名段错误（fork 子进程实测 signal 11），非 EFAULT。

## 实现

- interp `"if_nametoindex"` arm（htons 后）：`file_cstr`
  取名（NULL 走响亮陷阱，gethostbyname 形），经
  `lib/pty_stubs.c` 新增 `sa_if_nametoindex_errno` stub
  以建模 errno 预置真调 glibc，返回 (index, errno_after)
  写回 errno 槽；索引与 errno 形状均为 glibc 自身。
  旧 `sa_if_nametoindex` stub（IPv6 scope zone 解析）未动。
- emit_c 外层声明门 + htons 旁自声明
  `extern unsigned int if_nametoindex(const char *);`，
  与 net helper chunk 受守卫 `<net/if.h>` 同名原型并存
  兼容。Windows 有 iphlpapi if_nametoindex，非此形状，登记。
- 双端 pin（emit_c + interp 各一，另 interp loud 一）：
  lo/未知/空/63 字节/lo 重复五项 errno 预置 42 逐项读回。
  双端逐字 `fails=0 e=42,19,19,19,42 r=1,0,0,0,1`
  （lo 索引 1 为本机读数）。
- loud pin 首版用 `&name: ptr` 借用形传字面 0，在 arm
  之前陷 Trap_exn 崩 suite；改 plain `name: ptr` 形
  （gethostbyname loud 先例）后走 file_cstr 响亮陷阱。

## 验证

- fail-before：interp rc1 `unknown extern 'if_nametoindex'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'if_nametoindex'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=1 e=42`
  （C -O1/-O2 同）；pin 双端逐字
  `fails=0 e=42,19,19,19,42 r=1,0,0,0,1`。
- checkpoint `124e37d`（unproven 标注，4 文件 +163/-1）
  与 loud pin 修正 checkpoint `37a733a` 先行，
  RESULT 提交在后。
- 全量 suite **1211 passed; 1 failed; 0 skipped**
  （基线 1208/1 + 3 新 pin `emit_c if_nametoindex`、
  `interp if_nametoindex`、`interp if_nametoindex loud`
  全 ok）；唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky，
  与本段无关。suite 残留已清，工作树干净。
- 本地盘可用 125,420,683,264 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **14**（15-1）。下一名序55 inet_addr（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。
