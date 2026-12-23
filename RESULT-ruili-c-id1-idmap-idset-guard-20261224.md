# RESULT ruili-c KF-NBR-01 sa_idmap/sa_idset 守卫（2026-12-24）

依据 muse relay 88842「第十八段入账
d658b59b suite1705/0/0。第十九段自选
继续。」基线
d658b59b6532b5a8014818fbca2afc273cdeec23
（第十八段头，suite1705/0/0，登记 23/0/18
change_log58，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删），
磁盘 111G。不推送、不发 relay、不改水位
（完工后 watch 核推回读汇报 muse）；不碰
held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、
27、SAB）；残差挂账不动（一般 null/OOB、
bcrypt/rsa sign-verify-oaep、ed25519/ecdsa
sign-verify 规格面、heap 超帽 panic107、
40M arena、超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_idmap/sa_idset 十七名
（new/free/set/set_u64/get/get_u64/has/
remove/len/clear + new/free/add/has/remove/
len/clear）。方向：句柄共享计数 base
100000（map/set 同池，首 100000 次
100001），0 返 1、unknown/dead/跨表返 3；
set 负 vlen 归一空、null 负/0 存空、null
正 len 与 vlen 超 DATA_MAX 返 1 保旧
（unknown 先返 3），value 拷贝；get cap
小/0/负返 9 且 olen 先写、cap 负不拷贝、
null out buf 跳拷贝、miss olen 写 0 返 3、
unknown olen 不动返 3；null out 槽/olen
在写点响亮 error[Runtime]: store to
non-pointer rc1 三端同文（unknown 不写点
返 3）。ASM 分叉：句柄自 1 分表计数精确值
静默、colls 16/entries 1024 帽返 5 静默、
value 走 64K glob arena 无界溢出、get cap
负无符号拷贝返 0 静默、null 槽解引用
SIGSEGV；interp null 正 len 抛 Runtime、
超界 panic101；emit_c null 槽跳过返 0。
probe 64 形 before match39/fork25/静默10
→ after match62/fork2/段内静默0（fork2
为 i63 残差 p63/p64，登记）；pin 10 名；
full suite 1715/0/0（flaky 披露见下）；
登记 23/0/18 不变、change_log59；478 全扫
match328/mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。前段已覆盖 mem_copy/
null helpers/unicode/malloc/sa_str/
sa_string 检索+产出/crypto hash+余簇/
DER/net 地址/sa_fmt/sa_global/
sa_bytes_buffer/sa_env；sa_idmap/sa_idset
十七名为未覆盖的句柄表 + value ptr/len +
cap/out 槽邻簇，方向已锁（interp/emit_c
共享 next_handle 与 sa_cx_st_in 守卫，null
槽循 gl1 响亮先例）可真推进；一般
null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | d658b59 | 第十八段头 |
| probe | c34b195 | PROBE+证据 before，match39/fork25/静默10（64 形） |
| 实施 | e507046 | ASM 共享句柄/扩表/守卫/heap value/响亮 + interp set 守卫 + emit_c null 槽响亮，after 段内静默0，证据补 64 行 |
| pin | 531ea87 | id1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | e8d4c03 | gaps 核正、change_log59、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：idmap/idset 共享句柄
  计数（sa_idmap_next，base 100000，set
  亦用之）；colls 16→4096（17 处循环界，
  .skip 256→65536×2）、entries 1024→16384
  （16 处，map .skip 40960→655360、set
  24576→393216）；set value 切片守卫
  （负归一空、null 正 len/超 DATA_MAX
  返 1，句柄判定先行），value 存储改
  heap bump（头 len + 数据，超 heap_cap
  返 5）替代 64K glob arena 无界写，
  set_u64 同；get cap 有符号判（cap<=0
  不拷贝、jl 判 trunc 返 9）、null out
  buf 跳拷贝；新增 .Lsa_id_loud（同 gl1
  文案），new/get/get_u64/has/len null
  槽/olen 在写点响亮，unknown 先返 3。
- lib/interp.ml：idmap_set null 正 len/超
  DATA_MAX 返 1 镜像 emit_c sa_cx_st_in
  bad，旧 Runtime 抛与 panic101 退役；
  set_u64 不读 vlen 参数。
- lib/emit_c.ml：idmap/idset null 槽/olen
  改响亮（sa_cx_guard_store_out，含 wild
  判），写点镜像 interp（new 分配后、get
  miss/hit、get_u64 len8 命中、has/len
  已知句柄）；store_out chunk 选择表加
  八名。

## 读数

