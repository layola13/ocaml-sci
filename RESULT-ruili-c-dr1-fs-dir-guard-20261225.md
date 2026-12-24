# RESULT ruili-c KF-NBR-01 sa_fs_dir 守卫（2026-12-25）

依据 muse relay 92003「44段入账，第45段自选
最弱面续。」，基线
81b4f65276123d252cca1919ec8d6f247676b6c7
（第四十四段头，suite1965/0/0 分段定版，登记
23/0/18 change_log84，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_fs_dir 全 16 名以外新面
（sa_std_fs_read_dir_entries/_json/
dir_entries_get 仅作同表观测连带）。

**结论：自选最弱面第四十五段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fs_dir 全 16 名
（read_dir_entries、read_dir_json、
dir_entries_len/entry/free/bulk、
dir_entry_name_ptr/file_name_ptr/name_len/
file_name_len/kind/ino/free、
dir_buffer_data/len/free）。方向以 interp
为准：ASM 改 4096 条句柄表（1000000 基 id、
键全句柄+state，槽 (h-1000000)&4095），
句柄/plen/maxe/idx i63 归一（bit63+live
命中、bit63+1 plen 真解析、bit63+2 maxe
取 2、负/huge62 maxe 取 0 且目录仍开），
free/entry_free 失效后 len0/entry2/字段0/
bulk0，plen<=0 空路径返 3、null path
plen>0 返 6、内嵌 NUL 返 3、plen>4095
返 6，dir_buffer 走 fmt 描述符 validator
+free 毒化，null out 槽（store 路径）响亮
store to non-pointer rc1（std read_dir 先
零槽判定序不变，std get/entry 成功路才存，
哨兵在 bad2/bad3 存活）；std 三名同表同
守卫。旧分叉：ASM 句柄为 entries 裸指针
（unknown/neg/huge62/bit63/big32 解引用
SIGSEGV，live+1/-1 移位读静默，free/
entry_free no-op 死后仍活静默），plen
无符号 >4095 返 6（bit63+1 拒、neg/
huge62 返 6 对空路径 3），null path
SIGSEGV，内嵌 NUL 截断前缀路径静默成功，
maxe/idx 无符号（neg/huge62/bit63 maxe
全读、bit63+0 idx 拒），bulk cap 无符号
（neg/huge62/bit63 全拷），dir_buffer
data=h+16/len=[h] 无校验 free no-op，
std get 先零槽吞哨兵，null out SIGSEGV；
emit_c bulk cap i63（bit63+2 拷 2 对
interp 全宽有符号 0）与 null out 静默
跳过；interp bulk cap 超 2^62 截断负崩
List.nth。三端同修。probe 106 形 before
match37/fork69/静默28 → after match106/
fork0/段内静默0；pin 10 名；suite
1975/0/0 分段定版；登记 23/0/18 不变、
change_log85；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata 等簇；
任务明列残差子簇（cookie jar、bcrypt/rsa/
ed25519/ecdsa sign-verify 规格面等）均
不碰。sa_fs_dir 为尚未覆盖的句柄/plen/
maxe 同构邻簇（只读目录扫描、无写副作用，
字段 getter 纯表查），且 ASM 裸指针句柄、
free 不失效、plen/maxe/idx/cap 无符号、
NUL 截断、dir_buffer 无校验多处静默，
probe 实测 fork69/静默28，故取整簇收口。
sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_std_fd/pidfd 为真 fd
副作用面、sa_ts/sa_mysql/sa_pg emit_c 为
ruled weak stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 81b4f65 | 第四十四段头 |
| probe | 7966950 | 证据 before 106 形 match37/fork69/静默28 |
| 实施 | f0da57b | ASM 句柄表+守卫、emit_c bulk/null out、interp bulk 不崩 |
| 修正 | 67e5f3f | entry lookup 保存 idx/出槽寄存器 |
| 证据 after | 629c43a | after 106 形 match106/段内静默0 |
| pin | a75542a | dr1 pin 10 名（抽块单跑 10/10） |
| 修正 | 94cd73a | dir 表 helpers 与 read_entries 触发拆分（bulk 单声明） |
| 登记+语料 | 78c8604 | gaps 核正、change_log85、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：read_entries 块首加
  .Lsa_dir_slot/.Lsa_dir_lookup/
  .Lsa_dir_register/.Ldr_loud_store（触发
  覆盖全 dir 名，read_entries 本体仍原
  触发，bulk 单声明不拉入 alloc/map_err）；
  read_entries 本体 maxe i63 钳位；
  read_dir_entries/std 成功后 register
  返回 1000000 基 id（原 entries 指针）；
  len/entry/free/bulk/dir_entry 六 getter/
  entry_free 改表查（idx i63、entry kind
  dword 存、null 槽响亮）；std get 表查
  不零槽、成功 register；四 wrapper plen
  经 .Lsa_meta_path_guard（i63、空路径、
  null 6、NUL 3、>4095 6），std 两名
  null out 响亮；dir_buffer 三名接
  .Ltime_buf_valid、free 毒化；bulk cap
  全宽有符号（<=0 或截断负拷 0）；BSS
  sa_dir_tab 98304 字节（4096×24）+
  sa_dir_next。
