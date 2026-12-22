# DESIGN ruili-c tls flaky 归因（2026-12-23）

muse relay 83436 派单：「裁定：TQ1-TQ7按荐走A加E。
下一段同分支续：tls flaky归因设计加探针规格，推回读。
——muse」工作区 ~/workspace/ocaml-sci-panic-residual-design、
分支 ruili-c-panic-residual-design、基线
b9520707ccd0a796ea4ea2d4b88d96cd67304efc（corpus timeout
收口设计头，开工现读核对 HEAD/分支一致、工作树干净、
磁盘 113G 可用；已读该树 AGENTS.md）。本稿纯静态设计：
只读既有 RESULT/DESIGN 与源码静态盘点，不改 lib/ 与
test/、不构建、不跑 suite、不运行探针、不推送、不发
relay、不改水位；挂起树（residual21/24/25、cap-loud5、
corpus-timeout、tls-flaky 旧树、guard-registry、
emitc-guard-cc 等）未动，残项11/inventory166/169/
resweep99/ococ hello/SAB 未碰。行号/读数均为盘上现读
或既有文档登记值，本段无新实测。

## 结论先行（推荐）

tls flaky 不是「tls 面普遍不稳」，而是**单个 suite pin**
`tls server asm 1302 mtls openssl` 的间歇响亮失败：
同函数四跑（1302 asm 非 mtls / 1302 asm mtls /
1303 interp / 1303 asm，test/test_sci.ml:16416-16420）
中只有 mtls 一跑反复被点名，interp 与 emit_c 面无同类
失败名登记。静态面最能解释间歇性的不是密码学正确性，
而是测试形时序链：探端口后关闭再重绑的 TOCTOU 窗口
（test:16285-16290）、固定 sleep 代替就绪同步
（test:16330/16339/16342/16393）、单次连接无重试、
且失败形 `server out=[err] client failed` 把
listen/accept/握手/读写各 chk 失败压成同一个 err，
无从区分。mtls 独有增量（require_client_cert +
客户端证书 + 多一轮握手飞行）使这一跑的时序窗口
最长、最先翻红，与「只有它翻」相容，但不能排除
ASM 侧客户端证书验证路径存在时序敏感读（部分
record 处理）——静态证据不足以定罪或洗清，须探针
（PROBE-SPEC P-F1..P-F6）。

推荐收口序 **A → B，C 凭探针证据触发**，与 TQ 裁定
A+E（登记成因类 + sweep 口径细化，83436）同向：

1. **A 登记 + retry-once 双计数**：该名入 suite flaky
   登记名集（残项16 已登记五名，本稿补成因类与形），
   判读口径 retry-once 且首跑/重试双计数单列，不吞
   读数；名单外新 tls 失败名默认未解释。
2. **B 测试形加固**（test-only）：就绪轮询代固定
   sleep、端口分配重试、driver 连接重试、失败时
   捕获 s_client stderr 与 server 分段 chk 码入报告。
   改动面限 test/test_sci.ml 该函数族，不动 lib 语义。
3. **C 代码竞态修复**：仅当探针证明显形为握手
   部分读/验证路径竞态时另段实施；静态阶段不预修。

## 已知读数链（盘上 RESULT 原文核对）

失败名恒为一：`tls server asm 1302 mtls openssl`。
本段现读 grep：该全名在 RESULT-*.md 中出现 118 处、
分布 104 份文件（残项16 登记时为 97 处提及、37 处
为唯一失败名，RESULT 残项16 flaky 名集表）；各段
简写「tls mtls flaky / tls flaky」经核对均指此名，
未见 interp 或 emit_c 端 tls 失败名。代表性读数链：

