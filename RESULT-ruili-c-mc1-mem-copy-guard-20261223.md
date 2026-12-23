# RESULT ruili-c KF-NBR-01 mem_copy 簇负 count/null/重叠守卫（2026-12-23）

依据 muse relay 87691「第七段自选续开,probe先行
silent0门,残差挂账不动」。
基线 5d9f2ca021078a3c6729de47935b461cd281b6b0
（第六段 KF-NBR-01 gaps null 面 peer helpers 头，
已推 layola13/ocaml-sci 回读一致，suite1585/0/0，
登记 23/0/18、change_log46，478 match328/
mismatch0/timeout10/静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支一致、tracked 干净（既有
untracked scratch 不入仓不删）、磁盘 112G 可用；
登记表现读 23/0/18。不推送、不发 relay、不改
水位（待 watch 核推回读汇报 muse）；不碰 held 项
（residual11、inventory166/169、residual21/24/25、
resweep99 收尾、ococ hello、27 备份、SAB）；
待裁项不自决（i63 截断、40M arena 扩容、超帽
正数 fork2、calloc ASM 面、len/cnt 极大文案）。

**结论：自选最弱面第七段实施闭合，段内静默
错值 0，闸过。** 选 KF-NBR-01 gaps null 面子簇
sa_mem_copy / sa_mem_copy_nonoverlapping /
sa_mem_set（同一 ASM 块）：interp/emit_c 对负
count、null dst/src 均 no-op 且拷贝为
memmove-shaped（临时拷贝/stage），唯 ASM 只
test/jz，负 count rep movsb/stosb 越界、null
直接解引用、重叠 dst>src 前向涂抹（静默）；
附带 interp null src 抛 Runtime（emit_c no-op），
及 sa_mem_set 仅 ASM 有名（interp unknown、
emit_c weak stub，双端响亮未镜像）。
probe 19 形 before match5/fork14/静默1 →
after match18/fork1（fork 为 i63 count 残差
待裁，见下）/段内静默0；pin 10 名；full suite
1595/0/0；登记 23/0/18 不变、change_log47；
478 全扫 match328/mismatch0/timeout10 未解释0。

选型排除（现读登记表 23/0/18 后）：
KF-DIR-05 held 随166；KF-LDN-01/02
writev/sendmsg 待实施批；KF-SIG-01 SIGPIPE
翻向无裁定；KF-NBR-04/05 shapes 陈旧纯证据；
PAN/TMO 登记等价与 flaky 无真推进面；
KF-TLS-01 残差待裁；libc memcpy/memmove/
memset/memcmp 负 count 属 UB 邻面方向未锁。
mem_copy 簇方向已锁（镜像既有两端守卫值 +
ASM 既有 mem_set 名形），可闭合子段；一般
null-OOB 与累积超帽维持登记。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 5d9f2ca | 第六段头（已推回读） |
| probe | a7c2f70 | PROBE+证据 before，match5/fork14/静默1（19 形） |
| 实施 | d27a8c8 | ASM 三名守卫+重叠方向、interp null src、mem_set 双端镜像，after 段内静默0，证据补 19 行 |
| pin | 86803bf | mc1 pin 10 名，抽块单跑 10/10 后提交 |
| 登记+语料 | e3ad04c | gaps 核正、change_log47、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml sa_mem_copy/
  sa_mem_copy_nonoverlapping：count test/jz 改
  有符号 jle，count<=0 no-op；null dst/src
  no-op；重叠按 memmove 方向（dst>src 且
  dst<src+count 时后向 rep movsb，std/cld
  配对），镜像 interp 临时拷贝/emit_c stage。
  旧负 count/null SIGSEGV、重叠 dst>src
  静默涂抹。
- lib/emit_asm.ml sa_mem_set：count<=0 或
  null dst no-op（旧同上越界/解引用）。
- lib/interp.ml sa_mem_copy/
  nonoverlapping：count>0 且 src null no-op
  （同 emit_c 与 null dst 既有形；旧抛 Runtime
  「expected pointer」rc1；wild 非 null src
  仍抛）。
