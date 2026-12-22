# RESULT ruili-c 残项22 实施段（2026-12-23）

muse relay 82713 裁定：「设计段入账头3ada00f。裁决：
P1b取B-lite，同码多文取interp规范文，101细节保interp
形，ASM无文登记残差，Panic_msg换行与interp一致；
懒发射取G2按helper chunk加依赖闭包保序，
need_registry重算，85名pin按名粒度，格式快速路径
在懒发射后。实施不进挂起树：在设计分支续作残项22，
序懒发射、格式快速路径、P1b，三checkpoint分开，
478语料mismatch预期9不变，suite名集对照随报，
推回读。——muse」
工作区 ~/workspace/ocaml-sci-residual21-design、分支
ruili-c-residual21-design，基线
3ada00fc91d5e7693b560e1271a013561fba5676（开工现读
核对 HEAD/分支一致、工作树干净）。未推送、未发
relay、未改水位；挂起树与残项11/inventory166/169/
resweep99/ococ hello/SAB 未碰；主树与远程 ruili-c
未改。中间产物只在 .tmp/r22/（不提交）。

## 提交链

| 序 | 提交 | 内容 |
|---|---|---|
| 22-1 | 15eb42d checkpoint(unproven) | 守卫懒发射 G2 |
| 22-2 | 6b3f4cd checkpoint(unproven) | feof/snprintf 快速路径 |
| 22-3 | 23ad78e checkpoint(unproven) | P1b B-lite panic stderr |
| 修 | b275acc checkpoint(unproven) | snprintf pin 形（fortify） |
| 收尾 | 本 RESULT 提交 | 读数与残差登记 |

## 22-1 守卫懒发射 G2

- 守卫块拆 44 chunk（base 含 loud/wild/extern 声明，
  41 helper，streams/ifaddrs 两状态表），原块顺序
  发射子集（原顺序即依赖序）；依赖表由 chunk 文本
  引用扫描导出并落码（r22_guard_chunks），registry
  标记同法（cap/cap_in/fread/bad_ptr/ioctl/
  line_slots/poll/dest/snprintf_buf 带 registry 依赖，
  比设计稿静态清单多 bad_ptr/ioctl/line_slots/poll，
  以文本扫描为准）。
- 引用收集以实际 extern 调用点为准（has_body 分流
  与调用点发射同口径），extern 名 -> 直接 chunk
  映射 r22_guard_direct 覆盖 81 名（85 名中
  sa_global_* 4 名保留声明粒度触发 store_out，
  core 弱定义面）；post chunk 在结果丢弃时也入选
  （多一 chunk、永不缺）。need_registry 改由入选
  chunk 的 registry 依赖决定，不再因声明守卫名
  拉 registry。helper 文本与调用点语句逐字不变，
  语义与响亮形不变；依赖漏项后果为 cc 未定义符号
  响亮失败，非静默错值。
- pin 新增 6 名：85 名结构 pin（名表覆盖、chunk
  存在、依赖在先、registry 标记与文本一致）+
  emit-text 5 形（printf-only 无 sscanf/stream/
  registry、access+const 无 registry、send 保
  cap+registry、feof 只留 stream 子集、sa_global
  声明保 store_out）。85 名逐名 emit+cc 语法核
  （真实签名、.tmp 脚本）：85/85 通过，单名程序
  C 总量 7,147,130 -> 4,189,920 B（-41.4%）。
- 单例：printf-only C 81,276 -> 10,310 B；
  access-only 81,359 -> 6,631 B（无 registry）；
  send 81,382 -> 47,163 B（cap+registry 保留）。

## 22-2 格式快速路径（feof/snprintf）

- feof/stream 守卫：closed 墓碑表为空时免全局锁
  快路（acquire 读 closed_n，set_add/set_del 改
  release 存 n 配对；同流并发 fclose 竞态本为 libc
  use-after-close UB，他流 fclose 不使本流变坏）；
  守卫函数 inline。墓碑存在走原慢路，closed 流
  仍响亮（pin 锁）。
- snprintf/sprintf 守卫：界结果已定时跳过 vsnprintf
  测长（snprintf cap>0 且注册余界 >= cap、或未知
  外来 buf 余界 <0；sprintf 未知 buf）；null/wild/
  derived buf 保持原测长优先序，len<0 静默形不变。
  线程本地 memo 命中（代际戳、同 mem 快路谓词）
  免锁证余界。printf_fmt 扫描去 strchr 改直接比较
  （同字符集）。
- 微基准（残项19 bench 形、cc -O2、9 轮中位、
  同机对拍基线头）：feof 5M 次 0.0759s -> 0.0132s
  （残项19 守卫关 0.0097s、开 0.0748s 7.71x；
  现约 1.36x 守卫关、每调用增量约 +0.7ns，原
  +13.0ns）；snprintf 1M 次 0.0878s -> 0.0463s
  （守卫关 0.0345s、原 2.51x +52.1ns/调用；现约
  1.34x、约 +11.8ns/调用）。sscanf/write/access
  噪声内不变。双端输出逐字相同先行校验。
