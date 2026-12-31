# sart 第七轮 线程8/8 obj_encode 缺口 x87/本地标签 + dynamic/object/runtime 接全部 builtins 差分（2026-12-31）

帮助对象：我自己后端。结论：**全部 builtins（9641..145492）接进
四姿态整链，16 样本 × whole/dynamic/object/runtime 整 .s 与
OCaml 原版逐字节全等（64/64，含 mega 门 996,368B、tail 家族
dynamic 1,270,853B、tui、stub loop）；obj_encode 补齐 x87 全族
+ 数字本地标签 `1:`/`1f`/`1b` + 模板普查缺口（clc/cpuid/aes/
SSE2 整数/shift/loop/rep movsd），此前直出 .o 被拒的
b4（fchs）、b5（jz 1f）、b6/gate_v2/tail（mega+clc+1f）、
math（fsin）现全部直出成功。门禁 119/119 PASS（gate.py）。**
未 push，sart-wt 只读未改（git status 空），bob/sci 未碰，
样本自写/继承自写。app.rt 171,781 行，rattle 编译 ~1.7s，
bin/sa 6,180,760B，0 错误。口径
`SA_NO_INLINE=1 SA_NO_CONSTPROP=1 SA_DCE=no`（inline/constprop/
dce 默认口径归其他线）；oracle /tmp/sart-r4t6-ocaml，
lib/+bin/ 与 sart-wt `diff -rq` 空（gate 内复验）。

## 拼装（基 r6t8 四姿态+interp，换新件）

- builtins：prelude 换 r6t5 超集 Env（含 batch7 ecdsa 门，
  Sig 加 kind/fid 供 stub loop）；源序插入 batch1+2、batch3、
  batch4、batch5、mega 空档（r6t1，含 dtls helper）、batch6、
  batch7 helpers（r6t2 prelude，owned-String 适配）+ external
  generated（r4t8，模板 const Tnnnn→TXnnnn 避 batch1+2 碰撞）
  + batch7（ENCLOSING_UNDEF 改名避 batch6 碰撞）。glue 源序
  emit_batch1..5 → emit_mega_gap → emit_batch6 →
  emit_batch7 返回 tui_needed；tail_asm 按 tui_needed 条件化
  tui 槽位（r6t8 尾模板无条件带槽位、注释称省略，实测与
  oracle 差 2 行，本轮修）；头行改回 ocaml-sci 保字节等价。
- emit_function 换 r6t5 版（Alloc 臂+融合窥孔）：fib/args8
  delta 162/81B→0，alloc 不再 SIGILL。
- interp 回归：run hello、test 2/2 正常（手工验）。

## obj_encode/obj_parse 缺口补齐

- x87 无操作数族：fchs/fabs/ftst/fxam/fnop/f2xm1/fxtract/
  fprem1/fdecstp/fincstp/fprem/fyl2xp1/fsincos/frndint/
  fscale/fsin/fcos/fucompp/fcompp/fninit/fnclex/finit/fclex/
  fwait/wait（emit 实际用 fchs/f2xm1/fscale/frndint/fsin/
  fcos/finit/fxch，其余补全）。
- x87 st(i) 族：fxch/fcom/fcomp/fucom/fucomp/ffree/ffreep
  （裸形=st(1)）、fcomi/fucomi/fcomip/fucomip、fcmov* 八形；
  算术补 fsubr/fdivr/fsubrp/fdivrp + 单 st(i) 形；
  fld/fstp tbyte、fild/fist/fistp 16 位、fi* 整数算术 mem、
  fldcw/fnstcw/fstcw/fnstsw/fstsw（含 ax 形）、fldenv/
  fnstenv/fstenv/frstor/fnsave/fsave、fbld/fbstp；
  obj_parse 加 `tbyte ptr`→80、裸 `st`、助记符白名单
  157→295。
- **裸 fsubp/fdivp 编码修正**：旧码（及 OCaml）发 DE E1/F1，
  GNU as intel 裸 fsubp/fdivp = DE E9/F9（E1/F1 是
  fsubrp/fdivrp）；模板有裸 fdivp 一处。此为与 oracle
  encode 的有意分歧，as 为裁判。