| 时点 | 读数 | 形 |
|---|---|---|
| atomic 段（2026-12-17） | 基线 469/1 | tls mtls 预存 flaky（RESULT atomic :14） |
| core-a 段 | FAIL 同名 | fail-before 轮通过（RESULT core-a :65） |
| resweep97 | 974/1 | 唯一失败同名（RESULT resweep97 :88） |
| 残项10 | 1287/1 | 唯一失败同名，基线同名失败（RESULT 残项10 :80-81） |
| 残项12 | 本跑通过 | 基线同名失败、本跑绿（RESULT 残项12 :131） |
| 残项16 | 1338/1 → 1339/0 | 同基线同二进制两跑一红一绿，失败形 server out=[err] client failed（RESULT 残项16 suite 两跑节） |
| 残项18 | 1369/0 与 fresh 1368/1 | 实施前基线 1343/1 同名 FAIL、final2 ok、fresh 复跑同名 FAIL（RESULT 残项18 读数节） |
| 残项22 | 1403/1 | 两跑全量同名失败，server out=[err]（RESULT 残项22 suite 节） |
| 残项23 | 1428/0 | 基线唯一失败同名本跑通过，不冒认修复（RESULT 残项23 suite 节） |

三端分布：asm 端独占全部点名失败；interp 端同族
（1303 interp、tls mtls interp、tls server interp）
无 flaky 点名；emit_c 端无 tls server openssl 形
pin（test 内 tls openssl 驱动只挂 asm/interp 两路，
test:16239-16420），故 emit_c 面是「无观测」而非
「已证绿」。同名跨月（2026-12-17 至 12-23）、跨
suite 规模（469→1428）持续间歇，失败率量级为
「数跑一红」；残项22 两跑连红提示失败率随环境
状态（负载/残留）浮动，非恒定小概率独立事件——
该段中途有 /tmp 满中断（RESULT 残项22 suite 节），
环境形权重因此上调。

## 语料侧关系

corpus timeout 设计段（DESIGN corpus-timeout
20261223，基线 a6ac2e5）基集 10 + flaky 边缘 3
（29755ec96b repeat count、2f386f544b def
arithmetic、9127ab8fd9 rsaoaep_src）中**无 tls 例**；
server 三例（561a74df1f/aa9be8cd9b/ca81c6fbd7）
为 ssh server 弱桩 accept 等待，非 tls。语料 sweep
比对 interp vs emit_c 双端，tls flaky 是 asm 二进制
对外部 openssl s_client 的 suite 面观测，两者
观测面不同、根因面不重合；唯一共享因子是机器
负载（残项18 timeout flaky 2 例与 tls 同期显形，
RESULT 残项18 :120-127 登记为负载形）。故 tls
收口不并入 corpus timeout 名单，只共享 TQ 的
登记+retry-once 双计数口径纪律；corpus 设计稿
亦明记两面不并表（其「与既有裁定的衔接」节）。

## 源码静态时序面（逐点）

测试函数 test_tls_server_suite_run
（test/test_sci.ml:16239 起），四跑共用同一形，
mtls 跑多三处增量。时序敏感点：

1. **端口探后关再绑（TOCTOU）** test:16285-16290：
   bind loopback:0 取端口后立即 close，端口号写进
   源码模板，server 真正 listen 在编译 asm + as/ld
   之后（test:16368-16389），窗口秒级。窗口内端口
   被他进程占用则 listen 失败 → server chk 失败
   → err。能解释间歇失败；但四跑同形，单独不能
   解释「只有 mtls 翻」，须与点 5 叠加（mtls 跑
   排第二、前一跑刚释放同类端口与连接，TIME_WAIT/
   残留连接概率更高——此为推测，探针 P-F4 验证）。
2. **固定 sleep 代就绪同步**：asm 路 server 起后
   Unix.sleepf 0.5（test:16393）再起 driver，driver
   内 sleep 1.0 后才 s_client connect（test:16330），
   合计约 1.5s 给 server 完成启动+ctx 建+listen；
   无就绪探活、无连接重试。负载下 server 未就绪
   即 connect refused，s_client 立即失败。能解释
   间歇性与负载相关性；同样四跑同形。