- pin 新增 5 名：feof 活流快路、feof 已关响亮、
  snprintf 界形（恰 cap/超余界长响亮/null 响亮/
  cap0 null 返 would-be 长；cap 超余界但长合形
  过守卫后被 glibc fortify 中止、不入 pin 登记）。

## 22-3 P1b B-lite

- sa_panic 内置 code->规范 msg 表（100/101/105/
  107/109/1215/1216/134/1402/1704/9001，未知码
  "panic"），输出 `PANIC: code=<n> <msg>\n` 与
  interp 同形；用户 Panic/Panic_msg/assert_eq 分流
  sa_panic_user（"panic"/用户文/"assert_eq"），
  用户码撞内部码不取表文；Panic_msg 序改 interp
  形（码、文、恒补一换行，文带尾换行则双换行）。
  码按有符号打印（负码与 interp 同形）。
- 同码多文取 interp 首列规范文：107 allocation
  size out of range、1215 growvec push exceeds
  reservation、1216 growvec reservation overflow、
  1402 sa_unicode_normalize: invalid form code。
  残差登记：第二文（107 malloc size negative、
  1215 extend、1216 extend overflow、1402 invalid
  UTF-8 input）与 interp 仍分叉；101 无 block 细节
  （语料 0f8cea4ae4 一例 stderr 仅差细节段）；
  ASM panic 无文登记残差未实施；libc abort 名
  直连信号无文随信号形登记（d49c0efa46）；
  interp 独有 102/108 C 端无形登记。
- pin 新增 6 名双端 stderr 逐字节对照（105 null、
  100 div0、用户 panic(105)、panic_msg、panic_msg
  尾换行、assert_eq 777），rc 与 stderr 双端全等。

## suite

全量（b275acc 头，dune build 后 test_sci.exe，
约 472s）：**1403 passed / 1 failed / 0 skipped**。
名集对残项20 基线 1387 名 diff：**+17 / -0**
（懒发射 6 + 快速路径 5 + P1b 6，全 ok）。
唯一失败 tls server asm 1302 mtls openssl
（server out=[err] client failed），两跑全量同名
失败；本项只改 emit_c 与 test 新增 pin，ASM/tls
面未动，登记为 tls flaky/环境形，不冒认通过。
中途一跑 /tmp 满（suite 残留）中断，清残留重跑
得上读数；首跑另有 r22 snprintf pin 形失败
（fortify 中止，pin 已修、单例双端复核同值）。

## 语料复扫与 perf 对拍

478 例（r18/r20 sweep 口径，interp run 对 build-c
+ cc，exit/stdout 逐字，5s 超时）：**mismatch 9
不变**，match 318、emit_reject 115、match_stub 18、
stub_surface 7、timeout 11、cc_fail/buildc_fail 0。
9 例逐名与残项20 同（abort 登记 d49c0efa46、cap
响亮形 5、L5 DIR held 3），静默错值 0。
stderr 入比对附带计数（match+mismatch 内 19 例
stderr 不同）：cap 响亮 5、DIR held 3、abort 1、
101 细节 1、interp expected pointer 9（rc/stdout
同、既有形，非 P1b 面）。

体积/cc（残项19 perf 方法，同机同语料，基线头
对新头，363 可编译集）：

| 口径 | 基线 | 残项22 | 差 |
|---|---|---|---|
| 生成 C 总量 | 39,913,752 B | 30,514,481 B | -23.5% |
| 生成 C（受影响 240 例） | 26,551,551 B | 17,033,674 B | -35.8%，均 -39,658 B/例 |
| emit 墙钟中位（5 轮） | 6.847s | 6.819s | 噪声内 |
| cc 墙钟中位（3 轮 4 worker） | 51.095s | 52.597s | +2.9%，未证改善 |
| 产物文件（受影响 240 例） | 6,420,656 B | 6,638,960 B | +3.4% |

cc 复测一轮中位基线 53.146s / 新 53.749s
（+1.1%），轮次漂移 52.5-64.3s（共享 CPU），
cc 墙钟改善未证、不冒认；C 体积回落为实测。
未受影响 123 例 C 各 +964/981 B（sa_panic 码表
入每 TU）。产物增幅来自快路与码表实际链入，
非未用 helper（懒发射省 C 源与 cc 前端面，
产物不降、明记）。

## 工作树

除 .tmp/（探针/复扫/perf 脚本与原始读数，关键
读数已落本文件）外干净；suite 残留已清理。
待 watch 核推回读并汇报 muse。
