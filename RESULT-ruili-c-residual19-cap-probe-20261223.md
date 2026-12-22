# RESULT ruili-c 残项19-2 cap 双端形统一探针（2026-12-23）

muse relay 82412 派单第二项：核 cap 相关双端
（interp vs emit_c）现形是否真正统一，逐形三端
实测。基线 9be3fea9（残项18 头）+ 残项19-1
checkpoint d384979。本项只探针 + pin：lib/ 零
改动、语义零改动；发现的静默分叉登记停报，
不自行修。

## 结论先行

- **出站 cap（残项18 S1 cap4 的 send/sendto/write）
  现形与登记一致**：41 形中出站 39 形分三类——
  双端统一 23 形、登记分叉 13 形（interp 截断
  rc0 短传 / C 响亮拒 rc1，无静默错值）、新发现
  响亮形分叉 3 形（双端都响亮或一端响亮一端
  正常，无静默错值）。const 源在 registry 内，
  越界同样响亮拒，无 foreign 洞。
- **入站 cap 未统一（新发现，静默分叉，标红）**：
  read/recv 目标 buffer 8 B、count/len 100 时
  interp 截到 8（r=8），C 真 libc 传 100
  （r=100）写穿目标分配，双端 rc0、stdout 值
  分叉——与残项18 出站 cap 修复前同形的静默
  错值面，只是方向入站。残项18 定序只覆盖
  出站三名，入站不在登记内。**本项不修**，
  pin 只锁 interp 侧，C 侧现形不 pin 为预期；
  建议下一项给 read/recv（及同族 fread/recvfrom
  held 形另议）加同形 bounds 守卫，待 muse 定序。

## 方法

41 形 SA 程序（.tmp/r19/cap_probe.py 生成），
三端实测：interp（sa run）、emit_c 守卫开
（build-c + cc -std=c99 -O1 -lm）、native oracle
（残项19-1 的守卫关变体 = 真 libc 直连形）。
errno 预置 42，输出 r/e。源 buffer 形覆盖
alloc 8、stack_alloc 64 内偏移（余 4）、末端
（余 0）、越末端（ptr_add +100）、null、wild
（4096）、const；长度形覆盖欠/恰/零/越 1/
越 100/负 -1；fd 形覆盖活 socket（stream/
dgram）、pipe、stdout、坏 fd、只读 fd、非
socket fd。

## 逐形结果

### A. 双端统一（23 形，rc/stdout 逐字同）

| 形 | 双端现形 |
|---|---|
| send 欠 4 / 恰 8 / 零 / 内偏移恰 4 / 末端零长 | r=4 / 8 / 0 / 4 / 0 e=42 |
| send null 零长 / null 正长 | r=0 e=42 / r=-1 e=14（内核 EFAULT 形双端同） |
| send wild 正长 / wild 零长 | 双端 rc1 同文 `send: expected buffer pointer`（oracle r=-1 e=14 / r=0） |
| send 坏 fd 越界 100 | r=-1 e=9（守卫不抢内核错误） |
| send 非 socket fd 越界 | r=-1 e=88 ENOTSOCK |
| sendto 恰 8 | r=8 e=42 |
| write 欠 4 / 恰 8 / 零 / 末端零长 / null 零长 | r=4 / 8 / 0 / 0 / 0 e=42 |
| write 负 count -1 | r=-1 e=14 双端同（interp 显式 EFAULT 形 = C 巨 size_t 内核形；守卫 write 臂不拦负数，恰与 interp 同形） |
| write null 正长 / wild 正长 | 双端 rc1 同文 `write: expected buffer pointer` |
| write 坏 fd 越界 / 只读 fd 越界 | r=-1 e=9（守卫查 fd 可写性后放行内核错误） |
| write 末端正长 1 | 双端 rc1 响亮（文不同：interp `buffer pointer out of bounds` / C `length past buffer bound`，rc/stdout 同） |

### B. 登记分叉（13 形，interp 截断 / C 响亮拒）

send 越 9（r=8 / rc1）、越 100、负 -1、内偏移
越 10（余 4，r=4 / rc1）、末端正长 1（interp
截到 0 r=0 / C rc1）、dgram 越 100、const 源
越 100（r=8 / rc1，const 在 registry 内实证）；
sendto 越 100、负 -1；write 越 100、内偏移
越 10、stdout 越 100（interp capture 截断输出
8 B r=8 / C rc1 无输出）、const 源越 100。
oracle 对照：同形真 libc r=9/10/100/109632
越界读续发——守卫已把静默越界读全部转响亮，
与残项18 登记（「同形」= C 侧响亮拒绝形与
L 簇守卫同形、interp 截断语义未动）一致。

### C. 新发现响亮形分叉（3 形，无静默错值）

| 形 | interp | C | oracle |
|---|---|---|---|
| write wild 零长 | r=0 rc0（count 0 先验 fd、不解 buf） | rc1 `write: expected buffer pointer`（守卫不看 count 先查 wild） | r=0 |
| send 越末端指针零长 | rc1 `send: buffer pointer out of bounds` | rc229 panic 101（ptr_add 处先 panic，未到 send） | r=0 |
| write 越末端指针零长 | r=0 rc0（count 0 不解 buf） | rc229 panic 101（ptr_add 处） | r=0 |

三形都不是静默错值：write wild 零长是守卫严于
interp 的一格（与 L 簇安全侧同向），越末端两形
是 ptr_add 派生指针检查在 C 侧更早触发。登记
在此，是否对齐（守卫 count 0 放行 wild / ptr_add
panic 码形）待 muse 定，本项不动。write wild
零长已双端 pin 锁现形。

### D. 入站静默分叉（2 形，标红停报）

| 形 | interp | C | oracle |
|---|---|---|---|
| read(rfd, dst8, 100)，pipe 内有 100 B | r=8 e=42 | r=100 e=42（写穿 dst 分配） | r=100 |
| recv(b, dst8, 100)，对端发 100 B | r=8 e=42 | r=100 e=42（写穿 dst 分配） | r=100 |

emit_c 对 read 无守卫、recv 只有 L6 bad 指针
守卫（不查长度界），入站长度界不在残项18
登记面内。interp 侧 read/recv 都截到目标余界
（lib/interp.ml read 臂 want=min(count,remaining)
同形）。同族未测形（fread、recvfrom held、
readv/recvmsg 若存在）大概率同面，实施前应
先盘点。建议修法与出站同形：emit_c bounds
守卫查目标余界、越界响亮拒（或截断须 muse
定规格端；出站先例是响亮拒）。

## pin

test/test_sci.ml 新增 7 名（r18 cap pin 后）：
r19 cap unified c/interp（write 负、send null、
末端零长、write null 零长合形双端同值）、
r19 cap write wild zero c/interp（C 形分叉锁形）、
r19 cap const over c/interp（const registry 实证）、
r19 cap inbound interp（只锁 interp 截断，
C 静默形不 pin）。suite 名集 1369 -> 1376
预期（全量读数见残项19 RESULT 收尾）。

## 证据

- 探针脚本与原始读数：.tmp/r19/cap_probe.py、
  cap.log、cap/cap.json（.tmp 不提交，逐形
  读数已落本文件）。
- 本项提交：本 RESULT + test/test_sci.ml pin；
  lib/ 零改动。未推送、未发 relay、未更新水位；
  残项11/inventory166/169/resweep99/hello 未碰。
