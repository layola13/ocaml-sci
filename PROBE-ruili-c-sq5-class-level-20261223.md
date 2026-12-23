# PROBE ruili-c SQ5 类级覆盖（2026-12-23）

依据 muse relay 85892「裁:PQ7 heap帽评估先行;TLS FQ
按序;SQ5类级覆盖;PQ8维持登记。——muse」。PQ7/TLS FQ
已落地（基线 66f5a0455d8d7d8c44a4a4d06a97a22350369b18，
suite1541/0，登记 28/0/13，change_log38），本段按序
SQ5，PQ8 维持登记不动。不碰 held（残项11/21/24/25、
inventory166/169、resweep99、ococ hello、27 备份、
SAB）。全本机，不分配 27。

## SQ5 盘上定义（现读）

- skeleton DESIGN §9 SQ5：「SG2 panic101
  applicability 缺省仅检索、核对裁定覆盖后明示（荐）/
  直接类级（误吞面，违 NQ2 默认，不荐）」。
- KF-PAN-01（B 层，class=panic101，key_type=
  class-rule，key=panic101，status=登记等价）现
  applicability=仅检索，gaps=[「SG2 applicability
  缺省仅检索,类级覆盖未明示(SQ5)」]，ruling
  dispatch83159/ruling83211，无 class_level_coverage。
- 裁定覆盖原文：panic-residual-closure DESIGN
  （83159 派/83211 PQ 全按荐）101 细节登记等价类：
  interp 细节后缀 `(block %d @ %Ld + %d)` 为可选诊断
  后缀，emit_c/ASM 规范文 `memory access out of
  bounds`，sweep/pin 按「规范前缀 + 可选细节后缀」
  归一。85892「SQ5类级覆盖」为明示裁定。
- 待裁清单既有荐（tryop RESULT §待裁4）：「问
  panic101 等价类是否明示类级覆盖（荐明示，consumer
  判定面随之扩，须负形探针同段）」。
- N-E1 期望：新 hash 落前缀+可选后缀形，仅当适用
  范围明示类级且裁定覆盖类级才可归一；否则
  V-NONORM。V2-4 机检：applicability=类级须
  ruling.class_level_coverage=true。

## 真实形（lib 现读）

- interp：lib/interp.ml Panic_exn(101,
  "memory access out of bounds (block %d @ %Ld + %d)")
  （另 3 处固定宽度后缀形），run_module 打印
  `PANIC: code=%d %s\n`，rc=128+(101&0x7F)=229。
- emit_c：lib/emit_c.ml sa_panic case101 msg=
  "memory access out of bounds"，sa_panic_user 打印
  `PANIC: code=101 <msg>\n`，exit 229。
- 登记表现 shapes 为占位文（rc null/wait panic101/
  stderr「规范文前缀+可选细节后缀」），与真实形
  rc229/实文对不上——类级明示须同步登记真实形，
  否则 consumer 真实形永不命中。

## probe（17 形，before）

脚本 .tmp/sq5/probe.py（判定只经 lookup_one +
consumer.judge），证据
known-fork-registry-sq5-evidence-20261223.jsonl
before 18 行（17 形+summary）。

- 正形 P1-P5（新 hash via class-shape 真实形/
  consumer 无 via 真实形/双端无后缀/类键/负 off
  后缀）：before 全 V-NONORM（仅检索不归一/
  consumer 未命中）——fail-before 锁。
- 负形 N1-N10（前缀异/code102/一端 rc0/stdout
  分叉/后缀垃圾/emit_c 带后缀/rc228/双端 rc0/
  consumer code105/consumer stdout 分叉）：before
  全 V-NONORM，after 须仍 V-NONORM。
- N11 盲吞探针：内存副本翻 applicability=类级+
  coverage=true 后喂全垃圾形（rc1/2、stdout x/y、
  stderr whatever/other）→ 现 lookup_one
  class-shape 兜底不查形直接「归一-登记等价」。
  这是翻类级前必须修的静默吞面：类级归一只许
  落类形（N-E1），不许盲吞。
- N12：类级无 coverage 标注 validate V-REJECT
  （V2-4 在位）。
- before 读数：17 形 normalized1（仅 N11 盲吞）、
  expect_after_match11、silent_total0。

## 实施口径（本段）

1. lookup_one 类级路径查形：class-shape 兜底与
   consumer 自动类识别均须逐端核 rc/wait/stdout
   双端同/stderr 规范前缀+后缀形（interp 后缀只许
   ` (block <int> @ <int> + <int>)`，emit_c 只许
   规范文整行），不落类形 V-NONORM 未解释。
2. consumer 判定面扩：hash 键新例双端落 panic101
   类形时自动按类级规则判定（corpus_runner 不设
   via/class，现永不命中）；已登记 hash 形变不被
   类规则兜底（N-E2，键命中路径优先不变）。
3. 登记表：KF-PAN-01 applicability=类级、
   ruling.class_level_coverage=true +
   class_level_ruling_relay=85892、shapes 改真实形
   rc229/实文、gaps 去 SG2 换残差明列、
   change_log 追加，视图重生成。
4. harness S6/T6/U6 中仅检索定版断言（P-S3/P-S5
   面三/N-E1/P-T4/P-T4-负形2/N-D2 正例注/U6 锚）
   随 SQ5 更新为类级双面（正形归一+负形不归一），
   change_log 锚 38→39。
5. lib 零改；pin=probe 17 形 after exact 单独跑，
   再 full suite；478 口径 RESULT 明列。