3. **driver 定时写/关** test:16339-16342：connect
   后 sleep 2.0 写 hello-srv、再 sleep 2.0 关 stdin。
   握手若超 2s，写发生在握手完成前（s_client
   stdin 缓冲行为依赖 openssl 版本），关 stdin
   可能在回显前触发 close_notify 竞态。mtls 多一轮
   CertificateRequest/客户端证书飞行，握手时长
   分布右移，此点对 mtls 的解释力强于非 mtls。
4. **无超时 waitpid** test:16398-16399：先等 client
   再等 server，均无超时。若 client 早失败而
   server 阻塞 accept，suite 应挂死而非 FAIL；
   历次观测均为 err 后正常收尾，说明失败时
   server 自行以 chk 失败退出——即失败发生在
   server 已越过 listen、进入 accept/握手/读写
   某 chk，或 listen 本身失败。纯「client 连不上、
   server 干等」形与观测不符，此点反证点 2 的
   最简形（除非 accept 带内部超时，静态未见）。
5. **mtls 独有增量**：require_client_cert 注入
   （test:16310-16320 区）、client -cert/-key
   （test:16352）、chk 期望改写。ASM 侧客户端
   证书验证路径仅此跑覆盖（interp mtls 由
   test_tls_mtls test:16786 另覆盖且无 flaky 点名）。
   若该路径对部分 record/分片到达敏感，失败将
   只出现在这一跑——与观测最贴合，但静态读
   lib/tls_server.ml accept 路径（accept_fd
   test 对应 lib:3626-3652，recv_exact 阻塞
   Unix.read 循环、无超时、无重试）未见明显
   部分读缺陷；ASM 运行时对应实现不在本稿静态
   精读范围，登记为未证。
6. **外部进程依赖**：openssl req 生证书
   （test:16275）失败有独立报告文「openssl cert
   gen failed」（test:16281），历次失败文均为
   server out=[err]，故证书生成失败被排除；
   as/ld 失败文「as/ld failed」（test:16381）同理
   排除。s_client 本身 stderr 经 driver 透传到
   suite stdout、不入 report 细节（test:16345-16352
   区），失败归因信息在现有报告形下丢失——这是
   B 路线先补观测的理由。
7. **信号/证书有效期**：证书 -days 2 现生成现用，
   无过期面；无信号注入。两点不能解释间歇失败，
   排除。

## 归因分类（证据强度与反证）

- **测试形（时序/同步缺失）——强**：固定 sleep、
  单次连接、端口 TOCTOU 三点静态可证存在；
  一红一绿同二进制（残项16）、负载期连红
  （残项22）与之相容。反证：点 4 的 err 收尾形
  与最简 connect-refused 不符，须叠加 accept
  内部行为或握手期失败才闭合。
- **环境形（外部进程/端口/负载）——中**：openssl
  s_client 为外部进程、端口为共享资源、失败与
  长 suite（约 472s，残项22/23 登记）后段及
  /tmp 满等环境事件同期。反证：同环境下同族
  三跑与 ssh/pty/sse 等其他外部进程 pin 多数
  轮次绿，纯环境形不能解释单名独占。
- **代码竞态（ASM mtls 验证路径）——未证、不可
  排除**：单名独占与 mtls 独有路径贴合；但同
  路径在多数轮次绿、interp 对应路径无点名，
  且静态未见部分读缺陷。若为真竞态，失败率应
  随分片/时序注入可放大——探针 P-F3/P-F5 的
  证伪门即为此设。定罪前不修（C 路线触发条件）。

综合：**测试形为主、环境形放大、代码竞态未证**。
三类不互斥：mtls 握手更长（测试形窗口）× 负载
（环境）× 可能的路径敏感（代码）叠加出单名独占。

## 静默错值风险（单独节）

