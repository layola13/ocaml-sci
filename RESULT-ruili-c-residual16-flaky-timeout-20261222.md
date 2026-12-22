# RESULT residual16 pty/tls/ssh/sse flaky、timeout 9（2026-12-22）

裁定：残项表 #16（inventory62 残差全表第 57 行，
「pty/tls/ssh/sse flaky、timeout 9（resweep98 形，含
cpu_ns_src/asm_mirror_src 结构性 2）」，状态
「时序/网络/语料形」，出路「非 emit_c 缺陷，判失败
看名字」）验证关闭，**附一处确定性发现停报**（下
thr_mt）。muse relay 81736 派单：残项15 关账、残余
5，下一项残项16。基线残项15 头
83cf36b93ebf54b2150e5d5580de36510300a07f（suite
1339/0，隔离分支 ruili-c-residual15 已推回读），
隔离 worktree ~/workspace/ocaml-sci-residual16、
分支 ruili-c-residual16 自该头续，工作树干净。
主树与远程 ruili-c 不动；本段不推送、不发 relay、
不更新水位，完工回报父级核推。残项11（held）/
inventory166/169、resweep99 收尾、ococ hello 维持
不碰；未碰 SAB。lib/ 与 test/ 零改动（纯核验登记，
无 pin 缺口需补：五 flaky 名与 pty_src 均已有 suite/
语料登记形）。残项16 关账与否、残余 5→4 待 muse
入账，不自称。

## 结论

登记 flaky 名集逐名成立：本段全量 suite 两跑
1338/1（唯一失败名登记内 tls mtls）与 1339/0，
同名一红一绿，flaky 实证；其余登记名两跑全 ok，
与历史一红一绿记录合。语料现扫 478 例 timeout
11 与残项15 逐 hash 相同（旧 9 + thr 2），pty_src
本扫由 mismatch 翻 match（flaky 实证）。timeout
11 逐例分类全为时序/网络/语料形，无合法程序静默
错值。**唯一例外停报**：新增 thr 2 之一 thr_mt_src
在 emit_c 面不是 flaky 而是确定性挂死（10/10
timeout，interp/asm 正常），根因已定位为 emit_c
pthread_spawn 同步执行登记分叉与真 futex mutex
的交互；按派单口径不自行修语义，证据如下，请
muse 裁定是登记分叉随本项关闭、还是另立残项做
emit_c 真线程 spawn。

## 登记 flaky 名集（现读列全）

证据来源：grep RESULT-*.md 的 flaky 记录（380 份
含 flaky 字样）+ test/test_sci.ml 测试名。suite 面
登记名五：

| 名 | 历史登记 | 本段两跑 |
|---|---|---|
| `tls server asm 1302 mtls openssl` | 97 处提及，37 处为唯一失败名 | 跑一 FAIL、跑二 ok |
| `ssh server openssh pubkey interop` | 多段唯一失败（残项14 基线 1333/1 即此名，残项15 跑 ok） | ok / ok |
| `emit_c core_http_client_sse` | sse flaky，多段唯一失败 | ok / ok |
| `asm e2e pty` | pty 时序 flaky，多段唯一失败 | ok / ok |
| `emit_c core_pty` | core_pty flaky（inventory10 等） | ok / ok |

语料面登记名一：pty_src（hash 6178197065），
resweep98 起 mismatch 43 = 42 loud + 1 pty flaky，
手工双端 3/3 ok 为既有登记形。

## Suite 两跑（判失败看名字）

构建：OCaml 5.3.0/dune 3.25.0（~/workspace/tools/
ocaml/env.sh），TMPDIR 指 worktree .tmp，dune build
rc0。全量 ./_build/default/test/test_sci.exe 两跑
（各约 7m16s，日志 .tmp/suite16a.log /
suite16b.log，不提交）：

- 跑一：**1338 passed; 1 failed; 0 skipped**，rc1，
  唯一 FAIL `tls server asm 1302 mtls openssl`
  （server out=[err] client failed）——登记名集内，
  无新失败名。总数 1339 与基线一致。
- 跑二：**1339 passed; 0 failed; 0 skipped**，rc0，
  无失败名；跑一失败的 tls mtls 本跑 ok。

同基线、同二进制、仅时序不同即一红一绿，tls mtls
flaky 实证；其余四登记名两跑全 ok，与其历史
「某段唯一失败、复跑 ok」记录合成为一红一绿分布，
非确定性失败。失败形为 server/client 时序
（openssl mtls 握手），非静默错值（响亮 FAIL）。

## 语料现扫（resweep 口径）

扫法同 resweep98/残项15：sweep.py 抽 test_sci.ml
内嵌 @main/@ffi_wrapper main 程序 + examples/ 3 例，
interp sa run 对 sa build-c + cc -std=c99 -O1 -lm，
exit/stdout 逐字比对，5s 超时，4 线程；脚本仅
ROOT/WORK 改指本 worktree（.tmp/sweep16.py，
不提交），逻辑未改。语料 474 -> 478（残项15 五
pin 中四程序入集：loud_cap_src 与 interp loud
fragment arms 三形，均为 mismatch loud 形）。

| 类 | 残项15 (474) | 现 (478) | 说明 |
|---|---|---|---|
| match | 259 | 260 | pty_src mismatch->match |
| mismatch | 101 | 104 | +4 入集 loud pin，-1 pty 翻绿 |
| timeout | 11 | 11 | 逐 hash 相同，零增减 |
| emit_reject | 71 | 71 | 未变 |
| match_stub/stub_surface | 20/12 | 20/12 | 未变 |
| cc_fail/buildc_fail | 0/0 | 0/0 | 未变 |

