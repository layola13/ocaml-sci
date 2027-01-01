# sart 优化轮整合（2027-01-01，线2/3/4/5/6 拼装）

帮助对象：BEAR 自己后端。结论：**五线全部拼入整合基座
（12,245,824B）成单 bin 10,444,464B（−1,801,360，
−14.7%，sha256 16ffb464…）；canonical layout3 再生
210 .rt/17 crate/max 933 行（超 1000 行 0 件），冷编
17/17、bin 10,841,600B、hot/hot_sla/hot_wasm 与 cold
sha 全等（f18c9897…）。541+run+C/JS/WASM+sla 全门复跑
无新真差（见下）。** 隔离目录 `sart-integrate2-20270101/`；
bob/sci 未编译未运行；rattle 只传预编译 .rti 根。
线1 热编、线7 整栈（缺 komodo 样本）未拼（父级口径）；
线8 全门清单已按本轮复跑更新（见门表）。

## 拼装（基座 = sart-integrate-20270101/work 拷贝）

链序：`tpl(dedent(stream(parse(perf23(intern(name(
errno(cap(mem(coalesce(…)))))))))))`。

| 线 | 拼入 | 冲突/适配 |
|---|---|---|
| 2 流式 emit | `work/stream_patch.py`（243）+ 接线，dedent 内、parse 外 | canonical split3 的 items.py 不认 impl 项，EmitSink impl 被丢（冷编 62 错）→ items.py 补 IMPL_RE（impl 项归 cli），重跑 split3 后冷编过 |
| 3 模板压缩 | `work/tpl_patch.py`（640）+ 接线，链最外层（dedent 后） | blob 进 util，regen 切分无碍；app.rt 279,651→133,452 行，layout3 件数 411→210 |
| 4 WASM 清零 | src_t4 25/27/28/33 改 + 34–37 新增 frag（933/927/920/446）+ wasm_patch 拼接表 + perf23 intern 正则锚点 | 无冲突；WASM 输出全变（helper 表长大），diff541 wasm 探针 60/60 diff 为预期 |
| 5 for+continue | src_sla 52/53/54/55/57/60/65 七件逐字替换 | 无冲突 |
| 6 内存 intern | `work/name_patch.py`（633）+ 接线，intern 内、errno/cap 外（其原口径；基座为 memory-fix，src 差为旧基座差不带入） | **perf23 两锚点适配 post-name 形态**：1b Op 头 `target_ty: target_ty_code`+owned shadow、2b copies.push `String::from(src)`；其余锚点全过，name sites expr51/pat144/wild28 与线6 同数 |

bin 账：12,245,824 → 10,444,464。线3 单独 −2,333,568、
线4 单独 +550,720、线2 +8,736、线5 +4,960，余为线6
intern 与对齐/交互（不逐项冒认）。

## 全门复跑（单 bin 亲测，logs/）

| 门 | 结果 | 对照 |
|---|---|---|
| 541 check/build-asm | **541/541、.s 417/454**（corpus.py） | 与基座逐项同数；37 .s 差 = 24 float-fmt + 13 分配（线8 归因） |
| diff541 vs 基座 | check **541/541**、build-asm **541/541**、C 探针 60/60、JS 60/60、WASM 60 diff（预期，helper 表） | 线3 口径 |
| run-diff 341 | 331/341，10 差全 oracle 侧（16/17 tree-sitter abort、209/234/262/294/656/661/664 oracle 超时 sart ok、700 argv 路径），**真差 0** | 线8 336/341，差集为 oracle 超时漂移 |
| WASM 738 zero-stub | run_diff **7**（616/617/640/641/648/661/662）、run_same 584、sart_only 46、invalid 0 | 与线4 逐项同数同清单，全 oracle 侧 |
| C 541 fresh | run_diff 19、run_same 410、both_fail 89、both_cc_fail 20、CLI 10/10，mine_c_total 226,799,074 | 与线4 逐项同数；差集 234→236 超时漂移 |
| JS 541 | run_diff 17、run_same 351、stub_extern 26、CLI 14/14、samples 10/10、JS 字节 10,839,743 | 字节与线4 逐字同；16/17 oracle 不再 abort、265 oracle rc 漂移 1→0，JS 侧不变 |
| sla 门 | **63/63** | 线5 同 |
| for+continue 探针 | **24/24**（基座 11/24 build 失败）；fuzz fam29 25/25、fam33 25/25 五路全等 | 线5 同 |
| canonical bin 541 | check **541/541**、build rc/stderr/stdout 541/541、.s 417/454（差集 seq 与单 bin 同） | gate541_proxy |

内存斜率抽测（grad 2000/4000/8000，中位 5，rss2.py）：
check 5.99→**5.26**（oracle 5.21）、run 5.98→**5.26**
（oracle 5.43）、build-asm 基座 6.12（双峰低档，线2
口径 reps≥9 为 7.36）→单 bin **5.17**/canonical 5.77
（oracle 6.96）。n8000 RSS check 51.9→45.8MiB、
build 58.5→49.5MiB。速度同场不回退（CPU 只认相对）。

## canonical 再生

regen（999 行）→ split → split3（items.py impl 修复后）：
layout3 **210 .rt / 17 crate / max 933 行**
（sa_interp/interp/p42.rt），超帽 0。冷编 **17/17**
（12.9s 墙），bin sa-cold **10,841,600B** sha f18c9897…；
hot/hot_sla/hot_wasm 与 cold sha 全等。landing/ 已备
仓内落地形：`sart/canonical/src`（210 件）+
`items.py`（impl 修复）+ 本文档作
`sart/INTEGRATION-20270101.md` 更新；其余 canonical
工具文件不变。

## 未证/边界

- 线1 热编卡风险、线7 整栈 ococ（缺 komodo 当前整栈
  SA 样本）、Chrome/stage1：未验（父级口径/缺样本）。
- JS stub_extern 26、C emit 体积、seq521 ASM segfault、
  WASM compress stored-only 等线4 限制原样保留。
- stream rename 语义差（符号链接/权限、kill -9 残 tmp）
  线2 已标注，未改。
- 推 sart 正支/tag/GitHub Actions：见父级报告（远端
  sart=b5613c6、CI run 53079624888 绿已回读；新推需
  隔离克隆放行）。

## 复现

```bash
cd ~/workspace/bear-ocaml/sart-integrate2-20270101/work
python3 build.py && python3 corpus.py && python3 gate_sla.py
cd .. && python3 diff541.py && python3 test_fix.py \
  && python3 replay29.py && python3 wasm_diff.py 0:738
cd work && python3 gate_c.py && python3 gate_js.py
cd ../canonical && python3 regen.py && python3 split.py \
  && python3 split3.py && python3 build.py
```
