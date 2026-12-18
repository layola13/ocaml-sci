# RESULT ruili-c emit_asm sdiv panic 修复段 2026-12-19

基线：ruili-c 头 `6cfa665de3a331afa0b4abb93ebc56c42cabd691`
（已推送远程，全量 771/1 tls flaky），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与派工
冲突按 muse 65008 裁定走）。先读了 emit_asm 分叉评估 RESULT 全文。

## 提交链

- checkpoint `259064d4f250ad36492dd12f6c59666ba6a6a2f8`
  （探针入 test_sci asm e2e，+32 行）
- 实现 `7a69f412b57a9a46b0680b06f3e571300ca5db2d`
  （lib/emit_asm.ml +28）
- RESULT 本文件（新头，待主会话推送）

## 实现

emit_op div/rem 分支（sdiv/div/udiv/srem/rem/urem 六名同路）：
div 前 `test rcx, rcx`，除数为零跳 panic 出口
`mov edi, 228; mov eax, 60; syscall; ud2`
（panic 100 → 128+(100&127)=228，与解释器/C 退出码一致；
stderr 文案三路本就不同，只对齐退出码，评估口径）。
有符号路另查溢出形：除数 -1 且被除数 INT64_MIN
（`rax+rax=0` 且 `rax≠0` 判定，免 imm64 比较）时
sdiv/div 结果保留 INT64_MIN 回绕、srem/rem 结果清零，
跳过 idiv；0/-1 正常走 idiv。无符号路只有零除检查。
trunc/store 后续不变。

## 探针与全量

新探针 asm e2e 九例：sdiv/udiv/srem/urem/div/rem 除零
（期望 exit 228 空输出）、sdiv/srem INT64_MIN/-1
（期望 ok）、div_normal 六臂（sdiv/srem 负数、udiv/urem、
0/-1 两形，期望 ok）。期望先手工核解释器与 build-c 双端一致。

- 手工 fail-before：九形中八形 asm SIGFPE（rc -8），
  解释器/C 除零 exit 228、溢出 ok，normal 三路 ok。
  scratch `~/workspace/ocaml-sci-tmp/emit-asm-sdiv/`
  （probe.py + suite-before/after.log）。
- fail-before 全量：**772 passed; 9 failed; 0 skipped**，
  恰八新探针（code=136）+ tls mtls 预存 flaky。
- 手工 pass-after：九形三路一致（除零 asm exit 228，
  溢出/normal ok rc0）。
- pass-after 全量：**781 passed; 0 failed; 0 skipped**，
  无失败名（总数 781 = 基线 772 + 九新探针；tls 本轮绿）。
  suite 残留已删未提交。

## 残差

- emit_asm 其余三项按 muse 65008 顺序续
  （zext widen、atomic、printf variadic；pty 已销登记）；
- recv/read cap sentinel 待裁不变（63269）；
- 未知指针洞 B 暂缓、AGENTS.md deferred 未变；
- 剩余 stub 209 名全已裁强符号/不镜像集。
