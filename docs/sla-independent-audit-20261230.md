# SLA / Rattle / bob 独立复验（2026-12-30）

## 基线与范围

- 文档基线 aa1383b 已过时；拉取时 xiaomao-sla=fcd41b0（epoch86），
  bear-ocaml-asm=4247e589（只核头，未合入、未修改 SA 后端）。
- 修复工作分支：xiaomao-sla-audit-fix-20261230，缓存 epoch87。
- bob 源码固定上游 689603988d84789473f795b675bbe93106859ee0，工作树干净。
- Zig SLA 固定只读 0679f0f；不读 Rattle 源码或证明。
- 本机复用 OCaml 5.2.1 / dune 3.20.2，非文档 4.14.1 工具链。
  4.14 系工具链兼容及全量只能由本分支 GHA 验收，不能冒称已验。
- 隔离目录 `/tmp/opencode/sla-audit-20261230/`；未碰 ococ 用户的 lib/memdiag.ml。

## 已复现与修复

1. epoch86 的 &mut self 返回来源检查保留遮蔽前的变量名、忽略赋值、
   match 载荷绑定以及嵌套 return。match 同名载荷实际 compile=0。
   现在清除遮蔽来源，保守失效所有被赋值的别名，隔离 pattern/loop
   绑定，递归检查表达式内返回。赋值后重新来自 self 的合法形也可能
   保守拒绝；这是 fail-closed，不是完整生命周期证明。
2. Option<&mut T> 返回实际 compile=0。现在递归检查已单态化的返回
   struct/enum/容器布局；包装的可变借用仍冻结，不受兼容 warning 放行。
   此门只管返回，不宣称所有存储/全局逃逸已闭合。
3. epoch86 GHA 52665102964 diagnostic 的 Rc<String> 负例 compile=0。
   去掉未经批准的 Rc 字符串隐式转换，恢复只读 String/Box 边界。
4. epoch86 把 computed-string 缓冲改 heap 并在语句末释放，导致 native
   let/alias 后续访问失效。native 恢复 frame 分配；compat 的 let 保留
   computed buffer 到 lexical drop。没有通过换后端或删负例遮掩失败。

## 本地证据（仅子集）

- `dune build -j 1 bin/main.exe test/test_sla.exe` 成功。
- `ocaml -I +unix unix.cma tools/slafix_mutret_regressions.ml`：28/0；
  SLA_MOVE=0 同样 28/0。两组 self/alias 正例 native exit42，warning 明确；
  native、非 self、shadow/assignment/match、nested return、包装负例拒绝。
- `python3 tools/slafix_diagnostic_regressions.py`：36/0（基线35/1）。
- `test_sla.exe --only-unit7`：55/0（基线44/11）。新增子集入口保留全量。
- `test_sla.exe --only-views`：59/0。
- dyn summary/forward、deep return、Box 字符串门小批：9/0。
- RattleDemos 13/23/27/32/70/76/78 native exit42；54/59 预期拒绝。
  只测这些，不外推 97 个 demo 全通。
- `--only-slabob`：278/3，仍失败：
  - gapfix-c Box dyn Fn forward capture exit42：exit233；
  - slabob r9l get_mut trait put exit42：exit233；
  - slabob r9n vec ref face twin clone remove exit42：load base 非指针。
  不删除测试、不宣称子集全绿。
- `git diff --check` 成功；本地未跑完整 test_sla / dune runtest。

## bob 整程序

```
main.exe build /tmp/opencode/sla-audit-20261230/bob/src/main.rt \
  --cold --fn-size-error 100000 -o /tmp/opencode/sla-audit-20261230/bob-smoke
```

build exit0；`--help`、`version`、`spec cli` exit0。编译通过不等于渲染
正确，未测 .pipe 渲染、默认函数大小上限未验收。`fsin` 触发 GNU as
fallback=1，非 direct-only 成功。

最后一次 `/usr/bin/time -v`：39.32s、峰值 RSS 1,130,188 KiB（约1.078GiB），
超过 1GiB。前次21.76s、1,129,888KiB。不能宣称内存达标或速度结论；
未再做重构建测速。后续优先分析前端峰值，禁止为此修改 SA 后端。

## Oracle 安装与差分

- 从指定 release 下载 tar.gz；归档 SHA256
  `5839afeabfed76712ef7ad3cb74ba0469b19f2681ea384dd570c9beedfcd43fc`，
  与 release SHA256SUMS 一致。
- 解包后的 rattle SHA256
  `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`，
  与用户 pin 一致；保留 notices。只运行可信小输入和 --unproved。
- o1_let/o2_match/o3_loop/o4_iflet 四个既有 oracle 输入 build0/run42，
  与既有 SLA 对应样例 exit42 一致。未测试 std，没有证明保证。

## 未闭合与下一批

- 先修上面三个 slabob 原生/解释器分叉；兼容 computed buffers 的其他
  branch/return/loop 生命周期仍需要专门验证，native frame 恢复不能
  外推解决 compat 或 native 动态循环 stack 累积问题。
- 方法/关联调用的 receiver 来源假设尚非跨函数 provenance 证明；
  indirect forwarding、容器存储/别名逃逸不能凭这28项宣称安全。
- epoch86 GHA 还报告三个 import 运行回归；本轮未独立复验。
- 1GiB 内存门、完整渲染、工程 toml、274执行/1042sweep、framed/cap、
  cold38、bear/slabob 分支收敛仍未闭合。
- 新回归已加入 GHA workflow。未推送或运行本修复分支 GHA；
  远端 epoch86 红灯不能当作本轮全量验收，须确认推送再跑。
