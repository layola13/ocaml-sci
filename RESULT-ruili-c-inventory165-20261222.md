# inventory165 ntohs 真实现（2026-12-22）

muse relay 74375 序58（ococ 频次 0，nanosleep 之后）。
授权：用户 2026-12-17 主动令 + 2026-12-20「非必要不要
弹出授权/你自己决定」+ 2026-12-22 09:49「继续做你的
工作」。基线 inventory164 头
`1cf0623f743183cbabb5c5c336a01df5fcfc8546`（全量 suite
1220/0），隔离 worktree
`~/workspace/ocaml-sci-inventory165`，分支
`ruili-c-inventory165`。主树与远程 `ruili-c f7ae4a0`
未动；合入等 resweep99 放行后一起（muse 72303）。
repo AGENTS.md C deferred 注与派工冲突，按派工口径
执行，本文件登记。纸面侦察
（prep-inventory165-20261222-0700）已参考，语义以
实测为准；htons 段（inventory160）同形对照。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮（-O1/-O2 逐字同，x86-64 小端）：

- 低 16 位字节交换：0→0、0x0100→1、0x3412→0x1234、
  0x0080→0x8000、0x00FF→0xFF00、0xFF00→0x00FF、
  0xABCD→0xCDAB、0xFFFF→0xFFFF、0x1234→0x3412、
  1→0x0100、0x8000→0x0080；errno 不动，永不失败。
- uint16_t 原型先截断宽参：0x12345678→0x7856
  （显式强转与经原型传宽参同读数）；-1→0xFFFF。
- htons/ntohs 往返两向恒等（上表各值实测）。
- 内存布局：ntohs(0x3412) 字节序 34 12（主机序
  小端存 0x1234）。

## 实现

- interp `"ntohs"` arm（nanosleep 后），与 htons arm
  逐字同体：参数截断 16 位，小端宿主交换、大端
  恒等（Sys.big_endian），返回零扩展 uint16_t，
  与 C 端 unsigned short 返回提升同形；errno 不动。
- emit_c 外层声明门 + htons 旁自声明
  `extern unsigned short ntohs(unsigned short);`，
  与 net helper chunk 的 <arpa/inet.h> 同名原型
  （uint16_t 即 unsigned short）并存兼容；unsigned
  short 形参截断宽参、返回零扩展，均实测。
  Windows 有 winsock ntohs，非此形状，登记。
- 双端 pin（emit_c + interp 各一）：0x3412/0x0100/
  -1/宽参四项 errno 预置 42 逐项读回，另
  0/0x0080/0xFFFF 三项值核。双端逐字
  `fails=0 e=42,42,42,42 r=4660,1,65535,30806`。

## 验证

- fail-before：interp rc1 `unknown extern 'ntohs'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'ntohs'`。
- pass-after：同最小 probe 双端 rc0 逐字
  `r=4660 e=42`（C -O1/-O2 同）；pin 双端逐字
  `fails=0 e=42,42,42,42 r=4660,1,65535,30806`。
- checkpoint `b26856f`（unproven 标注，3 文件
  +133/-1）先行，RESULT 提交在后。
- 全量 suite **1220 passed; 2 failed; 0 skipped**
  （基线 1220/0 + 2 新 pin `emit_c ntohs`、
  `interp ntohs` 全 ok，总数 1222）；失败名
  `ssh server openssh pubkey interop` 与
  `tls server asm 1302 mtls openssl`，均已知
  flaky，与本段无关。suite 残留已清，工作树干净。
- 本地盘可用 125,023,137,792 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **10**（11-1）。下一名序59 opendir（频次 0；
  须兑现 closedir 段登记的 DIR 注册表接口边界）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。
