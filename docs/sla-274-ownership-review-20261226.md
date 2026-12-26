# SLA 274-unit move/borrow 修复交接

## 目标与当前结论

本轮工作针对 274-unit SLA 语料中真实的 move/borrow 调用点做逐点源码修复，目标是让语料通过当前 SLA 编译器，同时保留 `Vec`/slice 的 move 与 alias/ownership 检查，不加入宽泛豁免，也不改编译器规则来绕过语料问题。

**当前语料结果：274 个编译目标全部通过。** 最终冷编统计为 `direct=274`、`fallback=0`、`failures=0`，耗时 `142.389s`。语料修改单独保存为 58 个 `.sla` 文件的补丁；该补丁经过基线重放验证，可以精确还原当前语料树。全量日志见 `coldbuild-final-after-pty-acp-274.log`。

## 仓库、分支与提交

- 主仓库：[`https://github.com/layola13/ocaml-sci`](https://github.com/layola13/ocaml-sci)
- 本地 checkout：`/workspace/ocaml-sci-xiaomao`
- 本轮补丁/说明所在本地分支：`fix/sla-corpus-ownership-274-20261226`，从 `xiaomao-sla` 的 `3ee42789b3bccf801ba9dafdcbeb723a6f88543d` 起。
- `xiaomao-sla` 上原有的本地编译器提交：`3ee42789b3bccf801ba9dafdcbeb723a6f88543d`（`Fix fixed-array move tracking in loops`）。该提交只改 `lib/sla/sla_lower.ml` 与 `test/test_sla.ml`，共 42 行；不是本轮 58 个语料文件的修改。
- 本轮的 274-unit 修复没有改编译器源码。为保持区分，主题分支只收录语料补丁文件和本交接文档；它独立于 `xiaomao-sla`，不包含新的编译器源码改动。
- 相关仓库 `https://github.com/layola13/ococ` 不属于本轮修改目标，本轮未改该仓库。

## 遇到的问题与处理方式

语料里发现并逐点处理的真实 ownership/move 调用问题，涉及 `BorrowConflict`、`LoopConditionalConsume` 和 `UseAfterMove`。一些入口在先前修复后会继续暴露相邻的诊断，因此需要继续沿调用点处理，直到全量冷编通过。

修复采用源代码级的局部调整，包括在需要时先保存局部快照、缩窄 helper 的参数范围、将只读访问表达为只读借用，以及在语义确实要求独立所有权的地方做深拷贝。没有添加全局/模块级豁免，没有关闭 `Vec`/slice move 或 alias 检查，也没有把原本冲突的可变别名借用合法化。

最终构建仍出现 96 条函数尺寸 guard warning；没有编译失败。这些 warning 与本次 274-unit ownership 修复的通过/失败统计分开记录，完整输出见日志。

## 补丁与验证

- 独立补丁：[`patches/sla-ownership-274.patch`](../patches/sla-ownership-274.patch)
- 原始补丁 SHA-256：`8eddadb3cfbe2797cf054459b8eda06c8b3e883d0f9dfe6b871941bbfee2a3cb`（2026-12-26 验收复核后叠加 PTY 退出偏移修正、caller-tests 三处签名修正、v1 C14c 深拷贝 workaround，现 SHA-256：`50e160ccd0d476dc6316236305c9cf871396420719cf18f101a1dc2b23368b58`，163,630 bytes；叠加段在补丁文件尾部，按序应用）
- 基线快照：`/tmp/sla-cold-baseline-compatible-k80jIh/corpus-pre-continuation-baseline.tar.gz`
- 基线快照 SHA-256：`fcfc38c27993b0c6859f02bda937154ee4b8c61f173e219ae90229125e9147ba`
- 修改范围：58 个 `.sla` 文件；补丁文件约 163,630 bytes（原 156,923 + 验收叠加）。没有将 274-unit 构建输出放进补丁。
- 重放核验：将补丁应用到基线后，比较全部 835 个 `.sla` 文件，与当前语料逐文件相同。835 是源码树比对数量，不是编译目标数；本次全量冷编目标为 274 个。
- 最终冷编：`files=274 jobs=4 direct=274 fallback=0 failures=0 sa_bytes=529068043 asm_bytes=1308996541 out_bytes=341972776 total=142.389s`。
- 构建日志：`/tmp/sla-cold-baseline-compatible-k80jIh/coldbuild-final-after-pty-acp-274.log`
- 基线 ownership 审查记录：`/tmp/sla-cold-baseline-compatible-k80jIh/ownership-review-inventory.md`

语料工作目录没有 Git 元数据。基线快照与冷编日志位于本地临时目录，没有放入 Git；文档中的绝对路径只在生成结果的环境中有效，复现时需要提供相同基线语料或按其 SHA-256 核对。补丁路径按语料根目录下的 `crates/...` 组织；将仓库中的补丁文件路径填入下面命令，并在包含 `crates/` 的 SLA 语料根目录运行：

```sh
patch -p1 < /path/to/ocaml-sci/patches/sla-ownership-274.patch
```

本轮冷编使用 `/workspace/ocaml-sci-xiaomao/tools/coldbuild_ococc.sh`，目标语料根为 `/tmp/sla-cold-baseline-compatible-k80jIh/sla`，jobs 为 4，编译器为 `./_build/default/bin/main.exe`。

## 待验收清单

1. **补丁应用范围：** 在匹配 SHA-256 为 `fcfc38c27993b0c6859f02bda937154ee4b8c61f173e219ae90229125e9147ba` 的基线语料上应用补丁；确认只改动列出的 58 个 `.sla` 文件，且没有漏补或额外文件变化。
2. **编译结果复验：** 使用 `3ee42789b3bccf801ba9dafdcbeb723a6f88543d` 对应的编译器，重新冷编 274 个目标；预期 `direct=274`、`fallback=0`、`failures=0`。不要把 835 个用于文件树比对的源文件数误报为 835 个编译通过。
3. **所有权语义复核：** 逐项检查局部快照、窄化 helper 参数、只读借用和深拷贝是否保留原有行为，重点确认深拷贝是否必要、循环分支是否按预期消费值、只读借用是否覆盖实际访问范围。
4. **运行时回归：** 冷编通过只证明这些目标能由当前编译器直接编译，不等于 274 个模块的运行时或端到端行为都已验收。应按业务关键路径选取调用点，补充可执行的运行时/集成回归。
5. **规则边界：** 验收期间继续确认 `Vec`/slice move 与 alias 检查仍启用，没有新增宽泛豁免，也没有将冲突的可变借用放行。
6. **性能目标：** 如本轮仍以冷编不超过 99 秒为目标，需单独验收性能；本次结果未达到该目标。

## 目前尚未解决的问题

- **冷编速度目标未达：** 当前全量 274-target 冷编耗时 `142.389s`，高于既有 `≤99s` 目标。本轮优先保证 ownership 语料修复与直接编译通过，没有继续做热路径性能优化。
- **274 个目标的运行时语义未全部验证：** 当前完成的是冷编验证和补丁树一致性检查；没有声称所有 274 个目标都经过运行时或端到端测试。上面列出的运行时回归仍需验收。
- **函数尺寸 warning 仍存在：** 最终日志记录 96 条 `fn-size-guard` warning；最终构建无编译失败。这些 warning 未在本轮作为 ownership 修复目标处理。
- **原始语料基线不是 Git commit：** 临时语料目录没有 Git 元数据；复核依赖记录的归档 SHA-256。独立复现需要拿到对应基线归档或确认等价源树。

## 编译器提交的独立背景

分支基点 `3ee4278` 的主题是固定数组在循环中的 move 跟踪：在 `sla_lower.ml` 里补上 fixed-array move 状态处理，并在 `test_sla.ml` 增加回归测试。该编译器改动单独验证过 `dune build @all` 和 `test_sla`：`1276 passed / 0 failed / 0 skipped`。这是已有提交的验证结果，不应误写成对 58 个语料改动本身的单元测试结论。

## 本轮修改的 58 个 SLA 文件

```text
crates/acp/src/acp.sla
crates/agent/src/agent.sla
crates/ai_async_tools/src/ai_async_tools.sla
crates/ai_http_runtime/src/ai_http_runtime.sla
crates/ai_loop/src/ai_loop.sla
crates/ai_media_outcomes/src/ai_media_outcomes.sla
crates/api_with/src/api_with.sla
crates/compaction/src/compaction.sla
crates/compaction_exec/src/compaction_exec.sla
crates/config_load/src/config_load.sla
crates/config_observers/src/config_observers.sla
crates/config_update/src/config_update.sla
crates/config_watch/src/config_watch.sla
crates/config_wire/src/config_wire.sla
crates/connect/src/connect.sla
crates/drive_ui/src/drive_ui.sla
crates/formatter/src/formatter.sla
crates/free_models/src/free_models.sla
crates/generate_ops/src/generate_ops.sla
crates/identity_wire/src/identity_wire.sla
crates/instructions/src/instructions.sla
crates/keyed_mutex/src/keyed_mutex.sla
crates/kv/src/json_val.sla
crates/live_overlay/src/live_overlay.sla
crates/machine_link/src/machine_link.sla
crates/mcp_remote/src/mcp_remote.sla
crates/mcp_resilience/src/mcp_resilience.sla
crates/mcp_wiring/src/mcp_wiring.sla
crates/media_lowering/src/media_lowering.sla
crates/mini_live/src/mini_live.sla
crates/model_preference/src/model_preference.sla
crates/models_catalog/src/models_catalog.sla
crates/permission/src/permission.sla
crates/plugin_sdk/src/plugin_sdk.sla
crates/plugin_transform/src/plugin_transform.sla
crates/plugin_wiring/src/plugin_wiring.sla
crates/provider3_wire/src/provider3_wire.sla
crates/provider_plugins/src/provider_plugins.sla
crates/pty/src/pty.sla
crates/reference/src/reference.sla
crates/server_gap/src/server_gap.sla
crates/server_handlers/src/server_handlers.sla
crates/session_blob/src/session_blob.sla
crates/session_store/src/session_store.sla
crates/sqlite_store/src/sqlite_store.sla
crates/stats_debug/src/stats_debug.sla
crates/store_wiring/src/store_wiring.sla
crates/tool_loop/src/tool_loop.sla
crates/tui_app/src/tui_app.sla
crates/tui_app/src/tui_themes_local.sla
crates/tui_live/src/tui_live.sla
crates/tui_pixel/src/tui_pixel.sla
crates/tui_themes/src/tui_themes.sla
crates/tui_wiring/src/tui_wiring.sla
crates/turn/src/turn.sla
crates/v1_migration/src/v1_migration.sla
crates/variant/src/variant.sla
crates/wellknown/src/wellknown.sla
```

## 希望 GPT 协助复核的具体问题

1. 对照补丁逐文件审查：局部快照、只读借用、缩窄 helper 参数、深拷贝是否分别符合各调用点的预期语义，尤其是深拷贝是否只用于确实需要独立所有权的场景。
2. 检查 274/274 的冷编是否足以覆盖这些调用点的预期运行语义；哪些关键入口还需要补充运行时回归或更小范围测试。
3. 在不放宽 ownership 检查的前提下，指出是否存在可避免的拷贝或额外内存开销。
4. 对照编译器已有的固定数组循环 move-tracking 修复，区分编译器规则缺陷和语料调用点本身的 ownership 问题；不要把两者混为一个变更。
