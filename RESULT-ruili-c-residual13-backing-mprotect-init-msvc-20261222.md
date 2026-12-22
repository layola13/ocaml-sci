# RESULT residual13 backing mprotect/导出 init/MSVC 构造器（2026-12-22）

裁定：残项表 #13 backing mprotect / 导出 init /
MSVC 构造器保登记，验证关闭（inventory62 残差
全表 #13，不推荐/待嵌入面裁，头注已明示，
20–60 行收益窄；源 residual-close-eval §2/§3
定价与 header-note 头注段）。muse relay 81488
派单：残项12 关账、残余 8，残项13 设计+执行。
探针设计先落盘 hidden_files/residual13/
PROBE-DESIGN-residual13-backing-mprotect-init-
msvc-20261222.md。基线残项12 头
7ba9de38bffd9d1b92ed6e0f92d45e19a6443c5e（分支
ruili-c-residual12，suite 1304/0，已推回读），
新建隔离 worktree ~/workspace/ocaml-sci-
residual13、分支 ruili-c-residual13 自该头续。
主树与远程 ruili-c 不动；本段不推送、不发
relay，完工回报父级核推。残项11/inventory166/
169、resweep99、ococ hello 维持不碰；未碰 SAB。

## 结论

三项未实施修复提案现形与登记逐字一致，无合法
程序静默错值，无实现改动（lib/ 零改）：backing
仍可写 BSS 无 mprotect、init 仍全 static 未
导出、MSVC 构造器仍缺席（_MSC_VER 仅 SA_ALLOCA
守卫）。待嵌入面裁部分只登记不定裁、不投入
实现。pin 缺口八处已补，suite +8。残项13
关账与否待 muse 入账，不自称残余已降（派单
口径残余 8）。

## 三面逐项核验（手工探针同源小程序三端）

探针在 worktree .tmp/probe13/（不提交）：big/
small（repeat:8192/16 of 'B'，extern memset
裸写首字节后 load 判 88）、checked/checked2
（大 repeat 首/中/末/尾 NUL load）、nomain
（无 @main，@get_byte load 大 repeat 首字节，
harness #include 生成 C 裸读 sa_const_BIG[0]）；
interp（main.exe run）、emit_c（build-c +
cc -std=c99 -O1）、asm（build-asm + as/ld）。

### 面1 backing 是否 mprotect

| 格 | interp | emit_c | asm | 判定 |
|---|---|---|---|---|
| 大形裸写后 load | b0=88 rc0 | b0=88 rc0（BSS 落盘） | segfault 139 | 登记分叉本体 |
| 小形裸写后 load | b0=88 rc0 | segfault 139（.rodata） | segfault 139 | 同评估表逐字 |
| checked load 首/中/末/尾NUL | 66/66/66/0 | 66/66/66/0 | ok rc0（checked2 形；printf 形 asm 为 exit99 stub） | 合法面三端一致 |

生成文核：大形 `static unsigned char
sa_const_BIG[8193];` + sa_const_fill memset
一次填充，生成文 mprotect 出现 0 次、无
VirtualProtect；小形 `static const unsigned
char sa_const_BIG[] = { 66, … 0 };` 原样。
裸写为 referee 外未定义面（须手写 extern
memset 指向 const），头注已明示「backing is
writable, but a raw write is undefined」。
mprotect 定价（20–40 行 + VirtualProtect
分叉 + 页对齐浪费）不值，保登记成立。

### 面2 导出 init 形

生成文核：sa_const_fill / sa_const_filled /
sa_const_ctor / sa_reg_init 全 static，无非
static 导出 init 入口（grep `^(void|int)
sa_(const_fill|reg_init|const_ctor)` 零命中；
nm harness 本地符号 b/t，非导出）。三路触发：
GNU/Clang constructor（`#if defined(__GNUC__)
|| defined(__clang__)` 守卫内）、main wrapper、
sa_reg_init 首行，guard 防重填充。

