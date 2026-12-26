# SLA 编译器详细状态文档（2026-12-26 14:56 CST 更新，小猫）

## 仓库与分支

- 主仓：https://github.com/layola13/ocaml-sci
  - 小猫主线 `xiaomao-sla` = **16802b14**（本文档提交；代码头 2f6fab91）（https://github.com/layola13/ocaml-sci/tree/xiaomao-sla）
  - BEAR 分支 `bear-ocaml-asm` = **3f4637f**（已同步合入主线）
  - 参考分支 `fix/sla-raw-pointer-safety-20261226` = 661b152b（功能已等价落地，未直接合：分叉于 BEAR 同步前、无 epoch bump）
  - 修复分支 `fix/sla-borrow-lifetime-20261226` = 3f4637f（已合入主线 2f6fab91）
  - BEAR cap-dump `bear-cap-dump-extern-20261226` = bf4ce6d（dump 层互核通过）
- ococ 仓：https://github.com/layola13/ococ ，参考分支同名 = 8908b966（drive_ui 未收尾）
- 原版 Zig 语义基准：https://github.com/layola13/sa_plugin_sla （0679f0f）

## 当前数字（htch-runtime，OCaml 4.14.1/dune 3.14.0，native，禁 --run-file）

- test_sla **1274/0/0**；defcache **774/0**；test_sci 836/3（基线既有集）；epoch **19**
- whole 整机 rc0（11290 行）；274/274 单元冷编成功
- 冷编最佳墙钟 **114.503s**，目标 ≤99s（后 ≤60s），差 **15.5s**
- demos **1176/1256（93.6%，预计值）**，暂停中（用户令核心优先）
- 核心完成度约 94–95%（2026-12-25 估，未重测）；整体约 76–78%（同估）

## 今日已落地（2026-12-26）

1. BEAR 同步合并 de9c8fe5（28 冲突块全解，test_sci 728/6→836/3，epoch 15，sent96199）
2. unsafe 统一边界 5f1dab7c（保留作用域标记；裸指针解引用/裸内存/C 字符串扫描/typed-pointer 算术须显式 unsafe；创建/存储指针可用；test 1248，epoch 16，sent96315）
3. BG 子集 unsafe 透明化 f184f29b（JS/C/wasm，test 1263，epoch 17，sent96423）
4. cold26 派发 largest-first 排序 d188bda6（epoch 18，墙钟收益未测，sent96450）
5. RefCell/写回同步 2f6fab91（dynamic-index borrow aliasing + RefCell/deref writeback，test 1274，epoch 19，sent96523）

今日 test_sla 曲线：1241（晨 0a9b0d4b）→ 1241（BEAR 同步 de9c8fe5）→ 1248（unsafe 5f1dab7c）→ 1263（BG f184f29b）→ 1274（RefCell 2f6fab91）；epoch 14→19。

此前里程碑：sla build 全内存终态（config.toml+单文件、仅 --dump-sa 写文件）、&mut 两批（参数/let/接收者、重借用+参数间独占）、heap whole rc0、contract/cap 行、defcache 默认开+版本号、cold 栈 11 批合入（.o -55.5%）。

## 还差什么（详细）

### 1. 冷编 114.503s → 99s（差 15.5s）
- 前端 lower 占 frontend 83–87%，expand 10–17%，async+mono 2–3%
- 小猫侧现实可砍约 6–9s（编排排序已做未测收益、跨单元复用大改 8–14s）
- 余约 2–9s 须 BEAR 后端供给（emit_asm/encode 定价、fallback 分布、parse_verify classify）
- defcache 暖口径约省 27s、冷口径贡献 0；冷/暖/jobs 口径须先定档，114.503 口径未留档
- cold27 lower 本体 profile（2026-12-26）：热区不是 Printf，是 Hashtbl——runner_provider replace 34.9%+find_opt 13.5%≈48%，cli_wire 约 40%（自写 SIGPROF 1ms 抽样，仅 lower_program 段）
- 病灶：sla_lower.ml 每函数 clear+全表重播种 consts（二次方，runner 约 30%）；outline_or_inline 每次 Hashtbl.copy vec_roots 全表拷贝回滚；vec_canon 字符串键 find_opt（cli 15.1%/runner 9.3%）
- 刀口推估（未实测）：consts 改常驻约 -20~28% runner lower；outline 改 journal 回滚约 -5~10%；vec_canon last-pair 缓存约 -4~8%。A/B 上界试验待续，收益不冒认
- 附带发现：当前头原生 lower 20261219 旧语料两单元撞新严格性（cli_wire 撞 unsafe、runner 撞 BorrowConflict），新严格性与旧语料不兼容；基线系 scratch 三处中和后取得，SA md5 全等

### 2. demos 拒绝长尾（约 80/1256）
- 全量实测 1172/1256，await 族修复后预计 1176/1256，未全量重跑
- 按用户令暂停，核心优先；重开后逐族清

### 3. heap 注入膨胀
- 生成 SA 331→554MB（+67%），helper 族约 27%，瘦身 UAF 风险大未做
- 残余：Map/Set 赋值 fresh temp、fmt Str、Box/Rc/String 临时 arg、Map key 拷贝

### 4. &mut / 借用尾巴
- struct 字段存 &mut、fn 返回 &mut 未放（悬垂洞未堵净）
- 词法作用域非 NLL；async go interop、dyn payload drop 泄漏未证
- RefCell 单语句自增拒绝为预期严格（非误伤）

### 5. shader / 子集尾巴
- shader 目标发射、@check_hook 未做（SLASL checker 已有）
- BG 后端出子集语义响亮拒绝（设计如此）；sla help 文案与终态口径不一致

### 6. cap / defcache 尾巴
- cap 标注 extern native 执行未证（dump 层互核通过，bf4ce6d）
- defcache 跨二进制帧协议未定；BEAR build-obj-stdin 只证单单元

### 7. 完整版 / 完整 TUI（最大一块，ococ 侧）
- 无可用完整版、无完整 TUI 真终端证明
- serve 真回复/多轮/tool-loop 未证；opencode 格式须严格 1:1（差一点 429）
- 组员队列归 muse 审计/合并/计分，小猫不转发进度

## 约束与规矩

- 不动 SA 编译器本身；生成 SA 自由控制；&mut/unsafe 只在 SLA 前端
- native only，禁 --run-file；SLA let 默认可变；版本号/epoch 默认带
- 小猫自裁推进/合并，muse 只入账计分；标旗树提取干净子树避开
- 核心优先、demos 暂停；集中火力只听用户
- sonygod 专线已连通（2026-12-26）：平时工作走 FRP，专线只用于沟通协调
