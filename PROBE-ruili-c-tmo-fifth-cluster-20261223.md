# PROBE ruili-c 第五簇 KF-TMO-06/07/08 G2 + KF-TMO-14 例名（2026-12-23）

依据 muse relay 84911/85088 自选推进与第四簇
RESULT §4 排序第 5 项「KF-TMO-06/07/08 G2
server 三例源码差异 + TMO-14 例名未登记：纯证据
定位可自选小段闭合 gaps（无规格面）」。基线
772a2bcb700d4754800ba03b79e8eb02e542dda7，分支
ruili-c-panic-residual-design。lib 零改优先、方向
不翻、静默 0 为闸；未用 --run-file，ASM 面一律
native build-asm→as→ld 完整对拍。

## 方法

冻结语料 .tmp/corpus478/corpus.json（475 例，
982275 字节，md5 41a2200a1f1a43a4c86ab19973bdd8d9，
与 478 RESULT 锚同）按 hash 抽 5 例：server_src
全 4 例（登记 timeout 三例 + 未登记第四例
d5811000a8 对照）+ KF-TMO-14 9167d8f1f9。
每例 md5(text) 前 10 位与登记 key 逐字核。
三端：interp run / build-c+cc(-std=c99 -O1 -lm)
运行 / build-asm+as+ld native 运行，单端 2s
上限超时杀（478 口径 5s，本探针 2s 只判形不判
量）；stderr 落文件后只记字节/行数/首 14 行
extern 序/distinct 序，刷屏原文不入仓。
consumer 判定：timeout 例以首 14 行原文重构
stderr 前缀入形（登记 canon_prefix 为首 3–6 行，
重构文含之逐字）；双端终止 match/match_stub 例
不判定（同 corpus_runner 口径）。
证据 known-fork-registry-tmo5-evidence-20261223.jsonl
before 5 行。探针脚本 .tmp/tmo5/probe.py（scratch）。

## 静态差异（G2 定位）

语料 name=server_src 共 4 例，hash 为唯一键
（G2 守门：同名新 hash 不继承登记，harness
N-B2 已锁）。三登记例差异逐名：

| 条目 | hash/idx | 字节/行 | const | extern | 函数 | done cnt | 语义面 |
|---|---|---|---|---|---|---|---|
| KF-TMO-06 | 561a74df1f/196 | 5809/246 | HOST/HK/OK/ERR_MSG（4，无 OUT/ERR） | 11（含 supported、auth_deny，无 channel_*） | chk/serve_pw/serve_pk | 38 | 纯 auth：pw(kind1)+pk(kind2,secret 68B) 两次 accept，无 channel |
| KF-TMO-07 | aa9be8cd9b/192 | 6467/259 | HOST/HK/OUT/ERR/OK/ERR_MSG（6） | 17（auth 全 + channel_accept/exec/write/read/send_exit/close） | chk/serve(bind,mode) | 55 | auth+channel 全面：serve×2（mode 1/0），含 channel_read |
| KF-TMO-08 | ca81c6fbd7/199 | 3973/148 | HOST/HK/OUT/OK/ERR_MSG（5，无 ERR） | 14（无 supported、无 auth_deny、无 channel_read） | chk（main 内联单程） | 15 | 单程 auth+channel write/exit(0)，无 supported 探活 |
| 未登记#4 | d5811000a8/194 | 2553/103 | HOST/HK/BAD/OK/ERR_MSG（5） | 7 | chk | 14 | 坏 hostkey listen(chk 6)+accept(0)(chk 2) 错误路，终止形 |

四例均为 @ffi_wrapper main，listen 调用含字面
%d 占位（06/07/08 各 2 处 port/hostkey_len，
#4 三处两 listen），hash 按字面原文计。
KF-TMO-14：idx 28，语料 name 字面为 `?`
（475 例中 230 例 name=`?`，无专名可登记），
128 字节/8 行 cmpxchg 小例（alloc 8；
cmpxchg n+0,0,1 seq_cst acquire；return 0），
@main 形。登记 name「flaky边缘4」与
KF-TMO-11..13 同例，例名缺口实为语料无名、
hash 唯一键，至此定位闭合。

## 三端实测（2s 上限）

- 06/07/08：interp timeout（stdout/stderr 双空）、
  emit_c timeout（stdout 空，weak-stub 诊断刷屏
  539677/522540/556983 行、约 55–59MB/2s，计数
  随时长漂移不判量）；C 端首行序与登记
  canon_prefix 逐字合（06 supported→listen→
  accept→auth_accept→auth_deny→auth_next；
  07 supported→listen→accept→auth_accept→
  channel_exec→auth_next；08 listen→accept→
  auth_next→auth_accept…，登记前缀 3 行），
  consumer 判定三例均「归一-登记等价/timeout」
  silent_delta 0。ASM native 三例均 0.016s
  终止 rc235、stderr 一行
  `PANIC: code=107 allocation size out of range`
  （响亮、非 timeout、非静默；登记 shapes 无
  asm 面，478 口径 interp/emit_c，本段只记
  观测不翻登记）。
- #4 d5811000a8：interp/emit_c/ASM native 三端
  均 rc1、stdout `err\n`（C 端 weak-stub 文
  11 行），478 分类 match_stub——同名第四例
  不继承 timeout 登记，G2 守门实证。
- KF-TMO-14 9167d8f1f9：三端均 rc0 双空
  （interp 0.016s/emit_c 0.002s/ASM native
  0.001s），与 478 第二跑 match、单例复跑
  0.01–0.02s 同形；flaky 只在负载下 interp
  单端 5s 超时（第一跑），登记形不变。
- 静默 0（双端 rc0 stdout 分叉 0 例）。

## 处置计划（本段）

lib 零改；pin 锁 KF-TMO-14 原例三端 rc0 双空
（server 三例 timeout 形不可入 suite，静态
差异+前缀序以本 PROBE/证据/登记 gaps 锁，
形变由 478 全扫+consumer 判定报警）；登记表
KF-TMO-06/07/08 gaps G2 改已定位逐名差异+
ASM 观测注，KF-TMO-14 gaps 例名改已定位
（idx28 name=`?`、cmpxchg 原例、pin 名），
last_seen/ruling files 更新，change_log 33→34，
entries/candidates/tombstones 29/0/12 不变；
harness U6 锚同步。方向不翻：timeout 登记等价/
flaky 边缘地位不变。
