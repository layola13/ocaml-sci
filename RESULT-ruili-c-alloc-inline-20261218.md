# RESULT ruili-c alloc/free 内联优化 2026-12-18

基线：ruili-c 头 02cf21b3b2f073667d7132b4efb0f4b1d30eeac1（已推送远程），
全量基线 755 passed; 0 failed。muse 64206 优化顺序第三（访存快路径、
prelude 按需之后）；用户 2026-12-18 强调安全/性能/速度。语义不变。
脚本与读数 ~/workspace/ocaml-sci-tmp/alloc-inline/{bench.py,probe.sa,
components.c,stress.c,suite-before.log,suite-after*.log}。

## 1. 成本构成（基线头实测）

allocfree（alloc 64 + store + load + release，2e6 iter，中位 7 轮，
-O2）：gcc 108.3 ns/iter、clang 56.2（性能基线评估时 128/61，
访存快路径已降 store/load 部分）。拆分（手写变体同循环）：
裸 calloc/free 被编译器整环消除不可比；exact hash 插入/删除内联形
22 ns（含真实 calloc/free）；interval 页表增删 +6；完整
sa_reg_add/remove 形 gcc 97 / clang 52。两个主因：

- **exact 表计数只增不减**：sa_reg_n 每次插入都 ++（含 tombstone
  复用），remove 不减，grow 不重数——alloc/free churn 下表无限长大
  （2e6 iter 后 cap 4M 项/64 MB，grow memset 摊销 + 缓存失效）。
  页表/影子表计数的是占用槽（tombstone 复用不增、grow 重数），
  exact 表是唯一例外。只改计数一行：gcc 108→54、clang 56→43。
- **helper 调用链未内联**：add/remove 各含 exact 探查（remove 探
  两次）、memo 失效、interval 页增删、shadow_drop 探查，gcc 基本
  不内联。

## 2. 实现（lib/emit_c.ml registry chunk，+141/-9 后修正）

- 计数修正：sa_reg_n 改占用槽口径（仅空槽插入 ++），sa_reg_grow
  重数 live，与页表/影子表一致；表大小由 live+tombstone 界定，
  空槽存在性保证不变（占用 ≤ cap/2）。
- `sa_reg_alloc`/`sa_reg_free` 改 SA_INLINE 快路径：≤4096 B 且
  表有余量时内联 exact 插入 + 1–2 页 interval 增删 + memo 失效
  （逐字复刻 add/remove 逻辑）；大块、表需 grow、既有（陈旧）注册、
  有 shadow 条目、未知指针全回落 sa_reg_add/sa_reg_remove，语义
  逐字相同。free 快路径单次 exact 探查（原 remove 探两次）。
- alloc 填 memo（新堆块构造上非 const）：首次访存即命中访存快
  路径，免一次 checked lookup；stack_alloc 同填（frame pop 经
  sa_reg_remove 清除/失效）。通用 sa_reg_add 不填：sa_reg_init
  先 add 后 const_add，填 memo 会留下 memo_const=0 的 const 块。
- `sa_shadow_live` 活条目计数（ensure 新条目 ++、drop --）：为零
  时 free 快路径跳过 shadow 探查。保留名 +1。
- sa_reg_hash/sa_reg_page_hash/sa_reg_memo_invalidate 改 SA_INLINE。
- alloc 保持 calloc 全尺寸：小块 malloc+memset 原型 clang 再快
  ~10 ns，但 release/free 探针以 --wrap calloc 计 live 块（registry
  表故意用 malloc 不入账），且 malloc+memset 形在 -O1 使
  core_libc_malloc_registry 的 alloc→realloc 臂读回 0（内联后
  编译器别名推理），双理由回退 calloc 并登记。

## 3. 性能前后（同机中位 7 轮，-O2，ns/iter）

| 程序 | gcc 前→后 | clang 前→后 |
|---|---|---|
| allocfree | 108.3 → **34.2**（~3.2x） | 56.2 → **35.5**（~1.6x） |
| loadstore | 2.3 → 2.3 | 2.4 → 2.6（噪声内） |

对性能基线评估原值（128/61）：gcc ~3.7x、clang ~1.7x；评估预期
128→60 级已超。剩余 ~34 ns 中 calloc/free 本体约 20 ns，余为
exact+页表四次探查与 memo 检查。

## 4. 探针与全量

- 新探针 `core_alloc_inline` 24 检查：零初始化、slack shadow +
  free 后不复活、alloc 0/4096 边界/8192 回落/70000 大块、多活块
  interior、const-after-alloc memo 安全、stack_alloc、1000 次
  alloc/free churn 求和。期望先对解释器核实（ok exit 0；cnt 初值
  误写 28，双端同 err 后按实测 24 修正登记）。
- emit-text 检查 `emit_c alloc/free inline fast path` 钉 SA_INLINE
  alloc/free、占用槽计数行、sa_shadow_live。
- fail-before 全量 **756 passed; 1 failed**（恰新 emit-text；
  语义探针基线即 pass，优化段登记）。
- 手工 pass-after：探针解释器/gcc/clang `-pedantic-errors -Wall
  -Wextra` ok（clang 仅既有 atomic fast unused 警告），
  ASan/UBSan（detect_leaks=0）干净；压力形（10000 活块 interior
  lookup、200000 次变尺寸 churn 含 slack、shadow 活条目下 churn、
  100000 大块）gcc/clang/ASan ok；无 alloc 程序 clang 无新增
  unused 警告（SA_UNUSED SA_INLINE）。
- pass-after 首轮 745/12：release_* 10 例（calloc 计数面）+
  core_libc_malloc_registry（malloc+memset -O1 臂）+ tls flaky，
  回退 calloc 后 756/1（唯一 core_pty 预存 flaky）→ 复跑
  **757 passed; 0 failed; 0 skipped**，无失败名（总数 757 =
  基线 755 + 探针 + emit-text）。

## 5. 残差

- staging 插桩拆分（评估建议 4）、出货旗注释（建议 5）未动。
- slack 访存仍慢路径；双块交替 memo thrash 性能未测（既有）。
- recv/read cap sentinel 待裁不变（63269）；未知指针洞、仓
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名全已裁
  强符号/不镜像集。
