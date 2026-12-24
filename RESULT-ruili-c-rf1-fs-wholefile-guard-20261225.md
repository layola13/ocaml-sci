# RESULT ruili-c KF-NBR-01 sa_fs 整文件守卫（2026-12-25）

依据 muse relay 92079「第45段入账，第46段
自选最弱面开工。」，基线
522f55151a142582229c3e8a447b91f114dcddb2
（第四十五段头，suite1975/0/0 分段定版，登记
23/0/18 change_log85，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_fs 整文件全 9 名以外新面
（sa_std_fs_read_file/read_to_string/
read_file_base64 仅作同守卫观测连带）。

**结论：自选最弱面第四十六段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_fs 整文件全 9 名
（read_file、read_to_string、
read_file_base64、write_file、
write_file_base64、read_file_view、
read_buffer_data/len/free）。方向以 interp
为准：ASM 路径经 .Lsa_meta_path_guard
（plen i63 归一、plen<=0 空路径返 3、null
path plen>0 返 6、内嵌 NUL 返 3、plen>4095
返 6），maxb i63（负/huge62 开后返 6 且
miss 仍 3、bit63+2 取 2），blen i63
（负/huge62 空写、bit63+3 写 3），null 或
超 DATA_MAX(1GiB) data 开前返 6 文件不动，
read_buffer 走 fmt 描述符 validator+句柄
i63（bit63+live 命中）+free 毒化，null out
槽响亮 store to non-pointer rc1（std 先零
槽判定序不变，view 先 out_p 后 out_len），
b64 解码 pad 分支修正；std 三名同守卫。
旧分叉：ASM plen 无符号 >4095 返 6
（bit63+len 拒、neg/huge62 返 6 对空路径
3），null path SIGSEGV，内嵌 NUL 截断前缀
静默成功（写命中前缀文件），maxb 无符号
（neg/huge62 全读、bit63+2 忽略帽），blen
无符号（neg/huge62 巨大写、bit63+3 拒），
null/超帽 data 先截断文件再失败，
read_buffer data=h+16/len=[h] 无校验
（unknown/neg/huge62/bit63/big32 解引用
SIGSEGV、live±1 移位读静默），free no-op
死后仍活静默，null out SIGSEGV，b64 pad
分支反转（非 pad 组只出 1 字节、pad 组出
3 字节，live 写静默错）；emit_c null out
静默跳过、超 DATA_MAX blen 先截断再返 6、
write_b64 先解析路径（NUL 返 3 胜坏解码
6）。三端同修（interp 无改）。probe 104 形
before match43/fork61/静默33 → after
match104/fork0/段内静默0；pin 10 名；suite
1985/0/0 分段定版；登记 23/0/18 不变、
change_log86；478 全扫 match328/
mismatch0/timeout10 静默0，mismatch
未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 task/
thread/thr/pty/term/tui/time/net 纯助手/
ws/url_parse/compress/multipart/cookie
值层/json/yaml/toml/regex/deno/io/buffer/
modstate/sync/chan/growvec/idmap/env/
bytes_buffer/global/fmt/net-addr/DER/
crypto/string/str/mem/fs_metadata/fs_dir
等簇；任务明列残差子簇（cookie jar、
bcrypt/rsa/ed25519/ecdsa sign-verify
规格面等）均不碰。sa_fs 整文件为尚未覆盖
的 plen/maxb/blen/buffer 同构邻簇（读写只
落 probe fixture、字段 getter 纯表查），且
ASM plen/maxe/blen 无符号、NUL 截断写、
data 先截断、read_buffer 无校验、b64 pad
反转多处静默，probe 实测 fork61/静默33，
故取整簇收口。sa_fs_file 句柄为 fd+1000000
编码且与 std/fd 族共享句柄空间、sa_math
为 f64 末位面、keyring 依赖 libsecret
环境、sa_std_fd/pidfd 为真 fd 副作用面、
sa_ts/sa_mysql/sa_pg emit_c 为 ruled weak
stub 面，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | 522f551 | 第四十五段头 |
| probe | 60fddb0 | 证据 before 104 形 match43/fork61/静默33 |
| 实施 | 640878c | ASM 路径守卫/i63/validator/b64 pad/null out，emit_c null out/超帽/判定序 |
| 证据 after | 7f79bfa | after 104 形 match104/段内静默0 |
| pin | 529b7f7 | rf1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 52f000d | gaps 核正、change_log86、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：read_buffer 三名接
  .Ltime_buf_valid（触发表加三名）、句柄 i63
  归一、free 毒化 [h]=-1/[h+8]=0；
  .Lsa_fs_b64_dec pad 跳转 je→jne 两处；
  .Lsa_fs_open_read_all maxb i63 归一、负帽
  开后关 fd 返 6；新增 .Lrf_loud_store
  （std 三名+view 触发）；std 三名/read 三名/
  write/write_b64/view 九 wrapper 路径经
  .Lsa_meta_path_guard（err 原样返，fallible
  形 edx=0），std/view null out 先响亮再零
  槽（view out_p→out_len 序），write/
  write_b64 blen i63 钳位（<=0 空、>1GiB 或
  null data 开前返 6，b64 先解码后路径
  守卫，坏解码 6 胜 NUL 3）。
- lib/emit_c.ml：sa_cx_fs_loud_store 前置
  声明；std_read_whole/read_view null out
  响亮（view 判定序同 interp）；
  write_file 超 DATA_MAX blen 与 data_bad
  同走开前返 6；write_file_b64 改先校验/
  解码后开文件（坏解码 6 胜 NUL 3，超帽
  开前返 6）。