现有失败形全为响亮 FAIL：server out=[err] +
client failed，且通过条件三重（server out=ok、
s_client 输出含 Verification: OK 与 hello-srv
回显、ciphersuite 名在输出中，test:16345-16352
区 driver 判定），假绿须三者同时伪造，静态上
无此路径。真风险在收口手段本身：retry-once 若
只记重试结果，会把真竞态（若存在）的失败率
吞掉、把「间歇握手失败」洗成绿——故 A 路线
硬性双计数（首跑失败率单列、retry 结果单列），
且登记名形变（失败文变化、新 tls 名失败、
连红率上升）按新缺陷定性，不以 flaky 登记
解释（同 corpus timeout 的 thr_mt 守门纪律）。
B 路线加固后若失败率不降反升或形变，立即转
C 路线探针定性，不继续加重试掩盖。

## 收口路线选项

### A 登记 + retry-once 双计数（推荐先行）

- 改动面：登记文档 + suite 判读口径（报告形），
  lib/test 语义零改动；与 TQ A+E 同向，corpus
  flaky 边缘 retry 口径可共用计数形。
- 收益：读数解释闭环（唯一登记名、首跑失败率
  可见），新名/形变一眼可见。
- 风险：失败本身不消；retry 掩盖风险靠双计数
  与形变报警守门（上节）。

### B 测试形加固（推荐次行，test-only）

- 改动面：test/test_sci.ml 该函数族——就绪轮询
  （connect 探活或 listen 就绪信号）代固定 sleep、
  端口占用时换端口重试整跑、driver 连接重试
  有界次、失败捕获 s_client stderr + server
  分段 chk 标识入 report。lib 零改动。
- 收益：若归因为测试形，失败率应显著下降且
  残余失败可归因（观测补齐）；四跑同改，顺带
  降低同族未来翻红概率。
- 风险：改测试形可能掩盖真竞态——故 B 须在
  A 双计数在位后做，且 B 前后首跑失败率对照
  入 RESULT；加固后仍翻红即转 C 探针，不叠
  第二轮重试。

### C 代码竞态修复（探针触发，不预修）

- 改动面：ASM tls server accept/mtls 验证路径
  （及 interp 对应面若探针指向），语义面改动，
  须 fail-before 探针复现后实施。
- 触发条件：P-F3 分片注入或 P-F5 mtls A/B 显示
  失败与握手分片/验证路径相关、且 B 加固后
  仍翻红。无证据预修的风险是改对地方也无法
  证明（flaky 率变化不可归因），故不荐先行。

推荐序：A（登记口径）→ B（测试加固+观测）→
C（凭证据）。与 TQ 裁定衔接：TQ 的 A+E 已定
登记成因类与 sweep 口径细化方向，本稿 A 即其
suite 面对应形，E 的 retry-once 双计数在此
落为首跑/重试分列；不翻 TQ 规格。

## 待 muse 裁的问题（FQ，每问给荐）

- FQ1 收口序：A→B、C 凭探针触发（荐）/ 直接 B
  不登记 / 先 C 精读 ASM 验证路径。
- FQ2 retry 口径：retry-once + 首跑/重试双计数
  单列（荐）/ retry 后只记终局 / 不 retry 维持
  判失败看名字逐段解释。
- FQ3 B 加固范围：就绪轮询+端口重试+driver
  连接重试+失败观测捕获四件全做（荐）/ 只补
  观测捕获先跑一轮归因再加固 / 只改 sleep 时长。
- FQ4 探针先行与否：B 实施段内先跑 P-F1 基线
  失败率再加固对照（荐）/ B 直接实施以 suite
  多跑读数对照。
- FQ5 登记名集范围：仅此一名入 tls flaky 登记
  （荐，同残项16 五名集内细化）/ 同族四跑全
  登记预防。
- FQ6 C 触发门：B 后仍翻红或 P-F3/P-F5 阳性
  即另段定性（荐）/ B 后连绿 N 段即销登记
  （N 待定）。
