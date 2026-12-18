# RESULT ruili-c emit_asm zext widen 修复段 2026-12-19

基线：ruili-c 头 `53bfe48682c0ed2058ee29d517b36eacb12d9cae`
（已推送远程，全量 781/0），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md（已读，C deferred 与
派工冲突按 muse 65008 裁定走）。先读 emit_asm 分叉评估
RESULT 全文，muse 65008 顺序第三。

## 提交链

- checkpoint `e72fe70d910b9f072eb2dd8a15c3702788643d48`
  （探针入 test_sci asm e2e，+26 行）
- 实现 `d9dc630f3eae6e29b0d64fca25f04fd0c6dde401`
  （lib/emit_asm.ml +8/-2）
- 本 RESULT 提交收尾（新头见报告）

## 实现

reg_ty 扫描普通 op 分支镜像解释器 frame_ty widen 规则：
lhs 无符号（U8/U16/U32/U64）→ U64，其余 → I64。此前
普通 op 结果类型 = lhs 类型原样，u8 add 后 tracked 仍
U8，后续 zext 按 8 位掩码（300 → 44 静默错值）、shr
按 8 位掩码再移（300 >> 1 得 22 而非 150）。float/
compare/conversion 三分支不变；div/rem/gt/lt/shr 符号性
口径不变（widen 保符号类，与解释器 lhs_ty 一致）。

## 探针与全量

新探针 asm e2e 六例：zext_widen（u8 200+100 zext=300）、
zext_widen_i8（i8 100+200 zext=300）、zext_widen_u32
（u32 -1+1 zext=4294967296）、zext_widen_shr（u8
200+100 shr 1=150）、zext_widen_neg（neg u8 200
zext=-200）、zext_direct 对照（i8 -1 zext=255）。
期望先手工核解释器与 build-c 双端一致（六形全 ok），
asm fail-before 五 widen 形 err、direct ok。
scratch `~/workspace/ocaml-sci-tmp/emit-asm-zext/`
（probe.py + suite-before/after.log）。

- fail-before 全量：782 passed; 5 failed; 0 skipped，
  恰五新探针 `asm e2e zext_widen*`（code=1 out err），
  无 flaky。
- 手工 pass-after：六形三路一致 ok rc0。
- pass-after 全量：786 passed; 1 failed; 0 skipped，
  唯一 `tls server asm 1302 mtls openssl` 预存 flaky，
  无新失败名（总数 787 = 基线 781 + 六新探针）。
  suite 残留已删未提交。

## 残差

- emit_asm 其余两项按 muse 65008 顺序续（atomic、
  printf variadic；pty 已销登记）。
- 文本序扫描 merge 分叉（emit_c 已流敏感）不在本段，
  评估已登记。
- recv/read cap sentinel 待裁不变（63269）；未知指针
  洞 B 暂缓、AGENTS.md deferred 未变；剩余 stub 209
  名全已裁集。
