# RESULT inventory138 getuid（2026-12-21）

段：ocaml-sci inventory138 `getuid`（muse relay 74375 序31，ococ
实际调用频次 3；前一名 inventory137 fsync 已完）。
基线：inventory137 头 `68f7e5f78382cece0fb5a6ee1051111c9585a1ad`
（隔离分支 `ruili-c-inventory137` 已推 layola13/ocaml-sci 回读一致，
全量 suite 1147/0）。
隔离：worktree `~/workspace/ocaml-sci-inventory138`，分支
`ruili-c-inventory138`，自基线 68f7e5f 起。主树 `~/workspace/ocaml-sci`
（ee5ca90 + resweep99 RESULT 未提交）不动；远程 `ruili-c` 仍 f7ae4a0；
合入等 resweep99 放行后一起（muse 72303）。不碰 SAB，不用 25027。
工具链 OCaml 5.3.0 / dune 3.25.0，TMPDIR 放 worktree 内。
repo AGENTS.md 的 C deferred 注与派工冲突，按派工口径执行并在此登记
（前段先例）。

## 语义实测（先测后写，宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 两轮 + OCaml `Unix.getuid` 同形 probe 一轮，形状一致
（宿主以 root 运行，uid/euid 均为 0）：

- 返回真实 uid，重复调用同值，errno 不动，永不失败。
- 真实 uid 而非有效 uid：子进程 `seteuid(1000)` 后 getuid 仍读
  0、geteuid 读 1000；`setuid(65534)` 后两者均读 65534；
  `setreuid(1000,2000)` 后 getuid=1000、geteuid=2000。父进程
  不受子进程影响。
- OCaml `Unix.getuid` 同形：本进程 0，fork 子进程 setuid(65534)
  后读 65534（OCaml Unix 无 seteuid 绑定，真实/有效分离以 C
  probe 为据）。

## 实现

- `lib/interp.ml`：`"getuid"` arm（fsync 后，getpid 形）；
  一次 `Unix.getuid`，errno 不动。身份为调用者自身真实 uid
  （interp 下为解释器进程、C 端为生成程序），与 getpid 同口径。
- `lib/emit_c.ml`：`getuid` 入外层声明门，fsync 旁自声明
  `extern int getuid(void);`。Windows 无 uid，登记。
- `test/test_sci.ml`：双端 pin（emit_c + interp 各一）：
  非负、重复同值、errno 预置 42 逐项读回、fork 子进程读同
  uid 且 errno 不动（子进程以退出码回报，父 waitpid 核 st=0）。
  双端逐字 `fails=0 e=42,42,42 st=0`。

## 验证

- fail-before：interp rc1 `unknown extern 'getuid'`；生成 C 无
  声明，`-Werror=implicit-function-declaration` 报错
  `implicit declaration of function 'getuid'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=0`（C -O1/-O2
  同）；pin 双端逐字 `fails=0 e=42,42,42 st=0`。
- 全量 suite：**1148 passed; 1 failed; 0 skipped**（基线
  1147/0 + 2 新 pin `emit_c getuid`、`interp getuid` 均 ok；
  唯一失败名 `emit_c core_http_client`，已知 flaky，与本段
  无关）。
- checkpoint `3f7ae5f`（unproven 标注，3 文件）；RESULT
  提交见头号回报。
- 本地盘可用 127,442,911,232 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名 **37**
  （38-1）。
- 登记限制：Windows 无 uid 无声明；uid_t 为 unsigned int，
  声明取 int 与 getpid 形一致，overflowuid（4294967295）读作
  -1，与 interp `Unix.getuid` int 形同侧；geteuid 不在本段
  范围（序表外另名）。
- 下一名按 74375 序表续派（序32 gethostbyname，频次 2），
  基线链 = 本段头推回读后。
- resweep99 收尾与 ococ hello 仍待用户本人放行，未动。
