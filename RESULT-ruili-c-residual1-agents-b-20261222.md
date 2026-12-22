# RESULT ruili-c 残项19第一项 AGENTS B 最小修订（2026-12-22）

muse relay 80176 派单（2026-12-22 14:38 CST：inventory175
入账 1249/0 序表收口，残项19逐个推进，自 684f482 续派
第一项，166/169 等维持不碰）。授权：muse 派单按用户指令
+ 用户 2026-12-17 主动令 + 2026-12-20「非必要不要弹出
授权/你自己决定」+ 2026-12-22 09:49「继续做你的工作」。
基线 inventory175 头
`684f4828e4aacf2a4dcfd18fb8782356c931ab9b`（suite 1249/0
已推回读），隔离 worktree `~/workspace/ocaml-sci-residual1`，
分支 `ruili-c-residual1` 自该头新建。主树
`~/workspace/ocaml-sci`（ee5ca90 + resweep99 未提交
RESULT）未碰，未推送、未发 relay，完工回报父级核推
回读。未碰 SAB、inventory166 opendir、169 recvfrom、
resweep99 收尾、ococ hello（均等用户本人放行）。

措辞来源先核：`RESULT-ruili-c-agents-global-eval-20261219.md`
§1 B 最小修订拟稿 + `RESULT-ruili-c-residual-overview-20261219.md`
§5 四处冲突登记 + inventory62 RESULT「剩余残差全表」#1。
数字现读现核，不引用旧数：emit_c `core_externs` 源码现读
distinct 1135 名；`build-c` 为现行 CLI（bin/main.ml 命令表
与实现，`sa --help` 现读列 build-c C99 source）；suite
总数以本段全量实跑为准（见验证）；语料口径为 resweep
（解释器对 build-c 逐字比对，最新 resweep98：285 程序
match 132，读数不写死进 AGENTS，只登记口径与出处）。
ASM 线现状表述保持中性，未替 bear 下结论（方向只写双
后端并存，施工顺序只标注早期三阶段）。

## 改动逐行对照（仓根 AGENTS.md，8 增 4 删）

1. 方向段（失实一：只做 ASM/C 暂不处理）：
   - 删「只做 x86-64 ASM 目标平台，其他平台
     （JS/LLVM/WASM/C）暂不处理；先保证基础语法与
     语义正确，再推广到 sa_std 全面覆盖。」
   - 增「x86-64 ASM 与 C99（`build-c`，emit_c）双后端；
     JS/LLVM/WASM 暂不处理。先保证基础语法与语义
     正确；sa_std 覆盖已基本完成（emit_c core 镜像
     1135 名），残差见各 RESULT 登记。」
2. 工具链测试数（失实二：89 项）：
   - 「单元测试（89 项，…）」→「单元测试（1200+ 项，
     以尾行读数为准；…）」，防再 stale（评估拟稿
     「700+」按现读数上调）。
3. 工具链命令表（失实三：无 build-c）：
   - build-asm 示例行后增一行
     `SA_STD_PATH=/path/to/sci ./_build/default/bin/main.exe build-c prog.sa -o prog.c`。
4. 施工顺序（失实四：三阶段当现行）：
   - 标题下增注一行「（早期三阶段顺序；语料复核走
     resweep 口径，读数见最新 resweep RESULT。）」，
     三阶段原文保留不重写。
5. 范围段（随方向段）：
   - 「JS/LLVM/WASM/C 后端发码」→「JS/LLVM/WASM
     后端发码」；SAB、包管理、deferred 响亮报错
     原文不变。

编码约定等无关段未动，未全文重写。JS/LLVM/WASM 子命令
真实状态本段未验，改版未顺手断言（同评估 §1）。

## 验证

- 构建：OCaml 5.3.0/dune 3.25.0（~/workspace/tools/ocaml/），
  TMPDIR 指 workspace，`dune build` rc0。
- build-c 冒烟：`sa build-c examples/hello.sa` 生成 C，
  `cc -std=c99 -O1 -lm` 编译运行输出 `hello, saasm` rc0，
  证明命令表现行示例可跑。
- 改前全量 suite：**1248 passed; 1 failed; 0 skipped**，
  唯一失败名 `emit_c core_http_client_sse`（残项表 #16
  sse flaky 类；基线 1249/0，总数 1249 一致，判失败
  看名字非本段面）。
- 改后全量 suite：**1249 passed; 0 failed; 0 skipped**，
  rc0，无失败名（文档段无代码改动；改前 sse flaky
  本轮通过，总数 1249 与基线一致。首轮改后跑因
  runtime 重启中断于 1107 ok 无失败名，残留清后
  全量重跑得此读数）。
- suite 残留已清未提交，工作树干净（提交后复核）。

## 残项口径

- 残项 19 → **18**：#1 AGENTS B 本段关闭（每段 RESULT
  登记「AGENTS deferred 与派工冲突」的登记税消除；
  后续段不再需要该登记）。
- 下一项 #2 unknown B：待支持面裁（150–250 行生成
  C+协议，不裁不投入），登记待裁，本段未动。
- 其余 17 项维持原登记；剩余未实现 interp libc direct
  名 2（opendir/recvfrom）等用户本人放行不变。

代推请求：请父级核推分支 `ruili-c-residual1` 本头并
回读（本段未自行推送、未发 relay）。
