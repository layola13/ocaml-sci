# inventory160 htons 真实现（2026-12-22）

muse relay 74375 序53（ococ 频次 0，getsockopt 之后）。
基线 inventory159 头 `d67332c9aae1f1401b18aa1db310b632bcc0985e`
（全量 suite 1207/0），隔离 worktree
`~/workspace/ocaml-sci-inventory160`，分支
`ruili-c-inventory160`。主树与远程 `ruili-c f7ae4a0` 未动；
合入等 resweep99 放行后一起（muse 72303）。repo AGENTS.md
C deferred 注与派工冲突，按派工口径执行，本文件登记。

## 语义实测（宿主 glibc 2.39，errno 预置 42，-fno-builtin）

独立 C probe 一轮（-O1/-O2 同，x86-64 小端）：

- 低 16 位字节交换：0→0、1→0x0100、0x1234→0x3412、
  0x8000→0x0080、0x00FF→0xFF00、0xFF00→0x00FF、
  0xABCD→0xCDAB、0xFFFF→0xFFFF；errno 不动，永不失败。
- uint16_t 原型先截断宽参：0x12345678→0x7856。
- 内存布局：htons(0x1234) 字节序 12 34（网络序）。
- ntohs（序58，尚未镜像）宿主实测为精确逆运算，
  仅测宿主，未实现。

## 实现

- interp `"htons"` arm（getsockopt 后）；参数截断
  16 位，小端宿主交换、大端恒等（Sys.big_endian），
  返回零扩展 uint16_t，与 C 端 unsigned short 返回
  提升同形；errno 不动。
- emit_c 外层声明门 + getsockopt 旁自声明
  `extern unsigned short htons(unsigned short);`，
  与 net helper chunk 的 <arpa/inet.h> 同名原型
  （uint16_t 即 unsigned short）并存兼容；unsigned
  short 形参截断宽参、返回零扩展，均实测。
  Windows 有 winsock htons，非此形状，登记。
- 双端 pin（emit_c + interp 各一）：0x1234/1/-1/宽参
  四项 errno 预置 42 逐项读回，另 0/0x8000/0xFFFF
  三项值核。双端逐字
  `fails=0 e=42,42,42,42 r=13330,256,65535,30806`。

## 验证

- fail-before：interp rc1 `unknown extern 'htons'`；
  生成 C 无声明，`-Werror=implicit-function-declaration`
  报错 `implicit declaration of function 'htons'`。
- pass-after：同最小 probe 双端 rc0 逐字 `r=13330 e=42`
  （C -O1/-O2 同）；pin 双端逐字
  `fails=0 e=42,42,42,42 r=13330,256,65535,30806`
  （C -O1/-O2 同）。
- checkpoint `8910209`（unproven 标注，3 文件
  +133/-1）先行，RESULT 提交在后。
- 全量 suite **1208 passed; 1 failed; 0 skipped**
  （基线 1207/0 + 2 新 pin `emit_c htons`、
  `interp htons` 全 ok）；唯一失败名
  `tls server asm 1302 mtls openssl`，已知 flaky，
  与本段无关。suite 残留已清，工作树干净。
- 本地盘可用 125,518,938,112 B（df 现查）。

## 残项与下一步

- 残项 19 逐项不变；剩余未实现 interp libc direct 名
  **15**（16-1）。下一名序54 if_nametoindex（频次 0）。
- resweep99 收尾与 ococ hello 仍待用户本人放行。