pty_src 6178197065 本扫 interp/C 双端 rc0 stdout
ok（match），上扫 C rc1 err（mismatch）——同程序
跨扫翻转，flaky 实证。手工复跑双端各 5/5 exit 0、
stdout ok 逐字一致。

## timeout 11 逐例分类

旧 9（resweep98 形）+ 新增 thr 2（残项15 登记），
本扫逐 hash 与残项15 相同。放宽超时手工复跑
（.tmp/sweep16 产物，单例上限 60s）：

| hash | 名 | 分类 | 实测 |
|---|---|---|---|
| 45cf214bd6 | httpfetch_src | 网络/慢 | 双端各 31.0s rc0 ok（闭口 127.0.0.1:9 重试退避），超 5s 扫帽 |
| b379df7654 | httpasync_src | 网络/慢 | 双端各 31.0s rc0 ok，同上 |
| e4bc24474d | rsakeygen_src | 慢（密码学） | interp 5.8s / C 7.1s rc0 ok，超扫帽 |
| 561a74df1f | server_src | 语料形（stub） | ssh server 弱桩诊断后 accept 等待，双端 6s 仍 timeout |
| aa9be8cd9b | server_src | 语料形（stub） | 同上 |
| ca81c6fbd7 | server_src | 语料形（stub） | 同上 |
| 856b063763 | m | 语料形（构造） | 3 行 `jmp L_E` 无限自跳，双端构造性不终止 |
| acfa451075 | cpu_ns_src | 结构性 2 之一 | interp 9.6s rc0 / C 0.04s rc0，stdout 逐字同（2000 万循环解释器慢） |
| ad9bab9cfa | asm_mirror_src | 结构性 2 之二 | interp 9.6s rc0 / C 0.01s rc0，同上 |
| b035b476ae | thr_sig_src | 语料形（信号） | 见下 |
| 0c5c771cc3 | thr_mt_src | **确定性挂死，停报** | 见下 |

网络/慢 7 = httpfetch/httpasync/rsakeygen/server
三例/m，与 resweep98 登记「网络/慢 7 + 结构性 2」
逐例对上；放宽后五例（http 两例、rsakeygen、
cpu_ns、asm_mirror）双端 rc0 且 stdout 一致，
证明是扫帽 5s 形而非挂死或错值。

thr_sig_src：程序写就绪字节 R 后轮询
sa_signal_pending 等外部 SIGUSR1（bit 1024），
2 亿次上限返 8。sweep 无信号发送者：C 1.7s 返
8（R 已写），interp signal_pending 恒 0 登记分叉
（残项5 RESULT 明示 interp 不建模异步信号）+
解释器轮询慢，60s 仍 timeout。带 harness 外杀
SIGUSR1 的 asm+c 双面已有 suite pin
`thr signal drain asm+c` ok（本段两跑均 ok）。
语料形，非缺陷。

## 停报：thr_mt_src emit_c 面确定性挂死

thr_mt_src 是残项5 的 asm 面 pin 程序（suite
`asm thr cond wake mt`，本段两跑 ok）：主线程持
mutex、spawn worker、cond_wait(-1)；worker 取
mutex、broadcast、写 42、放 mutex。sweep 抽入
语料后以 interp 对 emit_c 比对：

- interp：3/3 0.02s rc0 ok。
- emit_c 编译产物：**10/10 3s timeout**，无输出；
  生成 C 中 m/c 两槽 memset 清零后仍 5/5 timeout
  （排除 stack_alloc 未初始化假设，探针
  .tmp/probe16/，不提交）。
- 根因现读：emit_c 的 pthread_spawn
  （sa_cx_tk_pthread_spawn，lib/emit_c.ml 生成）
  是**同步内联执行** entry 后存结果返句柄——task
  段 RESULT（2026-12-18）明文登记「pthread_spawn：
  同步跑 entry」；sa_pthread_join 恒返 0。worker
  在主线程内同步运行时主线程正持 mutex，worker
  的 sa_thr_mutex_lock（真 futex 实现，残项5 后
  emit_c/asm 同形）在同一线程上自死锁，cond_wait
  永不被唤醒。interp 面 mutex 为模型实现不阻塞，
  asm 面 pthread_spawn 为真 clone，故两面正常。

定性：非 flaky、非静默错值（响亮挂死，sweep 记
timeout）；是登记分叉（同步 spawn）在「持锁
spawn + cond_wait」合法程序形上的确定性后果，
此前无 pin 覆盖 emit_c 面此形（suite 只 pin asm
面）。修法方向（未实施，待裁）：emit_c
pthread_spawn 改真 pthread_create + join 真等待，
或对此形响亮拒绝；前者动 task 族既有同步语义
pin（core_task_thread 等），需 muse 裁定范围。
本段按派单口径停报不修，lib/ 零改动。

## 提交

- 本 RESULT 单提交收尾（见 git log 头）；无代码/
  pin 改动，无 checkpoint 需求（核验段，产物全在
  .tmp 不提交）。
- bundle 由父级做。未推送；未发 relay；未更新水位。
- 工作树干净（.tmp/ 扫目录、suite 日志与探针除
  外不提交；suite 残留 17 件已删）。