- 数字本地标签：obj_parse parse_fold 入口文本重写——`N:`
  定义→唯一 `.LnumN_<seq>:`，`Nf`/`Nb` 按字节位置解析最近
  后/前定义（GAS 语义），引号/# 注释逐字保留，未定义引用
  原样留给 parser 响亮拒绝（负控 9f 验），无数字定义时
  输入不变。限制：structured sink 路径不经此重写（本链
  emit-obj 走文本路径）；同行 `1: jmp 1b` 可，`jmp 1f; 1:`
  同行前向按位置亦可。
- 模板普查缺口（mega/tail 直出必需）：clc/stc/cmc/cli/sti/
  cpuid、aesenc/aesenclast/aesdec/aesdeclast/aesimc/
  aeskeygenassist、pshufb/pmulld/pclmulqdq、SSE2 整数
  pand/pandn/por/pxor/padd*/psub*/pmullw/pmulhw/pcmpeq*/
  pcmpgt*/pack*/punpck*、shift psllw/psrlw/psraw/pslld/
  psrld/psrad/psllq/psrlq/pslldq/psrldq（reg+imm 两形）、
  loop/loope/loopne/jrcxz（rel8-only fixup kind100，外标
  响亮拒）、rep movsd/stosd/lodsd/scasd/cmpsd 字符串 d 形
  （movsd 字符串/SSE 按操作数消歧）。

## 亲测（gate.py → logs/gate.log，119 PASS / 0 FAIL）

- .s 矩阵 64/64 逐字节全等 + object --crate 全等。样本含
  hello/fib/args8/alloc/b4/b5/b6/gate_v2/modify/defined_
  suppress/tui/tail_families（ws/pg/mysql/bcrypt/keyring/
  fs_bulk/quic/ts/dlcodec/ssh/dtls）/math_x87/stub_extern/
  unit/vt。dynamic hello 57,745B、runtime hello 73,033B
  （r5t8 时 dynamic 差 batch2+ 约 27KB、runtime 差约 27KB，
  现全等）。
- emit-obj whole/object 32 格：OCaml encode（SA_NO_REL8=1，
  本链无 relax_text）接受的 25 格 .o 逐字节全等；OCaml 拒
  的 6 格（b4/b5/b6/gate_v2/tail/math whole）与 GNU as
  反汇编语义全等（助记符+操作数，分支目标/rip 归一，
  因 as relax 分支而本链不 relax，.text 字节合法不同；
  残差仅 .text 内嵌表数据解码 1–3 条，gate 量化打印）；
  defined_suppress whole 两边同拒（oracle .s 本身引用未
  定义 .Lsa_fmt_core，ld 亦失败——样本仅供 .s 抑制差分）。
- x87/数字标签语料（samples/x87_corpus.s，182 指令）探针
  encode 与 GNU as 反汇编逐条全等；OCaml encode 拒语料
  （缺口证明）。负控：未定义 9f 拒、变异检出。
- 链接运行：whole hello/fib/alloc/math/b4/tui/stub、
  dynamic pie hello、object+runtime unit、object-enc+
  runtime unit 全 rc0 输出对。（b5 运行崩溃 oracle 同崩，
  样本调用参数非法，非编码问题，已剔出运行集。）

## 剩余

1. relax_text 未转（obj_encode .o 比 OCaml relax 开大：
   hello 28,456B vs relax 后约 27.5KB）；接上后 emit-obj
   可与 oracle 默认口径逐字节比。
2. inline/constprop/DCE 默认口径、--strip、float offload、
   cache/fork 接本链（其他线件已备，未拼）；extern 族
   interp 余量同 r6t8。
3. sink 路径数字标签重写未接（见上限制）。

复现：`python3 build.py && python3 gate.py`
（oracle 复用 /tmp/sart-r4t6-ocaml；/tmp 已满，产物在 diff/）。
