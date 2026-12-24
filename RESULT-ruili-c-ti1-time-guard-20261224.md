# RESULT ruili-c KF-NBR-01 sa_time 守卫（2026-12-24）

依据 muse relay 91272「第38段自选最弱面。」，基线
ee123c698df2421d93d4466b0892b30f08ce154a
（第三十七段头，suite1895/0/0，登记
23/0/18 change_log77，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_time 全 23 名以外新面。

**结论：自选最弱面第三十八段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_time 全 23 名
（instant_ns、cpu_ns、unix_s、unix_ms、
unix_ns、sleep_ns、sleep_ms、
iso_from_unix_ms、parse_iso、get_full_year、
get_month、get_date、get_hours、get_minutes、
get_seconds、get_milliseconds、get_day、
set_field、format_utc、utc_now、buffer_data、
buffer_len、buffer_free）。方向以 interp
为准：parse_iso len i63 归一（Int64.to_int
截断，bit63+24 真解析 24、huge62 归负返 1、
超 DATA_MAX（1073741824）三端 panic101、
槽先清零、判定序不变），utc_now byte23
不写、哨兵存活。旧分叉：ASM parse len
无符号（bit63+24/10/23 返 bad 静默、
超帽 len 返 ok 静默错收），emit_c parse
len 未 i63 归一（huge62/huge62+24
panic101、bit63+24 返 bad），emit_c
utc_now 写 byte23=0 覆盖哨兵静默。probe
108 形 before match100/fork8/静默4 →
after match106/fork2/段内静默0（fork2
仅 panic101 明细文）；pin 10 名；suite
1905/0/0 分段定版（full 四跑超时尾部
FAIL0，如实披露见读数）；登记 23/0/18
不变、change_log78；478 全扫复跑定版
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0（首跑
时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为 net 纯助手/
ws 帧面/url_parse/compress/multipart/
cookie 值层/json/yaml/toml/regex/deno/io/
buffer/modstate/sync/chan/growvec/idmap/
env/bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem 等簇；任务明列
残差子簇均不碰。sa_time 为尚未覆盖的
len/null/buffer 槽同构邻簇（时钟/历法/
ISO 解析，无文件/网络副作用），且 ASM
parse 超帽 len 静默错收、emit_c utc_now
byte23 静默覆盖，probe 实测 fork8/静默4，
故取整簇收口。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | ee123c6 | 第三十七段头 |
| probe | 6876e5a | 证据 before，108 形 match100/fork8/静默4 |
| 实施 checkpoint | 640fda5 | ASM/emit_c parse len i63+超帽 panic101、emit_c utc_now byte23 不写 |
| 实施定版 | 672cbe1 | 证据 after，match106/fork2 仅 panic101 明细/段内静默0 |
| pin | 927407c | ti1 pin 10 名（抽块单跑收尾补验 10/10） |
| 登记+语料 | 87ff84d | gaps 核正、change_log78、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：sa_time_parse_iso len
  shl/sar i63 归一、超 DATA_MAX 跳
  .Lsa_panic_dyn panic101、len<4 有符号
  判定（负 len 返 1）；panic 发射名单
  补 sa_time_parse_iso。
- lib/emit_c.ml：sa_cx_time_parse_iso
  tlen i63 归一；sa_cx_time_utc_now 不再
  写 o[23]。
- interp 未改，方向真值全在 interp。

## 读数

- probe（108 形×三端同源码，期望 rc+
  ok/bad+槽/字节打印，脚本 .tmp/ti1/
  probe.py 不入仓，静默=同 rc 异 stdout）：
  before match100/fork8/静默4，after
  match106/fork2/段内静默0，fork2 为
  p072_parse_len_over 与
  p073_parse_len_bit63_over，三端同
  rc229 同 panic101 首行、仅 interp
  明细尾文不同。证据
  known-fork-registry-ti1-evidence-
  20261224.jsonl 216 行（before108+
  after108）md5
  9c90460e8ab0c79a91e37fc7f09a5ef4。
- pin：ti1 10 名（parse len bit63+24、
  parse len bit63+10、parse len huge62、
  parse len huge62+24、parse len neg、
  parse nullin pos、parse alias out in、
  utc now live、buffer live dead、asm
  guard text），抽块单跑 .tmp/ti1/pin_test
  10 passed/0/0 rc0，suite A 段日志内
  10 名全 ok。净增 10 名。
- suite：**分段定版** 1905/0/0，非 full
  一次定版，如实披露。A 段 1466/0/0
  （.tmp/ti1/suite-a2.log 1648 行 md5
  0e03699db6c8d2adb9b7ebdb9a41762e，尾行
  原文 `1466 passed; 0 failed;
  0 skipped`；首跑 suite-a.log 1465/1
  唯一 FAIL 为 tui pty interp
  (main.exe not found) 分段二进制位置
  假象，复跑已消）、B 段 426/0/0
  （suite-b.log 429 行 md5
  e57c101ba88b58976027180ab9b2672a）、
  尾段 13/0/0（suite-tail.log 16 行 md5
  6032539e2de49dff7bd80db29e5b5e8c），
  合计 1905/0/0。逐名核：三段 ok 名
  并集与 ne1 full 名集+ti1 10 名完全
  吻合（unique 1901，缺 0、多 0；3 个
  tls mtls 名双跑与 full 同形），基线
  1895+净增 10=1905 逐名合。full 四跑
  （suite/suite2/suite3/suite-run1.log）
  均 590–600s 超时 rc124 于尾部
  tls/mlkem 面（ok 1891/1898/1891/1891、
  FAIL 逐名 0），10 分钟单次上限内未
  跑完，故分段定版，不冒充 full。
  TMPDIR 落 .tmp/ti1/tmp、stdin
  /dev/null。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  77→78（末条 ti1-time-guard，91272，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  af4b740ffe864025792944dcd25332623cc69
  75b916831338a6615f3d0dd4741。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log78/末条 91272；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ne1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 98.7s match327/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout11，静默0，timeout
  未解释1 为 29755ec96b interp 超时
  （ne1/ws1 定版该例 match），时序边缘
  非本段面；复跑定版 92.8s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0，如实披露首跑
  flaky。与 ne1 全扫 cat/interp_rc/
  interp_out/c_rc/c_out/interp_err diff
  各 0，c_err diff 3 为 server_src 弱
  stub 文时序形。证据
  known-fork-registry-corpus478-ti1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 824,837 字节 md5
  6fcc4873657ca3d2521b59e6986548e4，解压
  md5 fc621559475f45e291bba9dc7c1b03cc）；
  原始 sweep.jsonl 在 .tmp/ti1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，无整串拷贝
  新增、无锁；parse 仍定长字段扫描。

## 未验/残差/待裁明列

- parse_iso len 在 DATA_MAX 内但超实际
  buffer 的 sub-cap over-read（interp
  界检捕获、ASM/emit_c 越界读）属登记
  类，未动；probe 未含此形。
- wild in/out 指针（interp present
  判定/响亮 store、ASM/emit_c 解引用）
  属一般 null-OOB 登记类，未动；probe
  未含此形。
- panic101 明细文 fork2（interp 带
  block 定位尾文、ASM/emit_c 无）维持
  登记，未动。
- 活时钟面（instant/cpu/unix/utc_now）
  probe 只验形状/界/哨兵，三端读数
  本身不可逐字对齐，未作等值断言；
  sleep 超帽/负形 probe 已含且三端
  一致。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync）、cookie jar14 名子簇、
  RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
