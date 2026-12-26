# RESULT ruili-c KF-NBR-01 sa_std_net 顶层杂面 22 名守卫（2026-12-26）

依据 muse relay 95757「段67入账。段68自选
开工，先报面界。」面界已报 muse（95767）：
文称 20 名、实际列 22 名，以 22 名为准
（sa_std_net 顶层杂面）；probe 实证
error_code 6 名 + interface_addresses_json
共 7 名 25 形全 match 已守卫同形，面界收缩
为余 15 名真修复，不重复施工。基线
ff8d91baf1052ada6ef31085aa6e7832db7c0ec2
（第六十七段头，suite2195/0/0 分段定版，
登记 23/0/18 change_log107，478 match328/
mismatch0/timeout10 静默0 未解释0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
原 worker 超时未完工，主体 3 提交已落盘；
收尾现读 HEAD fe2d2e9/分支/未提交 diff
（test/test_sci.ml pin +2108/-3）与交接
一致后实跑定版，未照抄未验数字。untracked
为既有 scratch，未删未入仓。不推送、不发
relay、不改水位/memory（完工后 watch 核推
回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差
挂账不动，不扩大到本簇以外新面（abort 面
等明列于下，未动）。

**结论：自选最弱面第六十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_net 顶层杂面 22 名，
收缩 7 名已守卫，余 15 名
（addr_format/addr_reverse_lookup/hostname/
to_socket_addr_first/to_socket_addr_list/
addr_list_next/addr_list_remaining/
addr_list_reset/addr_list_free/
socket_getsockopt/socket_getsockopt_int/
socket_setsockopt/socket_setsockopt_int/
poll_wait/raw_socket）真修复：cap/hlen/
port/count/timeout/dom/typ/proto i63 全比、
null out 响亮、addr_list/poll validator、
sockopt ASM 侧表 + 1MiB 帽、reverse
/etc/hosts 真反查、hostname uname 栈
512。probe before265 形 match120/fork145/
静默87 → after265 形 match265/fork0/段内
静默0；pin 10 名；suite 2205/0/0 分段
定版；登记 23/0/18 不变、change_log108；
478 全扫 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0。

选型：段67 闭合 unix addr 生产面后，
sa_std_net 顶层杂面为该簇最后明列面；ASM
旧 cap 无符号比（neg/huge62/bit63 写穿）、
reverse 存 IP 文本非真反查、hostname
uname 栈 256 字节小于 390 字节 utsname
砸返回地址全形 SIGSEGV、addr_list 裸
解引用、sockopt raw syscall、poll raw-fd
启发式误收 fd0/1/2、raw edi i32 截断造
socket，probe 实测 fork145/静默87，故取
整簇收口。error_code 6 名
（from_native_error/from_posix_errno/
from_status/from_wsa_error/name/platform）
+ interface_addresses_json 25 形
（err5/ename17/iface3）probe 全 match
已同形，面界收缩不施工，只留证据。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ff8d91b | 第六十七段头 |
| probe | b8c701a | 证据 before 265 形 match120/fork145/静默87，error6+iface 25 形全 match |
| 实施 | 8e047a9 | ASM/emit_c/interp 15 名守卫：fmt/rev/hostname cap i63+reverse hosts+uname 栈、to/alist validator+响亮+空 host ::、sockopt 侧表+1MiB 帽、poll validator+mask、raw i63+响亮 |
| 证据 after | fe2d2e9 | after 265 形 match265/fork0/段内静默0 |
| pin | 5549280 | ob1 pin 10 名 + ny1/nz1/oa1 asm 文本锁计数，hostname_neg 期望修正 |
| 登记+语料 | a741c8d | gaps 核正、change_log108、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：addr_format cap i63
  有符号截断（旧无符号 neg/huge62/bit63
  写穿）；addr_reverse_lookup /etc/hosts
  真反查（旧存 IP 文本、olen miss 清零、
  无符号 cap、null buf SIGSEGV）；hostname
  null olen 响亮、cap i63、null buf 空
  操作、uname 栈 256→512（390 字节
  utsname 砸返回地址全形 SIGSEGV）；
  to_socket_addr_first/list null out 响亮、
  port+hlen i63（bit63 port=0）、空 host
  解 :: 同 interp getaddrinfo ""、hlen>
  1MiB+null host+内嵌 NUL 返 6、addr_list
  blk 加 magic；addr_list_next/remaining/
  reset/free .Lob1_alist validator（heap+
  magic+count/idx，旧裸解引用小/负/huge
  SIGSEGV、cross blk 误读、free clobber、
  next miss 清 out），活表 null out 响亮；
  socket sockopt 四名侧表
  sa_ob1_sockopts 1024x48 同 interp/emit_c
  任意 i63 三元组（旧 raw syscall+olen=
  cap+null out SIGSEGV），setsockopt
  vlen>1MiB 返 6、get null olen/out 响亮；
  poll_wait count/timeout i63（bit63
  count=0、timeout 钳 [-1,INT_MAX]）、
  .Lob1_poll_fd validator（编码 fs fd 活检
  或 sock blk magic，旧 raw-fd 启发式 cross
  polled fd0/1/2+wild SIGSEGV）、miss 不
  预清 masks、mask 仅 1/2 位 dup-fd 成员
  语义；raw_socket null out 先响亮、dom/
  typ/proto i63 全比（旧 edi i32 截断造
  socket）。