- lib/interp.ml sa_mem_set 新增镜像：byte
  land 0xFF、count<=0/null dst no-op、dst
  越界经 check_bounds 生长（超帽 panic101）、
  wild 非 null dst 抛 Runtime。
- lib/emit_c.ml sa_mem_set 入 core_externs/
  mem_externs、派发 sa_cx_mem_set（i63 count
  <=0/null dst no-op、超 DATA_MAX panic101、
  sa_cx_memset_dst shadow 感知填充）、helper
  名单登记 sa_cx_mem_set(_impl)。

## 读数

- probe（19 形×三端同源码，期望值编码
  ok/rc42、哨兵 99 验不写，脚本
  .tmp/mc1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match5/fork14/静默1——
  静默1（p09 重叠 dst=src+8 ASM 前向涂抹）；
  非静默 fork13（copy/nonoverlap/mem_set
  负 count 与 null ASM SIGSEGV、null src
  interp rc1、mem_set 正常/zero 两端响亮
  rc1、i63 残差 p16）。after match18/fork1
  （p16）/段内静默0。mem_set 单独声明+
  byte321 截断三端 ok/rc42 另测。证据
  known-fork-registry-mc1-evidence-
  20261223.jsonl 38 行（before19+after19）
  md5 2125cf9a001cd6a11db9d48bc86dcc8c。
- pin：mc1 10 名（copy/nonoverlap 负 count
  哨兵、copy null src 哨兵、copy null dst
  src 完好、重叠 dst>src 与 dst<src exact、
  mem_set 单独声明 byte 截断哨兵、mem_set
  负/null 哨兵、ASM 守卫文本 jle 两处+后向
  标签锁），抽块单独编译跑 10/10
  （.tmp/mc1/pin_only）后 checkpoint，suite
  日志内 10 名全 ok（1041-1050 行）。净增
  10 名。
- full suite：日志 .tmp/mc1/suite.log 1776 行
  md5 b16e91b5d0642f81a2d365fdc917537f，
  尾行原文 `1595 passed; 0 failed;
  0 skipped`，rc0，480s <10 分钟，FAIL
  逐名 0。基线 1585+净增10=1595 逐名合。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  46→47（末条 mc1-mem-copy-guard，87691，
  type 改），layers A24/B12/C5 不变，
  registry_sha256
  a486ae8cae83aa58bbfd26d00a39ea5979
  50574501db4373aa18c3e04492857a。
  validate（--probes）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/
  138；锚同步 change_log47/末条
  87691）。
- 478 全扫**已跑**：同 mf1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对
  build-c+cc，单例 5s、4 并发。
  首跑 match327/timeout11（多出
  29755ec96b KF-TMO-11 flaky 边缘
  interp 单端 timeout，单例复跑
  0.5-1.2s rc0 三连），第二跑 92.3s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。
  逐名对照 mf1 全扫：cat/rc/stdout
  差 0，stderr 差 2 例 timeout
  server_src stub 刷屏量，非本段面。
  证据 known-fork-registry-
  corpus478-mc1-evidence-20261223
  .jsonl.gz 入仓（11 行，gz 809,779
  字节 md5 f140a4798124708b3e109ecd
  e299321b，解压 208,251,844 字节
  md5 4c05311c17fb7fb69f5e3cec55f6
  d4b5 一致）；原始 sweep.jsonl 在
  .tmp/mc1/corpus478/（scratch 保留
  未清）。

## 未验/残差/待裁明列

- count 极大残差 fork1（probe p16）：
  sa_mem_copy count=2^62 时 interp i63
  截断负 no-op、emit_c i63 归一负
  no-op、ASM 正数大 count 越界
  SIGSEGV。同类极大正数 count（>1GiB）
  ASM 仍越界读/写对两端守卫值/超帽
  panic101。属 len/cnt 极大/i63 待裁
  登记，本段不自决，响亮形已探登记，
  不阻塞段内闸。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV（含 libc memcpy
  族 UB 面）、heap 累积超帽 panic107、
  unicode 40M arena 残差、RLIMIT_AS
  代价，未动。超帽正数 malloc/realloc
  fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
