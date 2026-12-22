# RESULT ruili-c 残项18 mismatch 104 分类清剿实施（2026-12-23）

muse relay 82119 定序：「S1 errno 1 例 + S2 panic 编码
登记关闭，再 S1 cap 4 例 emit_c bounds wrapper 越界
响亮拒绝同形不静默截断；L 簇走乙 emit_c 守卫序
L4/L1/L6/L2/L3/L5，丁不取。」设计见
DESIGN-ruili-c-residual18-mismatch104-classification-20261223.md
（b76a762）。基线残项17 头
6862fe97270671bbc716ef15681dbb4cc96f3ef1（suite
1344/0，语料 478 mismatch 104 / timeout 10），隔离
worktree ~/workspace/ocaml-sci-residual18、分支
ruili-c-residual18。主树/远程 ruili-c 不碰；残项11、
inventory166/169、resweep99、ococ hello 不碰（L5
DIR 3 例随 166 held 排除）。本段不推送、不发 relay、
不更新水位，完工待 watch 核推回读汇报 muse。

## 提交链（RESULT 收尾提交见 git log 头）

| 序 | 提交 | 内容 |
|---|---|---|
| S1/S2 | 31d503a checkpoint(unproven) | errno + panic 登记 pin（interp e22/C e21、panic 233/229；零代码改动） |
| cap | 62581cd checkpoint(unproven) | emit_c bounds 守卫 send/sendto/write 越界响亮拒 |
| L4 | 064956d checkpoint(unproven) | unsupported mode/socket/lseek emit_c 守卫 |
| L1 | 59f4a96 checkpoint(unproven) | null 路径/字符串 emit_c 守卫（17 语料名 + file_cstr 兄弟面） |
| L6 | dd3966e + 610f95f checkpoint(unproven) | bad/null 指针参数 emit_c 守卫；fstat decl scope 修复 |
| L2 | 78214dc checkpoint(unproven) | bad stream FILE 注册表 emit_c 守卫 |
| L3 | 3975a27 checkpoint(unproven) | 格式转换 emit_c 守卫 |
| L5 | 3c08b2c checkpoint(unproven) | freeifaddrs 注册表 + global store-out 守卫（DIR 排除） |
| 修 | 307ddae checkpoint(unproven) | suite 修复 access mode 序、freopen/global pin 形、l3 pin len |
| 收尾 | 本 RESULT 提交 | suite + 语料复扫读数登记 |

改动文件（6862fe9..307ddae）：lib/emit_c.ml
+1527 行量级、test/test_sci.ml +448 行量级、DESIGN
+284，合计 2247 insertions / 12 deletions
（git diff --stat）。interp/emit_asm 零改动。

## 逐簇落地（与定序一致，无静默错值）

- **S1 errno（登记关闭）**：a4d978fcbb open accmode3
  双端同 -1，errno interp 22 EINVAL / C 21 EISDIR
  分叉登记，pin 双端锁形（r18 errno accmode
  interp / emit_c r18 errno accmode c）。零代码。
- **S2 panic 编码（登记关闭）**：2123de8233
  getenv_src interp PANIC 105 exit 233 / C panic
  101 exit 229；d49c0efa46 abort_src interp exit
  134 / C SIGABRT -6，stdout 同 "before"。双端响亮
  停、仅编码分叉，pin 登记（r18 panic encoding
  interp / emit_c r18 panic encoding c）。零代码。
- **S1 cap 4 例（emit_c bounds wrapper，越界响亮
  拒绝、不静默截断）**：send/sendto/write 查
  registry inbound 剩余界，len/count 超界时 C 侧
  `error[Runtime]: <名>: length past buffer bound`
  exit 1 响亮拒，不再越界读续发。语料 4 例
  （f043b8a771 send、0a2362ff5e sendto、a33df6abe4
  write、20b9cc63b3 loud_cap_src）现形：interp
  rc0 截断值 / C rc1 响亮拒——观测形仍记 mismatch
  （双端形不同），但静默错值面已消：C 侧不再产出
  越界字节值。pin：emit_c r18 cap fit c / cap
  sendto neg c / cap write over c。
- **L4 unsupported 7 例**：fopen/fdopen/freopen
  mode "q"、socket domain 16 / type SOCK_PACKET、
  lseek SEEK_DATA/HOLE，emit_c wrapper 校验后响亮
  拒，与 interp 同形。pin l4 三名。
- **L1 null 路径/字符串 18 例**：17 语料名 +
  file_cstr 兄弟面 null-check wrapper 响亮拒。
  pin l1 两名（null string / ok 对照）。
