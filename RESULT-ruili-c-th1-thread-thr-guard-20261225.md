# RESULT ruili-c KF-NBR-01 sa_thread/sa_thr 守卫（2026-12-25）

依据 muse relay 91743「第41段收到，第42段自选
最弱面续。」，基线
cd8c8b5cea26e3cbdf213fa815b1e3d2d0198308
（第四十一段头，suite1935/0/0 分段定版，登记
23/0/18 change_log81，478 match328/
mismatch0/timeout10 静默0），分支
ruili-c-panic-residual-design，工作区
~/workspace/ocaml-sci-panic-residual-design。
开工现读 HEAD/分支与基线一致、tracked 干净
（既有 untracked scratch 不入仓不删）。
不推送、不发 relay、不改水位/memory（完工后
watch 核推回读汇报 muse）；不碰 held 项
（residual11/21/24/25、inventory166/169、
resweep99、ococ hello、27、SAB）；残差挂账
不动，不扩大到 sa_thread/sa_thr 全 13 名以外
新面（pthread_spawn 仅作 raw_join live 句柄
来源连带记录结果/句柄）。

**结论：自选最弱面第四十二段实施闭合，段内
静默错值 0，闸过。** 选 KF-NBR-01 gaps[2]
null-OOB 邻簇 sa_thread/sa_thr 全 13 名
（tls_get、tls_set、mutex_lock、mutex_unlock、
cond_wait、cond_broadcast、local_supported、
local_slot、current_id、yield_now、
as_pthread_t、into_pthread_t、
raw_pthread_join）。方向以 interp 为准：
thr null mutex/cond 用静态替身词镜像 interp
key(-1,0)/broadcast no-op（lock/unlock/
broadcast 返 0，cond_wait timeout>=0 返
110），as/into/raw_join null out 槽响亮
error[Runtime]: store to non-pointer rc1
（ASM exit_group 231 压子线程竞态），
local_supported null 返 -22 符号扩展，
local_slot 表 64 扩 4096 条，raw_join 句柄
i63 归一（bit63+live 命中），unknown/0/负/
huge62/bit63 返 2 槽 U32 清零，live 真等待
子线程结束报 result U32、二 join 返 2。
旧分叉：ASM raw_join 任意非零返 0 槽 0 不
等待（unknown 静默成功、live 结果丢失且
子线程 exit 竞态 rc 漂移），as/into null
out SIGSEGV，supported null -22 零扩展
（4294967274），local_slot 超 64 key 别名
cell0 静默串值，ASM/emit_c thr null
mutex/cond SIGSEGV，emit_c as/into/raw_join
null out 静默跳过返 0/2。probe 77 形
before match48/fork29/静默10 → after
match77/fork0/段内静默0；pin 10 名；suite
1945/0/0 分段定版（如实披露见读数）；登记
23/0/18 不变、change_log82；478 全扫
match328/mismatch0/timeout10 静默0，
mismatch 未解释0、timeout 未解释0。

选型：登记表 gaps[2] 已闭合面为 pty/term/
tui/time/net 纯助手/ws/url_parse/compress/
multipart/cookie 值层/json/yaml/toml/regex/
deno/io/buffer/modstate/sync/chan/growvec/
idmap/env/bytes_buffer/global/fmt/net-addr/
DER/crypto/string/str/mem 等簇；任务明列
残差子簇（cookie jar、bcrypt/rsa/ed25519/
ecdsa sign-verify 规格面等）均不碰。
sa_thread/sa_thr 为尚未覆盖的句柄/null 槽/
表帽同构邻簇（与 sync/chan 同并发域，活
pthread_spawn 可测，无网络副作用），且 ASM
raw_join unknown 静默返 0、local_slot 64
帽别名、null 面三端三形（interp 响亮或
no-op、ASM SIGSEGV、emit_c 静默跳过）多处
静默，probe 实测 fork29/静默10，故取整簇
收口。sa_math 为 f64 末位面、keyring 依赖
libsecret 环境、sa_task 与本簇同域但
spawn/supervised 入口面更宽，均避开。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 基线 | cd8c8b5 | 第四十一段头 |
| probe | c2eb8d0 | 证据 before 77 形 match48/fork29/静默10 |
| 实施 | f974bde | ASM/emit_c 守卫修复 |
| 证据 after | e1f45b0 | after 77 形 match77/段内静默0 |
| pin | 407b362 | th1 pin 10 名（抽块单跑 10/10） |
| 登记+语料 | 38acbf4 | gaps 核正、change_log82、harness 锚、478 证据 gz |
| 收尾 | 本 RESULT 提交 | 只加本文件 |

## 实施面

- lib/emit_asm.ml：pthread_spawn 子线程存
  result、父记录 joinable 句柄（detached 不
  记录，镜像 interp thread_results），clone
  失败负值走 fail；raw_join null out 响亮、
  句柄 i63 归一、unknown 返 2、live futex
  等待 cleartid 后写 result U32 并清句柄；
  as/into null out 响亮（.Lth_loud_store，
  exit_group 231）；local_supported -22
  mov rax 符号扩展；local_slot 表 64→4096
  条（hash and 4095，bss 98304）；thr
  mutex_lock/unlock/cond_broadcast/
  cond_wait null 指针替静态词
  sa_thr_null_mutex/sa_thr_null_cond。
- lib/emit_c.ml：thr mutex/cond null 同替
  静态词；tk_pthread_t/raw_join null out
  响亮 store to non-pointer（sa_cx_tk_loud_
  store），raw_join 槽清零判定序不变。
- interp 未改，方向真值全在 interp。

## 读数

