# RESULT ruili-c 残项20（2026-12-23）

muse relay 82519 裁定：「残项20即刻开工，序定死：
第一入站cap同形bounds守卫，read与recv写穿分配
是静默内存破坏，最高优先，双端同形响亮拒或截断
须与interp一致并pin双端；第二errno E3；第三
panic P1。三项分开checkpoint分开提交，语料与
suite名集对照随报。守卫懒发射与格式快速路径
登记为残项21候选，本项不做。166与169与
resweep99与hello与残项11继续held。」
基线 ad60d762014c6540e7872db472fad29f86ec356d
（残项19头，suite 1376/0），隔离 worktree
~/workspace/ocaml-sci-residual20、分支
ruili-c-residual20。未推送、未发 relay、未更新
水位；held 项未碰；残项21候选未做。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 20-1 | 75fd486 checkpoint(unproven) | 入站 cap 守卫 read/recv/fread |
| 20-2 | 06460dd checkpoint(unproven) | errno E3 open accmode3 |
| 20-3 | e3e2d71 checkpoint(unproven) | panic P1 null 码 101->105 |
| 修 | 44483cb checkpoint(unproven) | recv 旧 pin 形 + fread interp pin 形 |
| 收尾 | 本 RESULT 提交 | suite/语料读数登记 |

## 20-1 入站 cap 同形 bounds 守卫

fail-before 实测（目标 8 B、长 100）：interp
rd=8 rc=8 截断 / C rd=100 rc=100 写穿分配，
双端 rc0（残项19 探针复现）。fread 同形探针：
interp rc1 `fread: buffer too small` / C 写穿
（fortify abort rc134）。

实施（lib/emit_c.ml，interp 零改动）：

- `sa_cx_guard_cap_in`：read/recv 目标余界守卫，
  越界（含 recv 负 len）响亮拒 exit 1
  `<名>: length past buffer bound`，与出站 cap
  同形、不静默截断；interp 截断语义未动，
  双端 pin 锁形（响亮形分叉、无静默错值，
  与残项18 cap 先例一致）。
- errno 形放行：read count 0（fd 探针、buf
  不验）与负 count（-1/EFAULT）、recv null
  （内核 EFAULT/EAGAIN）、越界但 fd 不会传输
  （坏/只写/目录 read fd、非 socket recv fd）
  保持内核错误，不抢。read null/wild/末端
  count>0、recv wild/越末端任意 len 镜像
  interp Runtime_error 响亮形。
- fread 同形一并核修（探针登记的同族面）：
  size*count 越余界/溢出响亮拒
  `fread: buffer too small`（interp 本就响亮，
  双端统一）；size/count<=0 放行（interp 返 0）。
- 旧 pin 形修正：suite recv 综合例内
  `recv(a, buf64, -1)` 是旧静默截断依赖形，
  改恰界 64；负 len 形由 r20 pin 双端锁
  （interp 截 8 / C rc1）。
- 登记不扩（超出探针面）：fgets（n>余界但
  短行合法，须条件形）、gethostname/readlink/
  getcwd/realpath 等入站定长面、fwrite 出站
  源越界、recvfrom（inventory169 held）、
  readv/recvmsg（interp 无此名）。守卫只在
  声明相关名时发射，合法恰界路径多一次
  registry 查界（与出站 cap 同级）。

pin 新增 7 名：r20 cap inbound c、inbound fit
c/interp（恰界+坏 fd 越界 e9+负 count e14
双端同值）、recv neg c/interp、fread over
c/interp。pass-after：入站例 C rc1
`read: length past buffer bound`，fread C rc1。

## 20-2 errno E3

emit_c open 条件调用形：`(flags&3)==3` 时不调
libc、返 -1 并置 errno=22（新 helper
sa_cx_guard_open_accmode，null 路径守卫仍先行），
对齐 interp 安全侧形；普通文件形不再返陷阱 fd，
CREAT 副作用不再发生。定向测双端同值：
dir=-1 e=22 file=-1 e=22 ok=1（合法 open 不受
影响）。pin：r18 errno accmode c e21->e22 改
1 名，新增 r20 errno accmode file c/interp。
Windows 形 errno 置位未做（守卫返 -1，登记）。

## 20-3 panic P1

emit_c 三处 null-base 检查（checked load /
atomic load / sa_cx_resolve）sa_panic 101->105，
对齐 interp null/invalid 码，exit 233 双端同；
OOB/data-cap 101 不动。229 pin 审计 13 处：
12 处 OOB/past-cap/huge 形不变，1 处 null 形
（r18 panic encoding c）229->233。新增
r20 panic null store c/interp（233 双端）。
stderr 文仍分叉（interp `PANIC: code=105 ...` /
C `panic 105`），P1b 未做、登记。abort 信号形
保持登记（134/-6）。

## suite

全量（44483cb 头，dune build 后 test_sci.exe，
约 465s）：**1387 passed / 0 failed / 0 skipped**。
名集对残项19 基线 log diff：**+11 / -0**，新增
即上列 r20 pin 11 名（cap 7 + errno 2 + panic 2），
全 ok。tls flaky 本跑未现，不冒认修复。
中途两跑登记：首跑 /tmp 满（旧 suite 残留
375M）中断于 613 ok + emit_c recv FAIL（旧
pin 形，已修）+ sweep_combo cc 失败（磁盘形）；
清旧残留后次跑 1386/1（fread interp pin 形，
已修）；服务重启中断一跑（375 行）后全量重跑
得上读数。失败名逐个有因，非掩盖。

## 语料复扫

478 例（r18 sweep 口径：interp sa run 对
build-c + cc，exit/stdout 逐字比对，5s 超时）：
**mismatch 10 -> 9**，match 316->318，
emit_reject 115，match_stub 18，stub_surface 7，
timeout 11，cc_fail/buildc_fail 0。
消解 2 例：a4d978fcbb errno（E3 双端 -1 e22）、
2123de8233 panic null（P1 双端 233）。
新增 1 例：9d8c7d5e5b recv_src 语料副本含旧
recv 负 len 形，现 C rc1 响亮拒 vs interp 截断
rc0（响亮形分叉，无静默错值，与 cap 先例同类）。
剩余 9 例逐名：

- abort 登记 1：d49c0efa46（134/-6）；
- cap 响亮形 5：f043b8a771 send、0a2362ff5e
  sendto、a33df6abe4 write、20b9cc63b3
  loud_cap_src、9d8c7d5e5b recv（本项新增）；
- L5 DIR held 3：0222a233a8、ede20be5ee、
  aa9973f338（随 inventory166）。
- 静默错值 0 例；入站写穿面已清零。
- timeout 11 与残项18 登记同类（网络慢/
  server/结构性/thr_sig + 29755ec96b interp
  慢 flaky），不冒认消解或新增缺陷。

## 工作树

除 .tmp/（探针/复扫脚本与原始读数，关键读数
已落本文件）外干净；测试残留已清理。未推送、
未发 relay、未更新水位；待 watch 核推回读并
汇报 muse。残项11/inventory166/169/resweep99/
ococ hello 继续 held；守卫懒发射/格式快速
路径为残项21候选，本项未做。
