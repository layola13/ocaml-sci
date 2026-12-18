# RESULT ruili-c 装 zig 补测三目标（muse 62210）2026-12-18

基线：ruili-c 头 9903540e2f271f93ceb9a6ce35c0afdd71002f17（已推送远程，
全量基线 675 passed; 1 failed tls flaky）。本段只读对拍，未改
emit_c/emit_asm/解释器语义。muse 62210 原文：「zigcc评估入账82b3e35。
装zig补测三目标，data臂后。」承 RESULT-ruili-c-zigcc-eval-20261218.md §5
建议：装 zig 后补测 x86_64-linux-musl / aarch64-linux-musl /
x86_64-windows-gnu 三目标。

## 1. zig 安装

- 官方发行包 zig-x86_64-linux-0.17.1.tar.xz（57,411,036 B），
  sha256 3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a，
  与官方 https://ziglang.org/download/index.json 登记 shasum 一致后解包。
- 装 ~/workspace/tools/zig-0.17.1/（407 MB），不动系统；
  `zig version` = 0.17.1。解包 ownership 警告（uid 1000）无碍，文件齐。
- zig cache 指 ~/workspace/ocaml-sci-tmp/zig-cache（首次建 libc：
  musl 约 44s、aarch64 约 49s、windows mingw 约 76s，之后命中缓存）。

## 2. 对拍口径

- 程序集同评估段：sweep 语料 class=match 90 例，build-c 以当前头重生成。
  脚本与原始读数 ~/workspace/ocaml-sci-tmp/zigcc-eval/{eval2.py,results2.jsonl}。
- 四路 zig cc：musl（运行对拍解释器退出码+stdout）、aarch64-musl（仅编译，
  本机无 qemu）、windows-gnu（仅编译，无 wine）、windows+process.h（诊断绕法）。
  旗：-std=gnu99 -O2，linux 路 -lm -ldl，windows 路 -lm（无 libdl，-ldl 直接报错）。
- gnu99 而非评估段 c99：musl netdb.h 在 strict C99 下隐藏 gethostbyname
  原型，生成 C net 块编译失败（实测）；gnu99 下通过。出货命令须用 gnu99
  或补 feature-test 宏，登记。

## 3. 读数

| 目标 | 编译通过 | 二进制中位 | 编译耗时中位（8 并行） |
|---|---|---|---|
| x86_64-linux-musl | 87/90 | 1,324,976 B（未 strip，含 debug） | 1.52s |
| aarch64-linux-musl | 87/90 | 1,386,144 B | 1.48s |
| x86_64-windows-gnu | 64/90 | 220,160 B | 1.00s |
| windows + -include process.h | 90/90 | 221,184 B | 1.56s |

- musl 运行对拍：85 例与解释器一致；bcrypt_src、rsasign_src 解释器 6s
  超时、musl 二进制 ok（非分叉，同评估段口径）；3 例编译失败（下）。
  静态链接实测：file 报 statically linked，strip 后中位 14,712 B
  （87 例，min 4,024 / max 192,408），样本 gate_src 7,128 B。
  对评估段 clang -static glibc 样本 793,864 B，musl 静态小两个数量级。
- aarch64：87/90 编出静态 aarch64 ELF，未运行验证（无 qemu），登记。
- windows：64/90 直接编出 PE32+；26 例失败同因：生成 C 用 _getpid()
  未 include process.h（emit_c.ml 三处 SA_CX_MP_PID/SA_CX_TK_PID 与
  multipart boundary 臂）。诊断加 -include process.h 后 90/90 编译链接
  通过，无需 ws2_32 等额外库。未运行验证（无 wine），登记。

## 4. 分叉/缺陷登记（未修，只读段）

- musl/aarch64 3 例编译失败同因：tui_src、pty_src、tui_pty_src。
  生成 C 自声明 `extern int ioctl(int, unsigned long, ...);`
  （emit_c.ml:35566，term/pty 块），与 musl sys/ioctl.h 的
  `int ioctl(int, int, ...)` 冲突；glibc 原型为 unsigned long 故此前未爆。
  修法候选：include sys/ioctl.h 用系统原型，或按 libc 分叉声明。待 muse 裁。
- windows _getpid 缺 process.h（上），修法候选：windows 块补 include。待裁。
- strict C99 下 musl 隐藏 gethostbyname（§2），出货旗 gnu99 或宏。待裁。
- 生成头缺 -lm/-ldl 链接注释（评估段登记未变）；windows 路 -ldl 不可用，
  出货命令须按目标分叉。

## 5. 结论与建议

- zig cc 三目标增量价值实测成立：一条命令 musl 静态（strip 中位 14.7 KB）、
  aarch64 交叉、windows PE，正确性 musl 路与解释器一致（85+2 超时口径，
  无真分叉），与评估段 clang 代理结论一致。
- 出货前置小修三项（ioctl 原型、process.h、gnu99/宏）均为生成 C 表面问题，
  不涉语义；建议 muse 裁定后一小段修齐，再定 zig cc 为 C 路出货命令。
- 成本：首次建目标 libc 44–76s 一次性，之后单例中位约 1.5s（8 并行口径）；
  zig 工具链占盘 407 MB + cache。

## 6. 全量

只读段无代码改动。全量 test_sci.exe：676 passed; 0 failed; 0 skipped，
无新失败名（基线 675/1 tls flaky 本轮未现，如实登记）。
