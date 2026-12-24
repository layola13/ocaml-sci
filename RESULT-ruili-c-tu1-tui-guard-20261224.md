# RESULT ruili-c KF-NBR-01 sa_std_tui 守卫（2026-12-24）

依据 muse relay 91448「第39段自选最弱面续。」，基线
a41600aec13513d34ed1d689da4fd2676a959b3d
（第三十八段头，suite1905/0/0 分段定版，登记
23/0/18 change_log78，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_std_tui 全 15 名以外新面。

**结论：自选最弱面第三十九段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_std_tui 全 15 名
（supported、create、destroy、enter、leave、
resize、size、clear、invalidate、set_cell、
write_text、render、flush、feed、poll_event）。
方向以 interp 为准：句柄 i63 归一（bit63+h
命中活会话），write_text 代理/超 0x10FFFF
cp 跳过存格仍计 written，CSI 参数片严判
（非数字或超 OCaml max_int 整片归 0，
mouse x/y int64 至事件字段 U32 截断），
poll timeout 全宽钳位（超 i32max 钳 max，
低于 i32min 作 -1 阻塞）。旧分叉：ASM
lookup 拒 bit63+h 返 2 静默，write 存代理
cp 渲染异字节静默，CSI 参数跳非数字且
溢出回绕（冒号片 1:1 作 11、2^64+11 作
11），poll timeout edi 截 i32（huge62/
big32 作 0 即时超时、-big32 作 0），emit_c
参数 int64 溢出回绕且 mouse x/y 截 int
（big32 x 错位）。probe 129 形 before
match115/fork14/静默14 → after match129/
fork0/段内静默0；pin 10 名；suite
1915/0/0 分段定版（如实披露见读数）；
登记 23/0/18 不变、change_log79；478
全扫复跑定版 match328/mismatch0/timeout10
静默0，mismatch 未解释0、timeout 未解释0
（首跑时序边缘 1 例，见读数）。

选型：登记表 gaps[2] 已闭合面为 sa_time/
net 纯助手/ws 帧面/url_parse/compress/
multipart/cookie 值层/json/yaml/toml/regex/
deno/io/buffer/modstate/sync/chan/growvec/
idmap/env/bytes_buffer/global/fmt/net-addr/
DER/crypto/string/str/mem 等簇；任务明列
残差子簇（cookie jar14 等）均不碰。
sa_std_tui 为尚未覆盖的句柄/len/cap/null
槽同构邻簇（内存会话、diff 渲染、事件
解析，无文件/网络副作用），且 ASM 句柄
bit63 形静默返 2、CSI 参数回绕静默错
事件，probe 实测 fork14/静默14，故取整簇
收口。sa_math 为 f64 末位面、env 余名属
已做簇，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | a41600a | 第三十八段头 |
| probe | f1a992b | 证据 before，129 形 match115/fork14/静默14 |
| 实施定版 | 3790f69 | ASM/emit_c 守卫修复，证据 after match129/段内静默0 |
| pin | 0e62ffb | tu1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 7771511 | gaps 核正、change_log79、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/tui_asm.ml：.Ltui_lookup 句柄 shl/sar
  i63 归一；write_text 代理/超限 cp 跳过
  存格（仍 inc cx/written）；CSI 参数片
  严判（非数字/超 max_int 整片归 0，帧
  扩 16 字节存坏片标）；poll_event timeout
  全宽读入钳位 i32 域（原 mov r13d, esi）。
- lib/emit_c.ml：sa_cx_tui_param 改 int64
  返回、乘前界检防回绕、去符号路（参数
  字节集不含符号）；nums/b/nx/ny/m/v 全
  int64，mouse x/y 仅事件字段截 i32。
- interp 未改，方向真值全在 interp。

## 读数

- probe（129 形×三端同源码，期望 rc+
  ok/bad+槽/事件字段/渲染字节打印，脚本
  .tmp/tu1/probe.py 不入仓，静默=同 rc 异
  stdout）：before match115/fork14/静默14，
  after match129/fork0/段内静默0。证据
  known-fork-registry-tu1-evidence-
  20261224.jsonl 258 行（before129+
  after129）md5
  55d9bb97f595182c9c8509cc261f1d03。
  fork14 构成：bit63 句柄 5、write 代理
  1、mouse 大/巨 x 2、CSI 冒号/回绕/mods
  巨参 3、poll timeout 巨值 3。
- pin：tu1 10 名（bit63 handle size clear、
  bit63 handle write render、write utf8
  invalid surrogate、poll mouse big x、
  poll mouse huge x、poll tilde colon
  param、poll tilde wrap param、poll mods
  huge param、poll timeout huge62 eof、
  asm guard text），抽块单跑 .tmp/tu1/
  pin_test 10 passed/0/0 rc0（stdin
  /dev/null），suite A 段日志内 10 名全
  ok。净增 10 名。
- suite：**分段定版** 1915/0/0，非 full
  一次定版，如实披露。A 段 1476/0/0
  （.tmp/tu1/suite-a2.log 1657 行 md5
  0d70b4804c2834c187b1db56189d2d61，尾行
  原文 `1476 passed; 0 failed;
  0 skipped`；首跑 suite-a.log 1475/1
  唯一 FAIL 为 tui pty interp
  (main.exe not found) 分段二进制位置
  假象，移至 _build/default/test/ 复跑
  已消）、B 段 426/0/0（suite-b.log 428
  行 md5 c6cf2b7d02eca91bd683cda623a3e3d2）、
  尾段 13/0/0（suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f），
  合计 1915/0/0。逐名核：三段 ok 名并集
  与 ti1 分段名集+tu1 10 名完全吻合
  （unique 1911，缺 0、多 0；3 个 tls
  mtls 名双跑与 ti1 同形），基线 1905+
  净增 10=1915 逐名合。TMPDIR 落
  .tmp/tu1/tmp、stdin /dev/null。full
  未跑（ti1 四跑均 590–600s 超时尾部
  FAIL0，10 分钟单次上限内分段定版，
  不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  78→79（末条 tu1-tui-guard，91448，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  ddbffbf679b98e21600ab232f88dda079ce862
  c39e1a90d1ade4c74fabaccc18。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log79/末条 91448；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 ti1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 94.1s match327/
  mismatch1/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默1，mismatch
  为 fc7a33c217 interp tot=1 对 c tot=19
  （ti1 定版该例 match、tot=19），时序
  边缘非本段面；复跑定版 92.8s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0，如实披露首跑
  flaky。与 ti1 全扫 cat/interp_rc/
  interp_out/c_rc/c_out/interp_err diff
  各 0，c_err diff 3 为 server_src 弱
  stub 文时序形。证据
  known-fork-registry-corpus478-tu1-
  evidence-20261224.jsonl.gz 入仓（11 行，
  gz 807,753 字节 md5
  331bdd313a23cdf6df0bb4ccd7bd905d，解压
  md5 9b0f4c1cc9d45ede4e6d1789697d28b1）；
  原始 sweep.jsonl 在 .tmp/tu1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，CSI 参数每字节
  一次界检，无整串拷贝新增、无锁。

## 未验/残差/待裁明列

- wild 非 null 指针（out/text/bytes/ev
  槽）属一般 null-OOB 登记类，未动；
  probe 未含此形。
- enter/flush 活终端面：probe 只验
  enter 非 tty 返 8、leave 未 entered
  返 0、flush 渲染字节写 stdout；真 tty
  raw/alt-screen 进出与 saved termios
  恢复未验（无 tty 环境），三端同构代码
  未动。
- 会话帽 16 与队列帽 4096 probe 已含
  且三端一致；create 分配失败返 6 路
  未验。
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