- lib/emit_c.ml：sa_cx_fs_loud_store；
  std_read_dir null out 响亮（先于零槽），
  dir_get/entries_entry 成功路 null 槽
  响亮；dir_bulk cap 全宽有符号（bit63+2
  拷 0、超 2^62 截断负拷 0）。
- lib/interp.ml：dir_entries_bulk 截断负
  n 返 0（原 n-1 回绕 max_int 崩
  List.nth Fatal rc2）。

## 读数

- probe（106 形×三端同源码，期望 rc+ok/bad
  或 fallible status rc，脚本
  .tmp/dr1/probe.py 不入仓，静默=同 rc
  异 stdout；fixture 目录 fix0/fix1/fix3
  在 .tmp/dr1 下）：before match37/fork69/
  静默28，after match106/fork0/段内静默0。
  证据 known-fork-registry-dr1-evidence-
  20261225.jsonl 212 行（before106+
  after106）md5
  515dc6fb14bc166c379a95707f1d006e。
  fork69 构成：unknown 类字段 6、maxe 4、
  live 句柄变换 6（bit63/huge62/big32/
  +1/-1/neg）、free 失效类 6、idx 2、
  bulk 6、plen/json/buffer 类 11、std
  观测 10、null out 8、path 错误类 10
  （plen neg/huge62/bit63、null、NUL
  等，含 json）。
- pin：dr1 10 名（fields unknown、live
  bit63、free then fields、max huge62、
  bulk cap huge62、plen bit63、embedded
  nul、buffer unknown、std get sentinel、
  asm guard text；dot/max 钳位形，
  cwd 无关），抽块单跑 .tmp/dr1/pin_test
  10 passed/0/0 rc0（stdin /dev/null），
  suite A 段日志内 10 名全 ok。净增 10 名。
- suite：**分段定版** 1975/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1536/0/0（.tmp/dr1/suite-a.log 1717 行
  md5 f7246ffd72b8cd07da32729444f458b5，
  7m25s）、B 段首跑 425/1（asm e2e small
  ld 未定义 .Lsa_fs_alloc/.Lsa_fs_map_err：
  bulk 单声明触发 read_entries 本体，
  94cd73a 拆分触发后复跑定版 426/0/0，
  suite-b.log 428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  md1 同）、尾段 13/0/0（suite-tail.log
  15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  md1 同），合计 1975/0/0。逐名核：三段
  ok 行 1974、unique 1971，md1 同口径
  1964/1961，新增恰 dr1 10 名、无消失
  名，基线 1965+净增 10=1975 逐名合。
  TMPDIR 落 .tmp/dr1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  84→85（末条 dr1-fs-dir-guard，92003，
  type 改），layers A24/B12/C5 不变，
  registry_sha256（视图登记）
  7e27551204746d73e0c2888f41c6d5626e8df3
  94c95f63467d40f165d4127a38。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log85/末条 92003；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 md1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match328/
  timeout10 但 e4bc24474d C 端跑完
  （judge timeout 未解释1，时序边缘），
  复跑定版 93.1s match328/mismatch0/
  emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。与 md1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-dr1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 831,418 字节 md5
  dfa452cd1160d75da8347c9e2843889e，解压
  md5 71559f087d75d61db399129615c8553c）；
  原始 sweep.jsonl 在 .tmp/dr1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095），句柄表单槽校验与
  chan/sync/task/metadata 4096 活表帽
  同形，无整串拷贝新增、无新锁。

## 未验/残差/待裁明列

- ASM 4096 条帽：超 4096 entries 后新
  句柄覆最旧槽，旧句柄 len/entry miss
  （与 modstate/env/idmap/chan/sync/task/
  metadata 4096 活表帽同类），interp/
  emit_c 无帽；probe 只验 65 个。
- 句柄编号跨 fs 族交错：ASM 仅 dir 计数
  （1000000 起），interp/emit_c fs_next
  与 metadata/file/process 句柄共享计数，
  交错创建时编号值分叉、跨族误传可能
  命中同号槽（字段语义不分叉）；probe
  只验 nz/相异。
- read_dir_json 句柄值形：interp/emit_c
  fmt 小句柄、ASM alloc 指针；dir_buffer
  live bit63 形 ASM validator 拒而
  interp/emit_c i63 命中，跨 producer
  fmt 句柄（metadata_json 等）喂
  dir_buffer 三端表属不同，未入 probe。
- plen 4096..1MiB 长路径：三端同返 6
  （ASM 帽/interp ENAMETOOLONG/emit_c
  cap）未入 probe（越界读形风险）；
  wild 非 null path/out 指针属一般
  null-OOB 登记类，未动。
- entries 顺序/ino 精确值：probe 只验
  计数、kind 集合、首条字段自洽与
  fix1 单条精确名长/kind，readdir 序
  三端同 FS 序未逐名核；kind 255 形
  （lstat 失败竞态）未验。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/
  chan/sync/task/metadata/dir）、cookie
  jar14 名子簇、RLIMIT_AS 代价，未动。
  超帽正数 malloc/realloc fork2 维持
  登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