- probe（77 形×三端同源码，期望 rc+ok/bad
  +槽字段，脚本 .tmp/th1/probe.py 不入仓，
  静默=同 rc 异 stdout）：before match48/
  fork29/静默10，after match77/fork0/段内
  静默0。证据 known-fork-registry-th1-
  evidence-20261225.jsonl 154 行
  （before77+after77）md5
  ef6cfb6db0a07777a6c3620c624372a1。
  fork29 构成：thr null mutex/cond 8、
  supported null 1、localslot 65/200 keys
  2、as/into null out 4、rawjoin unknown
  7、rawjoin null out 2、rawjoin live 5。
- pin：th1 10 名（mutex null、cond
  broadcast null、cond wait both null、
  supported null、localslot 65 keys、
  rawjoin live twice、rawjoin unknown、
  rawjoin live、rawjoin live bit63、asm
  guard text），抽块单跑 .tmp/th1/pin_test
  10 passed/0/0 rc0（stdin /dev/null），
  suite A 段日志内 10 名全 ok。净增 10 名。
  loud 形 pin 因 try4 interp 抛 Runtime_
  error 未入 pin，probe 已覆盖。
- suite：**分段定版** 1945/0/0，非 full
  一次定版，如实披露。A 段 1506/0/0
  （.tmp/th1/suite-a.log 1687 行 md5
  dbfc50f32d3590b97ab98fd8de82e903；首跑
  1505/1 唯一 FAIL 为 tui pty interp
  main.exe not found，系分段二进制位置致
  ../bin/main.exe 缺失，补 symlink 后复跑
  已消）、B 段 426/0/0（suite-b.log 428
  行 md5 c6cf2b7d02eca91bd683cda623a3e3d2，
  与 pt1 同）、尾段 13/0/0（suite-tail.log
  15 行 md5
  e8e342306cadafd7dacf95317498c98f，与 pt1
  同），合计 1945/0/0。逐名核：三段 ok 名
  并集 unique 1942（3 个 tls mtls 名双跑
  与 pt1 同形），基线 1935+净增 10=1945
  逐名合。TMPDIR 落 .tmp/th1/tmp、stdin
  /dev/null。full 未跑（前段 full 均
  590–600s 超时尾部 FAIL0，10 分钟单次
  上限内分段定版，不冒充 full）。
- 登记表：KF-NBR-01 gaps[2] 核正+
  last_seen 更新，entries/candidates/
  tombstones 23/0/18 不变（不退役：
  null-OOB/累积帽仍在），change_log
  81→82（末条 th1-thread-thr-guard，
  91743，type 改），layers A24/B12/C5
  不变，registry_sha256（视图登记）
  87572e888c4569dd4a4fa7c5828994ab0d1392a
  6c0db432644845fa0ff08614b。validate
  （--probes known-fork-registry-
  negative-probes.json）violations []、
  check-view diffs []、gate --expect
  23,0,18 --untested 0 ok；harness
  S6/T6/U6 全 PASS（证据行 73/96/138；
  锚同步 change_log82/末条 91743；
  segment1/2/3 证据文件已还原未入仓）。
- 478 全扫**已跑**：同 pt1 口径
  corpus.json 475（md5 41a2200a…）+
  examples 3，interp run 对 build-c+cc，
  单例 5s、4 并发。首跑 match326/
  timeout12（29755ec96b、9167d8f1f9
  interp 时序超时），复跑定版 91.6s
  match328/mismatch0/emit_reject115/
  match_stub18/stub_surface7/timeout10，
  静默0；consumer 判定 mismatch 面全 0、
  timeout 面登记等价10/未解释0。与 pt1
  全扫 cat/interp_rc/interp_out/c_rc/
  c_out/interp_err diff 各 0，c_err diff
  3 为 server_src 弱 stub 文时序形。
  证据 known-fork-registry-corpus478-
  th1-evidence-20261225.jsonl.gz 入仓
  （11 行，gz 798,310 字节 md5
  73330574ae68f67d722fe1020b6796be，解压
  md5 1e359ab2406ad421cc5c492858d02cb6）；
  原始 sweep.jsonl 在 .tmp/th1/corpus478/
  （scratch 保留未清）。
- 性能：守卫常数次比较，raw_join 等待与
  既有 sa_pthread_join 同 futex 形，
  local_slot 探查上限 4096 与既有活表帽
  同形，无整串拷贝新增、无新锁。

## 未验/残差/待裁明列

- mutex 自重锁：interp 同步模型返 EDEADLK
  35，ASM/emit_c 真 futex 阻塞（他线程持
  锁须阻塞，owner 追踪未做），interp 注释
  已登记语义分叉；probe 未含此形，未动。
- cond_wait 负 timeout/大 timeout：interp
  同步模型负返 0 伪唤醒、非负立即 110，
  ASM/emit_c 真等待（负无限、大值 deadline
  远期）；probe 只含 timeout 0/1/5 返 110
  形，余登记残差未动。
- current_id 非主线程：ASM/emit_c Linux
  gettid，interp getpid（residual17 已登记
  fork）；probe 只验主线程非零且自洽。
- ASM 单槽 spawn：句柄/result/tid 全局单
  槽，多次 spawn 后仅末个可 raw_join，
  detached 不记录句柄；interp/emit_c 多
  线程表。probe 未含多 spawn 形，登记
  残差。
- local_slot 4096 条帽：超帽别名 cell0
  （与 modstate/env/idmap/chan/sync 4096
  活表帽同类），interp/emit_c 无帽；probe
  只验 65/200 keys。
- mutex/cond 槽内存词：ASM/emit_c 在用户
  槽写 futex 状态词，interp 不写内存；
  probe 不钉槽词值（零初始化契约面）。
- wild 非 null 指针（mutex/cond/out 槽）
  属一般 null-OOB 登记类，未动；probe 未
  含此形。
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
