# RESULT ruili-c KF-NBR-01 net 地址守卫（2026-12-24）

依据 muse relay 88421「第十三段入账83a4a7d6
suite1655/0。第十四段自选继续。」基线
83a4a7d68c27e672ae3134a887abcb28ee1061ad
（第十三段头，suite1655/0/0，登记 23/0/18
change_log53，478 match328/mismatch0/
timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位（完工后 watch
核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动（一般 null/OOB、bcrypt/rsa
sign-verify-oaep、ed25519/ecdsa sign-verify
规格面、heap 超帽 panic107、40M arena、
超帽 fork2、calloc、i63 一般形）。

**结论：自选最弱面第十四段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 net 地址八名
（sa_net_ipv4_parse_ascii /
sa_net_ipv6_parse_ascii /
sa_net_socket_addr_v4_parse_ascii /
sa_net_socket_addr_v6_parse_ascii /
sa_net_ipv4_format_ascii /
sa_net_ipv6_format_ascii /
sa_net_socket_addr_v4_format_ascii /
sa_net_socket_addr_v6_format_ascii）。
方向已锁且两端同值：parse 负 len 归一空串
返 0、out 先清零（4/16/8/32 字节）、null
text 正 len 返 0、null out 返 0 不写、
len>SA_CX_DATA_MAX(1073741824) 返 0；
format cap 负作无穷大全写返 1、cap 小截断
写 cap 字节返 0 且 olen=0、null addr/out
返 0 olen=0、null olen 返 0 不写。唯 ASM
parse 分叉：四入口无 tlen 守卫，v4/s4 负
len 与 v4 len=2^62 放行解析返 1 写 out
静默错值，s4/s6 len=2^62 SIGSEGV。
probe 60 形 before match55/fork5/静默3 →
after match60/fork0/段内静默0；pin 10 名；
full suite 1665/0/0；登记 23/0/18 不变、
change_log54；478 全扫 match328/
mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；bcrypt/rsa
sign-verify-oaep/ed25519-ecdsa sign-verify
规格面残差挂账。net 地址八名方向已锁
（镜像既有两端守卫值）；一般 null-OOB 与
累积超帽维持登记。本段 len=2^62 四形随
DATA_MAX 守卫一并闭合，i63 一般形残差
其余面不动。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 83a4a7d | 第十三段头 |
| probe | 9cfe35f | PROBE+证据 before，match55/fork5/静默3（60 形） |
| 实施 | c2b54f0 | ASM 四 parse 入口 tlen 守卫，after 静默0，证据补 60 行 |
| pin | 3e0ecb4 | na1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | 70334c5 | gaps 核正、change_log54、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml 四 parse 入口
  （sa_net_ipv4_parse_ascii /
  sa_net_ipv6_parse_ascii /
  sa_net_socket_addr_v4_parse_ascii /
  sa_net_socket_addr_v6_parse_ascii）out
  清零后加 tlen 有符号守卫：cmp [rsp+8],0
  jl fail、cmp [rsp+8],1073741824 jg fail，
  返 0；v4/v6 新增 .Lnp4_lenfail/
  .Lnp6_lenfail，s4/s6 复用既有
  .Lnsa4_fail/.Lnsa6_fail。镜像 emit_c
  sa_cx_net_*_parse 的 DATA_MAX 判与负 len
  归一空串、interp bytes_of_ptr 界。
- format 面与 interp/emit_c 未动（方向
  已锁端）；正常形路径不变。

## 读数

- probe（60 形×三端同源码，期望 rc+内容
  字节/slot，哨兵 170 验不写/清零，脚本
  .tmp/na1/probe.py 不入仓，静默=同 rc 异
  stdout，单形 8s 上限）：before
  match55/fork5/静默3——静默3 全为 ASM
  parse len 面（p02 v4 负 len、p14 s4 负
  len、p57 v4 len=2^62 放行返 1），fork2
  为 p59 s4/p60 s6 len=2^62 ASM
  SIGSEGV(-11)；interp/emit_c 60 形全 ok。
  after match60/fork0/段内静默0。证据
  known-fork-registry-na1-evidence-
  20261224.jsonl 120 行（before60+after60）
  md5 935ce50df279ab233be917affddc3fdc。
- pin：na1 10 名（四 parse 负 len/i63/
  正常、parse null out/null text、四
  format cap 负/截断/null、ASM 四入口
  tlen 守卫文本锁），抽块单独编译跑
  10/10（.tmp/na1/pin_only）后 checkpoint，
  suite 日志内 10 名全 ok（1111-1120
  行）。净增 10 名。
- full suite：日志 .tmp/na1/suite.log
  1846 行 md5 f1e5d4d75ac57d2241b0c46311
  091b24，尾行原文 `1665 passed;
  0 failed; 0 skipped`，rc0，522s
  <10 分钟，FAIL 逐名 0。基线 1655+净增
  10=1665 逐名合。前三跑如实记：1664/1
  （emit_c core_http_client 既往 flaky）、
  1663/2（core_http_client+core_pty 既往
  flaky 族，本段只动 emit_asm）、第三跑
  /tmp tmpfs 512M 满 No space left 中止
  （清自有 ocaml_sci_c_*/ocaml_sci_asm_*
  测试 scratch 后第四跑全绿）；日志
  suite1.log/suite2.log/suite3-nospace.log
  在 .tmp/na1/（scratch 保留未清）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  53→54（末条 na1-net-addr-guard，88421，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  bb7a4a37c5291fc25787dd4be09d0c0ae48586
  2db6d60278234f7db0425f68fd。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log54/末条
  88421）。
- 478 全扫**已跑**：同 x1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  单跑 97.3s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 x1 全扫：cat/rc/stdout 差
  0 例，stderr 差 3 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-corpus478-
  na1-evidence-20261224.jsonl.gz 入仓
  （11 行，gz 790,722 字节 md5
  9d213f3c3f74efad344d77dc7fad12b8，
  解压 md5 f0b2cae3264500f33e4ee1f48
  d95e698）；原始 sweep.jsonl 在
  .tmp/na1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr）、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- len 极大/i63 一般形待裁维持（前段
  登记形）；本段 net parse len=2^62
  四形随 DATA_MAX 守卫闭合，无新形。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