| 无 main TU 裸读 | 实测 | 判定 |
|---|---|---|
| GNU 原样 | bare=66 call=66 bare2=66 | constructor 已填充 |
| 非 GNU 模拟（删 constructor 行） | bare=0 call=66 bare2=66 | 静默零值仅此面，checked 路径自愈 |

与评估逐字一致。有 main 时 wrapper 填充无
此面（checked/checked2 main 形三端 ok）。
导出 init（约 5 行 + 新符号面保留名/override
口径）待宿主嵌入面裁，不投入。

### 面3 MSVC 构造器形

生成文无 .CRT$XCU / section pragma 构造器形；
_MSC_VER 仅一处：SA_ALLOCA 守卫
（`# if defined(_MSC_VER)` include <malloc.h>、
define SA_ALLOCA _alloca），与 gnu RESULT
登记「MSVC path guard-only、本机无 MSVC
未测」一致。本机无 MSVC，不冒认 MSVC 编译/
运行结果；面2 非 GNU 模拟即本机可观测的
「无构造器」形。MSVC .CRT$XCU 构造器
（30–60 行未验）待嵌入面裁，不投入。

### 附带核

- 头注六短语既有 pin emit_c const backing
  header note 本跑 ok，基线对照成立。
- asm 大 repeat checked load ok（上表）；
  asm 裸写两形 segfault 与登记一致，无
  登记滞后。

## Pin 覆盖核与补钉（test/test_sci.ml，+230 行，suite +8）

既有覆盖：emit_c const backing header note
（六短语）、emit_c repeat large fill + repeat_
large 运行例；裸写三端分叉、无 main GNU/非
GNU 裸读、init static/无 mprotect/无 CRT$XCU
文本形此前零 pin。

新增（残项12 pin 后）：

- emit_c backing_raw_write_big：大形裸写落盘
  b0=88。emit_c backing_raw_write_small：小形
  裸写 segfault（shell 139）。
- interp backing raw write：大/小两形裸写均
  88。
- emit_c backing init shape：BSS 声明/static
  fill/memset 行/constructor 守卫/static
  sa_reg_init/SA_ALLOCA _alloca/头注两短语/
  小形 const 原样，且无 mprotect/VirtualProtect/
  CRT$XCU/非 static init 三名。
- emit_c nomain backing gnu / nognu：harness
  #include 生成 C（nognu 删 constructor 行）
  裸读两形逐字。
- asm backing raw write crash：大/小两形均
  139。asm backing checked：checked load ok。

首跑三 pin 红为 pin 预期误（崩溃码经 shell 为
139 非 -1、SA_ALLOCA define 行内空格），手工
探针实测先行已证现形，修正预期后重跑；非
实现问题，lib/ 未动。

## Suite

全量 ./_build/default/test/test_sci.exe（dune build
全量先行，TMPDIR 指 worktree .tmp，日志
.tmp/suite13b.log）：1312 passed; 0 failed;
0 skipped。基线 1304/0；总数 1304 -> 1312 恰
新 pin 八名（emit_c backing_raw_write_big/
small、interp backing raw write、emit_c backing
init shape、emit_c nomain backing gnu/nognu、
asm backing raw write crash、asm backing
checked）全 ok，失败名集为空集，无新增失败。
首跑 .tmp/suite13.log 1308/4：三名为上述 pin
预期误，第四名 tls server asm 1302 mtls
openssl 预存 flaky，本跑通过。

## 提交

- checkpoint(unproven) f68ced2：test/test_sci.ml
  pin 八处。checkpoint(unproven) d7247d3：
  pin 预期修正三处。
- 本 RESULT 收尾提交（见 git log 头）。
- bundle 更新 ~/workspace/ocaml-sci-residual13.bundle
  （prerequisite 残项12 头 7ba9de38）。
- 未推送（父级核推）；未发 relay；未更新水位。
- 工作树干净（.tmp/ 探针目录除外，不提交；
  探针 .sa/.c/.bin 与 suite 日志均在
  .tmp/probe13、.tmp/suite13*.log）。