- lib/emit_c.ml：reverse null buf 改 interp
  mem_copy_in 空操作 0；to_*/alist/sockopt/
  poll/raw null out 响亮与 i63/帽同形；
  setsockopt vlen>1MiB 返 6（旧 over-read
  SIGSEGV）。
- lib/interp.ml：setsockopt vlen>1MiB 加帽
  返 6（旧零增长拷贝，probe p244 before
  interp 期望未达 1 形即此）；余核正零改，
  期望口径镜像之。
- test/test_sci.ml：ob1 pin 10 名净增；
  ny1/nz1/oa1 asm 文本锁 jz
  .Lnl1_loud_store 计数 26→27/22→23/
  28→29（5549280）。pin 首跑 A 段
  hostname_neg FAIL（三端 rc42，期望误写
  响亮形；pin 本体查 st=9/olen=0/ok，
  probe after p159 三端 42/ok），属 pin
  缺陷非实施，修正期望后单独三端
  ok/42 复验，A 段重跑定版。

## 读数

- probe（265 形×三端同源码，期望 rc+ok/
  bad，null out 响亮形 rc1+store 错误行，
  脚本 .tmp/ob1/probe.py 不入仓，静默=
  同 rc 异 stdout）：before match120/
  fork145/静默87，after match265/fork0/
  段内静默0，interp 期望未达 before1
  （p244 sock_vlen_over1m，interp 加帽
  前）/after0。证据
  known-fork-registry-ob1-evidence-
  20261226.jsonl 530 行（before265+
  after265）md5
  5af76252d34c7307f84a173ba71eee65。
  形构成：fmt27、rev24、to40、alist42、
  err5、ename17、hostname11、iface3、
  poll37、raw23、sock36。fork145 构成：
  fmt3/rev20/to19/alist37/hostname11/
  poll14/raw6/sock35，err/ename/iface
  25 形全 match 为面界收缩证据。
- pin：ob1 10 名（fmt_cap_neg、
  rev_live_bytes、to_first_len0、
  alist_cross_addr_next、hostname_neg、
  poll_cross_addr、raw_bad_dom32、
  sock_seq_badhandle、sock_vlen_over1m、
  asm guard text），suite A 段日志内
  10 名全 ok。净增 10 名。
- suite：**分段定版** 2205/0/0，非 full
  一次定版，如实披露。分段口径同第67段
  （A=main 首段 emit_c 至 dtls sigalg512
  33 个调用、B=types 至 mtls 31 个、尾=
  tls01_pins+mlkem+tls_shaped 3 个，67 个
  main 调用恰覆盖一次；stdin </dev/null）：
  A 1766/0/0（.tmp/ob1/suite-a.log 1947 行
  md5 f8f43a1344b02327df1f350126c58370，
  含 ob1 pin 10 名；首跑 1765/1
  hostname_neg pin 期望缺陷，修正后重跑
  定版）；B 426/0/0（suite-b.log 428 行
  md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 oa1 逐字节同；首跑因 /tmp tmpfs
  512M 被历段 test scratch 占满 ENOSPC
  中断，清理 ocaml_sci_c_*/asm_ scratch
  后重跑定版，非守卫面）；尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  oa1 同）。合计 2205/0/0，三段定版 FAIL
  行 0。基线 2195+净增 10=2205 逐名合。
  full 未跑（10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  107→108（末条 ob1-std-net-misc-guard，
  95757，type 改），layers A24/B12/C5
  不变，registry_sha256
  3da90a8ee2afc78b9b71dfcdea696814f590
  b711a36b330c6dd731ebcd98f466。validate
  （--probes known-fork-registry-negative-
  probes.json）violations []、check-view
  diffs []、gate --expect 23,0,18
  --untested 0 ok；harness S6/T6/U6 全
  PASS（证据行 73/104/138；锚同步
  change_log108/末条 95757；segment1/2/3
  证据文件已还原未入仓）。
- 478 全扫**已跑**：同 oa1 口径
  corpus.json 475 + examples 3，interp run
  对 build-c+cc，单例 5s、4 并发，90.8s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。counts 与
  oa1 定版逐项同（首跑 match326/timeout13/
  未解释3 抖动，次跑定版未解释0）。证据
  known-fork-registry-corpus478-ob1-
  evidence-20261226.jsonl.gz 入仓（478 行，
  gz 755,515 字节 md5
  7ff3fc41edabd888eb30c7eca4257c24，解压
  190,163,352 字节 md5
  1783d9c54301e4c75721236e8ea62ffd）；
  原始 sweep.jsonl 在 .tmp/ob1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+i63/帽/validator
  校验，正常路径零额外分配；sockopt 侧表
  BSS 49,152 字节，无新锁。

## 未验/残差/待裁明列

- reverse DNS PTR（ASM hosts-only）、poll
  timeout>INT_MAX 钳制、sockopt 侧表
  1024 活表帽+数据拷贝泄漏、addr len>
  1MiB 帽回声差（累积帽）、over-alloc
  slack ASM 邻块读、wild 非 null 指针属
  一般 null-OOB 登记类，未动。abort 面
  未动。bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面维持
  登记。
- sockopt 侧表满 1024 活表形、poll dup-fd
  全组合形未逐形核（probe 取成员语义
  代表形）。Windows emit_c 路径未验。
  error_code/iface 收缩 7 名仅 probe
  25 形证据，未加 pin。
