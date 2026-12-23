# RESULT ruili-c KF-NBR-01 sa_bytes_buffer 守卫（2026-12-24）

依据 muse relay 88672「第十六段入账9a555918
suite1685/0/0。第十七段自选未覆盖邻簇继续,
残差不动。」基线
9a555918d7f8071e966982990a7e882ff45d465f
（第十六段头，suite1685/0/0，登记 23/0/18
change_log56，478 match328/mismatch0/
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

**结论：自选最弱面第十七段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_bytes_buffer 七名
（sa_bytes_buffer_new / _append /
_append_byte / _data / _len / _clear /
_free）。方向：三端表语义，unknown/dead
句柄 append/append_byte/clear/free 返 2、
len 返 0、data 返 null（句柄判定先于
len/null 判定，core_string_state 已钉
interp/emit_c）；append 负 len 归一空
返 0，null ptr 负/0 len 返 0，null ptr
正 len 与 len 超 DATA_MAX 返 1 内容不变；
append 拷贝入表，data 指向表内存储
（mutate 跨 append 可见，emit_c/ASM 同，
interp intern 缓存别名本段同步）；存储
增长无固定帽。唯 ASM 分叉：句柄裸指针
unknown 解引用 SIGSEGV、free no-op 死后
全返 0、固定 cap 65528 超帽返 5、负 len
无符号判返 5 或 rep movsb SIGSEGV；
interp data 共享 intern 缓存别名 mutate
丢失 2 形。probe 58 形 before
match29/fork29/静默19 → after match56/
fork2/段内静默0（fork2 为 len i63 截断
与 ASM 活表 4096 帽残差，登记）；
pin 10 名；full suite 1695/0/0；
登记 23/0/18 不变、change_log57；478 全扫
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
DER/net 地址/sa_fmt/sa_global；
sa_bytes_buffer 七名为未覆盖的
handle/ptr/len/cap 邻簇，方向已锁
（interp=emit_c 表语义）可真推进；
一般 null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 9a55591 | 第十六段头 |
| probe | 9d1e544 | PROBE+证据 before，match29/fork29/静默19（58 形） |
| 实施 | 77d9f9c | ASM 表化/增长/memmove + interp data 同步，after 段内静默0，证据补 58 行 |
| pin | bfa0943 | bb1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 7a01c5a | gaps 核正、change_log57、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：七名改表语义，静态表
  sa_bb_tab 4096 槽×32B {id,len,cap,data}
  + sa_bb_next（id 自 1000000 递增不复用），
  .Lbb_find 查表（null/unknown/dead 返
  空）；append 句柄先判、len<=0 返 0、
  len>1073741824 或 null 正 len 返 1，
  增长分配（cap 倍增经 .Lsa_net_alloc，
  失败返 5 内容不变）、自 append 重叠
  memmove 方向判；append_byte 同增长；
  data/len/clear/free 表判（free 清槽）；
  append/append_byte 入 net_alloc 发射表。
  旧 65536 固定块/cap 65528/裸指针句柄/
  free no-op 全退役。
- lib/interp.ml：bytes_buffers 值改
  (string ref * block option ref)，data
  返回本 buffer 自有块（旧 intern_text
  共享缓存），append/append_byte 前把
  mutate 过的 data 块同步回内容、后失效
  旧块；clear 失效。emit_c 未动（本为
  表+malloc 增长+data 指向表内）。

## 读数

- probe（58 形×三端同源码，期望 rc+len/
  data 字节，脚本 .tmp/bb1/probe.py 不
  入仓，静默=同 rc 异 stdout，单形 8s
  上限）：before match29/fork29/静默19
  ——段内静默18（ASM free no-op 家族 8、
  负/null-neg len 返 5 共 2、超 cap 返 5
  族 4、len 超界返 5 共 2、interp data
  别名 2），fork 非静默10（unknown 句柄
  SIGSEGV 6、超 cap 后 data null 读
  SIGSEGV 3、负 len 有内容 SIGSEGV 1）；
  残差 p57 静默1。after match56/fork2/
  段内静默0，fork2 即残差 p57/p58。
  证据 known-fork-registry-bb1-evidence-
  20261224.jsonl 116 行（before58+after58）
  md5 de45ec88ef57389fa96ce2bbd86243a6。
- pin：bb1 10 名（append/byte 形、neg/null
  守卫、unknown/null 句柄、free 死语义、
  增长 big、exact-cap、data mutate 同步
  拷贝、自 append 重叠、clear 复用双
  buffer、ASM 守卫文本锁），抽块单独
  编译跑 10/10（.tmp/bb1/pin_only）后
  checkpoint，suite 日志内 10 名全 ok
  （1141-1150 行）。净增 10 名。
- full suite：第一跑 1694/1（FAIL 逐名
  emit_c core_http_client，emit_c 本段
  未动，疑 flaky），复跑日志
  .tmp/bb1/suite2.log 1876 行 md5
  ea2804adf40f6744b0f591515a11d282，尾行
  原文 `1695 passed; 0 failed;
  0 skipped`，rc0，525.4s <10 分钟，
  FAIL 逐名 0。基线 1685+净增 10=1695
  逐名合。TMPDIR 落 .tmp/bb1/tmp。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  56→57（末条 bb1-bytes-buffer-guard，
  88672，type 改），layers A24/B12/C5
  不变，registry_sha256
  3a8282376171e17ee16835f78c5d35f5d3f973
  cd6b852e443719e771a9c1baa0。
  validate（--probes negative-probes）
  violations []、check-view diffs []、
  gate --expect 23,0,18 --untested 0 ok；
  harness S6/T6/U6 全 PASS（证据行 73/
  104/138；锚同步 change_log57/末条
  88672；segment2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 gl1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  第一跑 96.8s match327/timeout11
  （29755ec96b interp 单端 timeout
  flaky，KF-TMO-11 登记名），第二跑
  90.2s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 gl1 全扫：cat/rc/stdout/
  interp stderr 差 0 例；c stderr 差
  3 例 timeout server_src stub 刷屏量。
  语料无 sa_bytes_buffer 用例。
  证据 known-fork-registry-corpus478-
  bb1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 796,494 字节 md5
  86406ec5e81c904bfcadae9b2aa24f4b，
  解压 md5 701d6c2acec04cbc638b7755e822
  9ebb）；原始 sweep.jsonl 在
  .tmp/bb1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- append len 极大 i63 截断形（2^62）：
  interp/emit_c 截断负作空返 0，ASM
  超 DATA_MAX 返 1，方向未锁维持登记
  （probe p57 fork），待裁后归一。
- ASM 活表 4096 帽：同时活句柄超 4096
  new 返 0（interp/emit_c 无帽），probe
  p58 fork；表扫描 O(槽位) 每 op，
  append_byte 热循环大表未测性能。
  容量面待裁登记。增长分配走 heap
  bump 不回收（emit_c 同为 malloc 不
  free 旧块），累积超 heap 帽返 5。
- interp data 块：mutate 超出 len 的
  字节不回同步（块长=len），data 指针
  在 append/clear 后失效（旧块内容
  不再代表 buffer，三端同为借用语义）。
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
