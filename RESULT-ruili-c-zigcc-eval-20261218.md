# RESULT ruili-c emit_c zig cc 出货路评估（muse 62114）2026-12-18

基线：ruili-c 头 f6436445079c7ba82be9e4eabda651f7646468ec（已推送远程），
全量基线 672 passed; 0 failed。本段只读对拍，未改 emit_c/emit_asm/解释器语义。
muse 62114 原文：「另用户问 OCaml to C to zig：评估 emit_c 产物 zig cc 出货路对拍 asm。」

## 1. zig 可用性：本机缺失（登记，未安装）

- `which zig` 无；`~/workspace/tools/` 只有 ocaml；/usr/lib/zig、/snap/bin、
  ~/.local/bin 均无；apt-cache 无 zig 候选输出。按任务口径登记缺失，不擅自安装大件。
- 代理口径：zig cc 的 C 前端是 clang，链接器 lld，自带各目标 libc 头与 sysroot。
  本机 clang 23.1.8（Ubuntu，x86_64-pc-linux-gnu）+ 主机 glibc 头作代理实测；
  凡涉及 zig 自带 libc/musl/交叉 sysroot 的结论均为未验证，见 §5。

## 2. 对拍口径

- 程序集：resweep3 同源 sweep 语料中 class=match 的 90 例（.sa 原样复用，
  ~/workspace/ocaml-sci-tmp/sweep/），脚本与原始读数在
  ~/workspace/ocaml-sci-tmp/zigcc-eval/{eval.py,results.jsonl}。
- 四路：解释器 `main.exe run`（裁判）；build-c + clang -std=c99 -O2 -lm -ldl；
  build-c + cc(gcc 13.3) 同旗；build-asm + as/ld（asm 现行出货路）。
  比对退出码 + stdout，单例超时 6s。

## 3. 读数

| 路 | 与解释器一致 | 构建失败 | 分叉 |
|---|---|---|---|
| C + clang（zig cc 代理） | 89/90 | 0 | 1（bcrypt_src 解释器 6s 超时，三条原生路均 ok，非分叉） |
| C + gcc | 89/90 | 0 | 同上 |
| asm + as/ld | 86/90 | 0 | 4（bcrypt 超时同上 + 真分叉 3） |

asm 真分叉 3 例，C 路均与解释器一致：
- `sdiv by zero panics 100`：解释器/C 退出 228，asm SIGFPE（-8）。
- `pty_src`：解释器/C ok，asm err 退出 1。
- `atomic_minmax_src`：解释器/C ok，asm 退出 1 无输出。
属既有 emit_asm 分叉登记类，本段在语料上量化为 3/90。

体积/耗时中位数（90 例）：
- 产物源：C 46,779 B，asm 58,954 B（最大 C 338,223 / asm 905,304）。
- 二进制：clang 16,940 B，gcc 16,992 B，asm 27,256 B。
- 编译耗时：clang 1.39s，gcc 1.21s，as/ld 0.098s（最大 clang 12.6s）。
  C 路编译慢一个数量级，是出货路的主要成本项；运行期未测（语料为正确性探针）。

## 4. 出货维度实测（clang 代理）

- 静态链接：clang -static 可出静态 glibc 二进制，样本 793,864 B
  （同例动态约 17 KB）。zig cc 的 musl 静态通常显著更小，未验证。
- 交叉编译：clang --target=aarch64-linux-gnu 与 x86_64-windows-gnu 均因
  无目标 libc 头失败（bits/libc-header-start.h / stdlib.h not found）。
  这正是 zig cc 的核心价值（自带 libc/sysroot 一条命令交叉），本机无法验证。
- GNU 形：生成 C 用 __attribute__((weak/unused))、__builtin_alloca、
  __atomic_*（SA_WEAK/SA_CORE_LINK 守卫已含 __clang__ 分支）；clang 全量
  90/90 编译通过，弱符号 core 覆盖机制在 clang 下成立（构建+运行一致为证）。
- 链接依赖：C 路需 libc + -lm（sa_math）+ -ldl（mem/dl 段），asm 路零依赖
  自包含。zig cc 出货需把 -lm/-ldl 写进出货命令或生成头注释（现生成头
  未带链接注释，登记）。

## 5. 结论与建议

- 正确性：emit_c 产物经 clang（zig cc 前端）出货与解释器一致率高于 asm 路
  （89/90 对 86/90，差在 3 例既有 emit_asm 分叉）；换 zig cc 本身不引入
  新语义风险，前端同源。
- zig cc 相对本机 cc/clang 的增量价值在交叉目标 + musl 静态 + 单工具链，
  全部未验证：需 muse 裁定是否装 zig（约数十 MB）后补测
  -target x86_64-linux-musl / aarch64-linux-musl / x86_64-windows-gnu
  三目标编译运行对拍，再定出货路。
- 成本：C 路编译耗时中位数 1.4s/例（asm 0.1s），大程序最大 12.6s；
  二进制体积 C 路反而更小（中位 16.9 KB 对 27.3 KB，动态链接口径）。
- 登记未动：生成头缺 -lm/-ldl 链接注释；data 臂 over-read 通类；
  abort-vs-sentinel、AGENTS.md deferred、emit_asm 分叉、json 空 key；
  剩余 stub 仅已裁强符号/不镜像集。

## 6. 全量

只读段无代码改动。全量两轮：670 passed; 2 failed（失败名未捕获，tail 截断，登记）
→ 671 passed; 1 failed; 0 skipped，唯一失败名
`tls server asm 1302 mtls openssl`，预存 flaky，无新失败名。
基线口径 672/0 未在本段复现（flaky 波动），如实登记不冒领。