- probe（64 形×三端同源码，期望 rc+slot/
  buf 字节，脚本 .tmp/id1/probe.py 不入仓，
  静默=同 rc 异 stdout，单形 8s 上限）：
  before match39/fork25/静默10——段内静默9
  （ASM 句柄自 1 精确值 4、get cap 负返 0
  共 1、colls16 帽 2、entries1024 帽 2），
  fork 非静默14（ASM set 负/null 负 vlen
  SIGSEGV 2、interp null 正 len Runtime 与
  ASM SIGSEGV 对 emit_c 返 1 共 2、interp
  超界 panic101 共 1、ASM arena 累积溢出
  SIGSEGV 1、ASM get null out SIGSEGV 1、
  null 槽三端三形 7）；残差 p63 静默1、
  p64 fork1。after match62/fork2/段内
  静默0，fork2 即残差 p63（句柄 bit63
  i63 截断命中对 ASM 全宽 miss）与 p64
  （vlen 2^62 i63 截断负作空对 ASM 超
  DATA_MAX 返 1 不存）。证据 known-fork-
  registry-id1-evidence-20261224.jsonl
  128 行（before64+after64）md5
  a34d36875f8e3fb936eb74dd676d27ff。
- pin：id1 10 名（句柄精确共享/set-get、
  覆写/删除/清除/set 操作、set 守卫保旧、
  get cap 负/小/null out、null 槽 unknown
  顺序、unknown/dead/跨表/0、u64 往返与
  len 非 8、大值 70000 拷贝改源、多表 20
  与条目 2000、ASM 守卫文本锁），抽块单独
  编译跑 10/10（.tmp/id1/pin_only）后
  checkpoint，suite 日志内 10 名全 ok
  （1161-1170 行）。净增 10 名。null 槽
  响亮形由 probe p49-p55 三端同文覆盖
  （try4_all 不收 Runtime 抛形，循 gl1
  先例不入 pin）。
- full suite：三跑。首跑被运行时重启中断
  （1296 行、FAIL 0、id1 10 名已 ok，未
  计）；一跑日志 .tmp/id1/suite.log 1900
  行 md5 59368da9c10a3f3cfd8de08d7b06917c
  尾行 `1714 passed; 1 failed; 0 skipped`
  580.9s，FAIL 逐名 1：emit_c
  core_http_client_sse（code=1，out Hi/Ex/
  Yo/err）；二跑 suite2.log 同 md5 同 FAIL
  574.4s。归因核查：该例抽出单跑 ok
  rc0，且其生成 C 与基线 d658b59b 生成
  逐字相同（diff 0 行，本段 emit_c 改动
  不触该例），判 suite 上下文 flaky
  （固定端口 python server 形）。三跑
  suite3.log 1896 行 md5
  3ccb43bd89a001e8302666126d486146，尾行
  原文 `1715 passed; 0 failed; 0 skipped`，
  rc0，587.3s <10 分钟，FAIL 逐名 0。
  基线 1705+净增 10=1715 逐名合。
  TMPDIR 落 .tmp/id1/tmp。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  58→59（末条 id1-idmap-idset-guard，
  88842，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  d5b1d869bf5a9c5f375f3e2680e0b9b1df2eff
  77366996998e25b3dcf03bde99。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  104/138；锚同步 change_log59/末条
  88842；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 env1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。一跑 107.4s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 env1 全扫：cat/rc/stdout/
  interp stderr 差 0 例；c stderr 差
  3 例 timeout server_src stub 刷屏量。
  语料 sa_idmap/sa_idset 文本 0 处，守卫
  不触正常面。证据 known-fork-registry-
  corpus478-id1-evidence-20261224.jsonl.gz
  入仓（11 行，gz 434,345 字节 md5
  8dbbd4616454fd3220c180ad95da2cd4，
  解压 md5 3baca535f93252843cb9cfd1d3ff
  48e8）；原始 sweep.jsonl 在
  .tmp/id1/corpus478/（scratch 保留未清）。

## 未验/残差/待裁明列

- i63 截断形：句柄 bit63（2^63+100000）
  interp/emit_c 截断命中、ASM 全宽 miss
  返 3（p63 静默）；set vlen 2^62 两端
  截断负作空存、ASM 超 DATA_MAX 返 1
  不存（p64 静默）。len/句柄极大/i63
  待裁登记，未硬修。
- ASM 活表帽：colls 4096（第 4097 活表
  new 返 5）、entries 16384（map/set 各
  自全表条目帽，set/add 返 5），interp/
  emit_c 无帽；表扫描 O(槽位) 每 op，
  多条目性能未测。value heap bump 不
  回收，累积超 heap 帽 set 返 5。句柄
  计数仅 map/set 同池：先分配其他
  next_handle 家族句柄时精确值仍与
  interp/emit_c 分叉，一般句柄编号面
  维持登记。
- null 槽 wild 指针：emit_c guard 含 wild
  判、interp decode 判、ASM 仅 null 判，
  wild 非 null 槽三端未齐，一般
  null-OOB/wild ptr 维持登记。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 wild 非 null ptr）、
  bcrypt/rsa sign-verify-oaep/
  ed25519-ecdsa sign-verify 规格面、heap
  累积超帽 panic107、unicode 40M arena
  残差、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
- suite flaky：emit_c core_http_client_sse
  一/二跑 FAIL、三跑 PASS，单例 ok 且
  生成 C 与基线逐字同，归因 suite 上下文
  固定端口 server 形，未修（非本段面）。