- **L6 bad/null 指针参数 25 例**：accept/
  clock_gettime/fcntl/freopen/gethostbyaddr/
  gethostname/getifaddrs/getline/inet_ntop/ioctl/
  lstat/pipe/poll/realpath/recv/select/send/
  sendto/setgroups/stat/waitpid 等指针校验
  （null/registry inbound）响亮拒。pin l6 三名。
- **L2 bad stream 24 例**：FILE* 有效性注册表
  （fopen/fdopen/freopen 登记、fclose 注销、标准流
  预登记）+ 校验响亮拒。pin l2 三名（closed /
  freopen fail / live 对照）。
- **L3 格式转换 16 例**：printf/scanf 族格式扫描
  wrapper，%n/未知转换/尾 %/null fmt/buffer 过小
  等响亮拒。pin l3 四名。
- **L5 4/7 例**：freeifaddrs 非活表头注册表校验、
  sa_global store-out null 守卫响亮拒。pin l5
  三名。**DIR 3 例（0222a233a8 closedir、
  ede20be5ee/aa9973f338 readdir）排除**，与
  inventory166 held 相连，未碰。

pin 新增 25 名（suite 1344 -> 1369，名集 diff
+25/-0）：r18 errno/panic interp 2 名 + emit_c
r18 cap 3 / errno 1 / panic 1 / l1 2 / l2 3 /
l3 4 / l4 3 / l5 3 / l6 3 = 23 名。

## 读数

- suite（307ddae 头，dune build 后
  ./_build/default/test/test_sci.exe 全量）：前
  worker 跑 **1369 passed / 0 failed / 0 skipped**
  （.tmp/r18/suite-final2.log）；收尾 worker 同头
  fresh 复跑 1368/1，唯一失败名
  `tls server asm 1302 mtls openssl`——同名在实施
  前基线跑亦 FAIL（1343/1，.tmp/r18/
  suite-baseline.log）、final2 跑 ok，判 tls
  flaky，非本段回归。新增 25 pin 全 ok。
- 语料复扫（478 例，.tmp/r18/sweep.py：interp
  sa run 对 sa build-c + cc，exit/stdout 逐字比对，
  5s 超时；分类口径与 DESIGN probe18 的
  emit_reject/match_stub/stub_surface 细分不同，
  mismatch 定义同）：**mismatch 104 -> 10**，
  两跑（前 worker + 收尾 fresh 复跑）mismatch
  名集逐 hash 相同。消解 94 例 = L1 18 + L2 24 +
  L3 16 + L4 7 + L5 4 + L6 25，全部转 match
  （双端同形响亮拒）。剩余 10 例逐名：
  - S2 登记 2：2123de8233、d49c0efa46（编码分叉）；
  - S1 cap 响亮形 4：f043b8a771、0a2362ff5e、
    a33df6abe4、20b9cc63b3（C rc1 响亮拒 vs
    interp rc0 截断，无静默错值）；
  - S1 errno 登记 1：a4d978fcbb（e22/e21）；
  - L5 DIR held 3：0222a233a8、ede20be5ee、
    aa9973f338（随 inventory166）。
  合法程序静默错值 0 例，误用面静默错值亦已清零
  （cap 转响亮、errno 为登记分叉）。
- timeout：基线 10；前 worker 跑 11、收尾复跑
  12，多出 29755ec96b、2f386f544b 为 interp
  超时 C rc0（suite 长跑后负载形），余 10 与
  残项17 登记同名集（httpfetch/httpasync/
  rsakeygen 网络慢、server 三例、m 自跳、
  cpu_ns/asm_mirror 结构性、thr_sig）。flaky
  单列，不冒认消解或新增缺陷。
- 其余分类（r18 口径）：match 316、emit_reject
  115、match_stub 17、stub_surface 8，
  cc_fail/buildc_fail 0。

## 登记分叉 / 残余

- S1 errno e22/e21、S2 panic 编码 233/229 与
  134/-6：登记关闭（定序），sweep 仍记 mismatch，
  非缺陷。
- S1 cap 双端形分叉保留：interp 截断 rc0 / C
  响亮拒 rc1（定序「同形」指 C 侧响亮拒绝形与
  L 簇守卫同形，不静默截断）。interp 侧截断语义
  未动。
- L5 DIR 3 例随 inventory166 held，166 放行后
  另议。
- emit_c 守卫面为误用面校验；合法程序路径多一层
  wrapper 校验，未做 perf 基线对照跑，登记待测。
- timeout flaky 2 例（29755ec96b、2f386f544b
  interp 慢）与 tls suite flaky 1 名，登记。

## 提交

- 本 RESULT 单提交收尾（见 git log 头）；.tmp/
  不提交，测试残留 txt 已清理，工作树除 .tmp/
  外干净。未推送、未发 relay、未更新水位；待
  watch 核推回读并汇报 muse。
