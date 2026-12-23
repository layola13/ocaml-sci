# RESULT ruili-c KF-NBR-01 sa_string_* 产出型子簇守卫（2026-12-24）

依据 muse relay 88086「第九段入账 ec7a57e
suite1615/0。第十段自选继续。」基线
ec7a57edd00b1af624b52c3d6ec0441fa7990ad5
（第九段 KF-NBR-01 gaps null-OOB sa_string_*
检索九名头，已推 layola13/ocaml-sci 回读一致，
suite1615/0/0，登记 23/0/18 change_log49，
478 match328/mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）、磁盘
112G 可用；登记表现读 23/0/18。不推送、不发
relay、不改水位（完工后 watch 核推回读汇报
muse）；不碰 held 项（residual11/21/24/25、
inventory166/169、resweep99、ococ hello、SAB）；
残差挂账不动（len 极大 i63、40M arena、超帽
fork2、calloc、一般 null-OOB 待裁面不自决）。

**结论：自选最弱面第十段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps[2] null-OOB
面子簇 sa_string_* 产出型十名（concat /
from_bytes / from_char_code / from_code_point /
to_lower_ascii / to_upper_ascii / repeat /
pad_start / pad_end / replace，同一 ASM 块；
检索九名第九段已修、index_stat 恒 0 不在内）。
第八/九段排除产出型因分配面与帽面交织；本段
只取负 len/null/count/target/code 守卫面：
interp bytes_of_ptr len<=0 作空串、null 正 len
各名 catch 返 0 句柄，emit_c sa_cx_st_in i63
归一、bad=(len>MAX 或 len>0 且 null)、
n=len>0?len:0 同值；repeat count<=0 返空
（bad 先行）、pad target 有符号/plen 归一、
replace nlen 负空针/rlen 负空替换、fcp 负/
代理/超界 U+FFFD。唯 ASM 无守卫，负 len/null
SIGSEGV、pad plen 负无符号 tile 与 replace
nlen 负返 hay 静默错值、fcp movsxd edi 截断
2^32+65 静默返 "A"。probe 56 形 before
match16/fork40/静默6 → after match55/fork1
（fork 为 i63 len 残差待裁，见下）/段内静默0；
pin 10 名；full suite 1625/0/0；登记 23/0/18
不变、change_log50；478 全扫 match329/
mismatch0/timeout9 未解释0（rsakeygen flaky
本轮 match，见读数）。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁。产出型十名方向已锁
（镜像既有两端守卫值），帽面（正数极大
len/count/target 分配失败/超帽）不入段；
一般 null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ec7a57e | 第九段头（已推回读） |
| probe | 8dee5e1 | PROBE+证据 before，match16/fork40/静默6（56 形） |
| 实施 | 008a9f8 | ASM 十名守卫，after 段内静默0，证据补 56 行 |
| pin | 35156f8 | sp1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | a533ef9 | gaps 核正、change_log50、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml sa_string_from_bytes：len<=0
  归一 0 走 finish 空句柄，null 正 len 返 0。
- sa_string_concat：双 len 归一、任一归一正长
  且 ptr null 返 0，alloc 总长与 rep movsb
  计数用归一值。
- sa_string_to_lower/upper_ascii：同归一/bad
  返 0，循环界用归一 len。
- sa_string_repeat：bad（null 正 len）先于
  count 判定返 0，len/count 负归一 0，总长
  归一值乘积，空返空句柄。
- .Lsa_str_pad（pad_start/end 共用）：s/pad
  双归一/bad 返 0，target 比较改有符号 jle
  （target 负返 s 克隆），plen 归一 0 返 s，
  len 负 s 空时纯填充 target。
- sa_string_from_code_point：去 movsxd edi，
  全宽有符号判负/代理/>0x10FFFF 返 U+FFFD。
- sa_string_replace：三 len 归一、任一 bad
  返 0，归一后走既有空针（nlen0 逐字/前缀
  插入）与 general 路径。
- from_char_code 低 8 位三端本同，未动。
- 仅 ASM 入口常数判，正常形逐字节路径不加
  检查；interp/emit_c 未动（方向已锁端）。

## 读数

- probe（56 形×三端同源码，期望内容+长度
  编码 ok/rc42、句柄 0 编码 zero，脚本
  .tmp/sp1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match16/fork40/静默6——
  段内静默5（pad plen 负×2、replace nlen
  负×2、fcp 2^32+65）；非静默 fork34（负
  len/null 等 ASM SIGSEGV rc-11）；match16
  含正常形、fcc 负、fcp 负/代理/超界、
  replace 双负巧合。interp/emit_c 56 形全
  ok。after match55/fork1（p56）/段内静默0。
  证据 known-fork-registry-sp1-evidence-
  20261224.jsonl 112 行（before56+after56）
  md5 3bf19fe2b4a8d4519638d9cabea13a8e。
- pin：sp1 10 名（concat 负 len、concat/
  from_bytes null 与负、case 负/null、repeat
  count/len 负、repeat null bad 先行、pad
  len/plen/target 负、pad_end 正常/null 与
  pad_start null 负、replace nlen/rlen 负、
  replace null 与 fcp 全宽 code、ASM 守卫
  文本十标签锁+无 movsxd edi），抽块单独
  编译跑 10/10（.tmp/sp1/pin_only）后
  checkpoint，suite 日志内 10 名全 ok
  （1071-1080 行）。净增 10 名。
- full suite：日志 .tmp/sp1/suite.log 1806 行
  md5 758be007b8f0dda3b877b2a7ba5631ef，
  尾行原文 `1625 passed; 0 failed;
  0 skipped`，rc0，493s <10 分钟，FAIL
  逐名 0。基线 1615+净增10=1625 逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  49→50（末条 sp1-string-producing-guard，
  88086，type 改），layers A24/B12/C5 不变，
  registry_sha256
  639a6acddcf825069facfca37989da466
  ca7a67bfc62af01eb299c0bd3017949。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log50/末条
  88086）。
- 478 全扫**已跑**：同 sg1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  首跑 match326/timeout12（flaky 边缘
  两例 interp 超时），重跑 91.0s
  match329/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout9，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价9/未解释0。
  逐名对照 sg1 全扫：cat/rc/stdout 差
  仅 e4bc24474d rsakeygen_src（sg1 轮
  timeout、本轮 match，flaky 边缘），
  stderr 差 3 例 timeout server_src
  stub 刷屏量，非本段面。证据
  known-fork-registry-corpus478-sp1-
  evidence-20261224.jsonl.gz 入仓
  （10 行，gz 734,273 字节 md5
  2da0af97dba8f481b931aa33c86b6b36，
  解压 188,888,875 字节 md5
  cfd72c45e7944b3fd23739c46b755f47
  一致）；原始 sweep.jsonl 在
  .tmp/sp1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- len 极大残差 fork1（probe p56）：
  sa_string_concat alen=2^62 时 interp
  Int64.to_int 截断负、emit_c i63 归一负，
  作空串返 "def"；ASM 正数极大 alloc 超帽
  返 0 句柄（静默形）。同类极大正数
  len/count/target ASM 仍 alloc 失败/超帽
  对两端守卫值。属 len 极大/i63 待裁登记，
  本段不自决，形已探登记，不阻塞段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 null out slot、
  wild 非 null ptr）、heap 累积超帽
  panic107、unicode 40M arena 残差、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