- lib/interp.ml：无改（方向基准）。

## 读数

- probe（104 形×三端同源码，期望 rc+ok/bad
  或 fallible status rc，脚本
  .tmp/rf1/probe.py 不入仓，静默=同 rc
  异 stdout；每形每端独立 fixture 目录
  f5/empty/bad/dir1/out 预置，写形同程序
  读回核内容）：before match43/fork61/
  静默33，after match104/fork0/段内静默0。
  证据 known-fork-registry-rf1-evidence-
  20261225.jsonl 208 行（before104+
  after104）md5
  01442fb92bda9037f5e7da979af9a6d9。
  fork61 构成：buffer 12、write 11、
  view 9、write_b64 9、err 路径类 7、
  std 观测 6、read max/plen 4、base64 2、
  tostring 1。huge62 经 i63 为负（plen 空
  路径 3、maxb 返 6、blen 空写），期望按
  interp 现读定版后 before 全量重跑。
- pin：rf1 10 名（buffer unknown、live
  bit63 buffer、free then buffer、max neg、
  plen bit63、embedded nul、write null
  data、write blen bit63、std view
  sentinel、asm guard text；dot/miss 形，
  cwd 无关、不建文件），抽块单跑
  .tmp/rf1/pin_test 10 passed/0/0 rc0
  （stdin /dev/null），suite A 段日志内
  10 名全 ok。净增 10 名。loud 形 interp
  在 try4_all 内抛 Runtime_error 不作 pin，
  由 probe 三形+ASM 文本锁 jz 计数 5 覆盖。
- suite：**分段定版** 1985/0/0，非 full
  一次定版，如实披露。A 段一跑定版
  1546/0/0（.tmp/rf1/suite-a.log 1727 行
  md5 15d0acb5e1e5bedcc0b16882b0c64ac4，
  7m25s）、B 段 426/0/0（suite-b.log
  428 行 md5
  c6cf2b7d02eca91bd683cda623a3e3d2，与
  dr1 同，3m10s）、尾段 13/0/0
  （suite-tail.log 15 行 md5
  e8e342306cadafd7dacf95317498c98f，与
  dr1 同），合计 1985/0/0。逐名核：三段
  ok 行 1984、unique 1981，dr1 同口径
  1974/1971，新增恰 rf1 10 名、无消失
  名，基线 1975+净增 10=1985 逐名合。
  TMPDIR 落 .tmp/rf1/tmp、stdin
  /dev/null。full 未跑（10 分钟单次上限
  内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  85→86（末条 rf1-fs-wholefile-guard，
  92079，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  48463607a61ddb93a2772088ce5ab0ade23d049
  6a320f6ac95e7eb55da4e8f7e。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/104/138；
  锚同步 change_log86/末条 92079；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 dr1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match327/
  timeout11（29755ec96b interp 超时，
  时序边缘），复跑定版 90.5s match328/
  mismatch0/emit_reject115/match_stub18/
  stub_surface7/timeout10，静默0；
  consumer 判定 mismatch 面全 0、timeout
  面登记等价10/未解释0。与 dr1 全扫 cat/
  interp_rc/interp_out/c_rc/c_out/
  interp_err diff 各 0，c_err diff 3 为
  server_src 弱 stub 文时序形。证据
  known-fork-registry-corpus478-rf1-
  evidence-20261225.jsonl.gz 入仓（11 行，
  gz 783,792 字节 md5
  42d8a8ef564b8c49f37231f9063f04e9，解压
  md5 0056a32a6e0e6caac4944ba90ca6166b）；
  原始 sweep.jsonl 在 .tmp/rf1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较+NUL 扫描至多
  plen（<=4095），validator 常数次比较，
  无整串拷贝新增、无新锁。

## 未验/残差/待裁明列

- ASM read_all 16777215 alloc 帽：文件或
  proc 形内容超帽且 maxb 更大时截断静默，
  interp/emit_c 无帽；probe 只验小文件。
  blen 恰 1GiB 边界（interp 零填长写）未验。
- 句柄值形：interp/emit_c fmt 小句柄、ASM
  描述符指针；跨 producer fmt 句柄
  （metadata_json/dir json 等）喂
  read_buffer 三端表属不同，未入 probe。
  空内容 buffer_data：interp null、ASM/
  emit_c 非 null，未入 probe 形（pin 避开），
  维持残差。
- plen 4096..1MiB 长路径：三端同返 6
  （ASM 帽/interp ENAMETOOLONG/emit_c
  cap）未入 probe（越界读形风险）；
  wild 非 null path/data/out 指针属一般
  null-OOB 登记类，未动。
- write 权限/磁盘满/符号链接跟随等 FS
  语义三端同 syscall/Unix 序未逐形核；
  read_to_string UTF-8 严判只验
  0xFF 0xFE 形。
- KF-NBR-01 其余邻面维持：一般
  null/OOB SIGSEGV、bcrypt/rsa
  sign-verify-oaep/ed25519-ecdsa
  sign-verify 规格面、heap 累积超帽
  panic107、unicode 40M arena 残差、
  4096 活表帽（modstate/env/idmap/chan/
  sync/task/metadata/dir）、cookie jar14
  名子簇、RLIMIT_AS 代价，未动。超帽正数
  malloc/realloc fork2 维持登记待裁。
- 待裁维持：40M arena 扩容、calloc
  ASM 面、RSA>2048 客户端
  CertificateVerify ASM 响亮拒、
  KF-TLS-01 连绿销登记阈值 N，未动。
- KF-NBR-04/05 shapes 陈旧、KF-SIG-01
  SIGPIPE 继承分叉维持登记未动。
