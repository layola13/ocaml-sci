# RESULT ruili-c staging 拆分优化 2026-12-18

基线：ruili-c 头 8a20f1af4ab63c773f5904890546b944019dc0ad（已推送远程，
全量 757 passed; 0 failed）。muse 64206 优化顺序第四（性能基线评估
建议 4：staging 插桩拆分后再定价）。本机 ~/workspace/ocaml-sci，
OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，未连 25027，未碰
SAB/仓 AGENTS.md（已读，C deferred 与派工冲突按派工走）/emit_asm/
解释器。脚本/读数 ~/workspace/ocaml-sci-tmp/stage-split/。

## 1. 插桩拆分（基线头生成 C，noop 变体，中位 7 轮 -O2）

sha256_64（2e5 iter）：base gcc 948.4 / clang 933.4 ns/iter；
stage noop 933.7/1015.4（clang 噪声轮），out_copy 裸 memcpy
932.6/919.2，两者都 noop 913.5/912.2。stage+out 税合计约
35 ns gcc / 21 ns clang，约占 3%——sha 本体主导。

esc_html 16B（2e6 iter，便宜 funnel）：base gcc 60.0 / clang
42.5 ns/iter；stage noop 37.5/36.1，out_copy 裸 34.2/30.8，
两者都 noop 30.5/29.3。stage 税约 22.5/6.4，out 税约
25.8/11.7，合计约占一半（gcc）。根源：交替 in/out 形 thrash
1-entry memo（stage 输入填 memo，out_copy 输出换掉），每 call
都付函数调用 + lookup_ex + exact/const 探查，gcc 未内联大函数。

结论：值得做 funnel 内联快路径，便宜 funnel 收益大，sha 类小。

## 2. 实现（lib/emit_c.ml +125/-29）

- sa_cx_inbound_fast 谓词移入 registry chunk（stage/out 包装在
  无内存指令时也要用），fast chunk 删原定义，语义不变。
- 新增 sa_cx_exact_inbound 内联谓词：exact 表探查命中、need 在
  注册尺寸内、无 const 标记时真实内存权威。sa_reg_exact 改
  SA_INLINE。interior 指针 exact miss，走 memo 谓词或慢路径。
- sa_cx_stage/out_ok/out_copy/out_zero/out_begin/out_end 拆
  slow 本体 + SA_INLINE 包装：memo 或 exact 谓词证明界内
  non-const 时 stage 直接返指针、out_copy 裸 memmove（源与
  目标重叠仍慢路径快照）、out_zero 裸 memset、out_begin 返
  out、out_end w==out 直接返。slack/written-const/interior
  miss/未知指针全回落原慢路径，语义逐字相同。
- stage 慢路径 written_const 只算一次，sa_shadow_live 为零
  跳 shadow 探查（原算两次）。
- slot64/32/8/f64/ptr 改 SA_INLINE（经 out_copy 包装）。
- 保留名 +7（*_slow 六名 + sa_cx_exact_inbound）。

## 3. 性能前后（同机中位 7 轮 -O2 ns/iter）

| 程序 | gcc 前→后 | clang 前→后 |
|---|---|---|
| esc_html 16B | 60.0 → 37.0（~1.6x） | 42.5 → 32.8 |
| sha256_64 | 948.4 → 933.4 | 933.4 → 935.3（噪声内） |

esc 后值与 both-noop 30.5/29.3 的残差为 esc 本体 temp 分配/
拷贝与谓词探查；stage/out 税基本消掉。

## 4. 探针与全量

core_stage_fastpath 14 检查（交替 in/out 1000 轮求和、interior
stage、slack stage 零填、written-const funnel out+stage、
small-out shadow、in==out 重叠），期望先核解释器 ok exit 0，
基线 C 手工亦 ok（纯性能段，语义探针基线即 pass 登记）；
emit-text 检查钉 SA_INLINE 包装与 slow 名。
fail-before 全量 757 passed; 2 failed（新探针 ERR_MSG const
缺失 trap UnknownRegister——test_emit_c 本地 prelude 无
ERR_MSG，checkpoint 已补——加 emit-text 条件假），无 flaky。
手工 pass-after cc -std=c99 -pedantic-errors -Wall -Wextra
零警告 ok，ASan/UBSan（detect_leaks=0）干净 ok。
pass-after 首轮 758 passed; 1 failed（core_http_client_ws
预存 flaky），复跑 759 passed; 0 failed; 0 skipped，无失败名
（总数 759 = 基线 757 + 新探针 + emit-text）。

## 5. 残差

- interior 交替双块仍慢路径（exact miss + memo thrash），
  2-entry memo 未做，登记。
- esc 本体 temp 分配未动；出货旗注释（评估建议 5）未动。
- recv/read cap sentinel 不变（muse 63269）；未知指针洞、
  AGENTS.md deferred、emit_asm 分叉未变；剩余 stub 209 名
  全已裁强符号/不镜像集。
