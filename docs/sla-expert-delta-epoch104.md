# SLA 专家求助增量补页（epoch99 → epoch104）【已作废，见主文档 epoch111 版】

> 2026-12-31 更新：本页口径已被 `docs/sla-sa-ococ-audit-20261229.md` epoch111 版（61f8ff8，slafix 225/225）取代，勿按本页投入。eval 已由 exit139 进到 exit160 仍未通，专家链现头 3895c2e 待摘增量见主文档 §2.6。

时点：2026-12-30 晚。配合 `docs/sla-sa-ococ-audit-20261229.md`（c82495b，epoch99 口径）使用；本页与原文冲突处以本页为准。原文 §5.1 中标注「补齐中 / char 身份」的题已解决，勿重复投入。

## 主线现头

- 仓库 layola13/ocaml-sci，分支 `xiaomao-sla` = **4189c9f epoch104**，GHA sla-full-test **52738150969 全绿**。
- bob（layola13/slabob，main=68960398）零改动；SA 编译器未动；证明不查（原版 Rattle oracle 一律 `--unproved`）。

## epoch99 之后已合入（勿重做）

| epoch | 提交 | 内容 | 验证 |
|---|---|---|---|
| 100 | 98ef635 | i128/u128 `{}`/`{:x}` 打印、char 参数/字段打字符、f64 大小值最短往返 | GHA 52713844676 全绿 |
| 101 | 4393cb2 | char/u32 trait dispatch 身份系统化（别名/分支/chars() 循环/ASCII 链/显式 u32 派发） | 专家 10/10、slafix 116/116 |
| 102 | 3dd51c7 | move/消费语义五笔：dyn 嵌套逃逸洞、mutex/vec_tail OOM 泄漏、slice 重绑、dyn 借用捕获共享 home | 新回归 21/21、slafix 137/137、GHA 52733407748 全绿 |
| 103 | b08fc5c | try_reserve 笔（dd380eb）摘取；收尾适配：`Vec<u8>` 保留 bob compat 有界降级（32MiB 封顶、Ok、warning），其余元素类型走 fallible 形 | slafix 140/140、GHA 52736923901 全绿 |
| 104 | 4189c9f | 纯丢弃消费（568280a，let_go 深拷贝消除）+ reserve 契约（0ebee24）摘取 | slafix 144/144、diagnostic 36/36、mutret 28/28、RattleDemos 99 exit42 + 2 预期拒、GHA 52738150969 全绿 |

bob 默认阈值 compile exit0，产物 7,732,536B，四命令输出 636/3368/40/3745B 与基线一致，--help 约 0.021s。渲染正确性仍未证明（见下）。

## 当前唯一 P0：bob eval/fast/render 段错误

- 我方 epoch104 产物跑 `eval --json/--fast/--render` 最小 cube/table/min 脚本均段错误 **exit139**、无 PNG；基线 epoch103 产物同样段错误——既有面，非 epoch104 回归。
- epoch104 的 drop-only 修复只消除了深拷贝 OOM 面，未闭 eval 崩溃。
- 专家在其 epoch117 链上已报 `fast 1616` 运行成功（exit0、ok:true、生成 PNG），但该成功不在已摘取的两笔（568280a/0ebee24）之内，后续修复链尚未到我方。
- **请专家**：推送 0ebee24 之后到 epoch117 头的提交链（或指明哪几笔闭了 eval 崩溃），我方按老规矩审查摘取、适配 retain+warning 口径、保 bob 整程序与性能、合入 GHA。画面全黑 / sphere 崩溃如有请如实分档，不要冒认渲染正确。

## --c-float 已测（勿默认开）

bear-ocaml-asm pin 2f15a92（--c-float 合入主线，opt-in 默认 off，仅 Linux x86_64）尚未合入我方主线。同口径 ABBA 实测：dot 循环显式搬 extern 内核 `sa_c_f64_dot` 0.090s vs 标量 1.469s（16.3 倍，逐位一致）；标量浮点/matmul 开 on 无受益；bob 四命令时间不变、产物 +5.6%，bob SA 里该 extern 出现 0 次。结论：开关本身不加速全程序，前端不自动识别浮点循环；真要用需合 bear 后端 + 前端识别 dot 形循环自动发 extern。证据 `hidden_files/cfloat-speed-20261230/RESULT.md`（我方仓外）。

## 仍开放（原文 §5.1 未变部分）

- P0：&mut 返回冻结与闭包/Call 转发逃逸未全封、dyn 完整寿命、深释放/弱符号、packed 悬垂。
- P1：impl Trait block-let 拒、receiver 未知 coercion 拒、shader cap、union/cfg、真原子/spawn。
- P2：候选 104–134 未建 demo、registry/Bazel deps、证明面降级、执行证据 sweep。
- 体积：bob 产物我方约 7.73MB vs 原版 1.37MB，差距全在 .text，最大单一模式 stack_alloc 逐槽清零约 1.38MB，`stack_alloc_nozero` 后端形已与 BEAR 确认、待其落地。
