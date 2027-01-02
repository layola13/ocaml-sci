# DESIGN ruili-sart 段26：ocaml_reject 19件前端校验对齐 2027-01-02

基线 068a8806（段25 match348/mismatch1/silent0，
ocaml_reject_sart_run16 + ocaml_reject_sart_cc_fail3）。

## 逐件分类（OCaml拒绝原因，diff25 jsonl亲核）

1. multi-word operand 6件（50e77d/412f0c/e1800c/
   9e38c4/ffaea7/0691e0）：OCaml flattener
   parse_value_atom 对含空格/tab的atom响亮
   ForbiddenSyntax（cast/borrow形在parse_value先剥，
   多词atom永不合法，防typo指令/infix静默变
   Text_lit指针）。sart parse_value_atom缺此检，
   落Text_lit放行。可修：同位置同口径加检。
2. repeat越界 6件（e2a416 count<0、4f0c0f/f3472a/
   6e2755 byte>255、ec3ed6/06da46 count>1073741824）：
   OCaml @const repeat: 解析期三检（count>=0、
   count<=1073741824、byte 0..255）。sart p05
   repeat分支无检，负count/大byte静默、超大count
   生成巨型BSS致cc链接失败。可修：同三检同文案。
3. C symbol碰撞 2件cc_fail（2093e0 @extern sa_panic
   撞prelude helper、c3477c @extern sa_foo撞defined
   @foo的sa_foo）：OCaml emit_c emitted_symbols
   （helper清单+非libc extern C名+defined fn名+
   const名）查重响亮拒绝。sart无检，生成C重复定义
   cc才爆。可修：ec_emit_module入口同口径查重
   （prelude常发helper名+非libc extern+defined+
   const），Err同文案。
4. tracked types冲突 5件（1fb686/44294c/dea6f3 zext、
   55a837 shr、c4540e variadic extra）：OCaml emit_c
   分支合并处tracked type冲突无单一mask/实参形
   正确，响亮拒绝。sart无tracked-type面（全槽
   uint64传递），对齐需新建类型追踪+合并冲突判定，
   动前端/emit语义大。登记待裁决，本段不擅改。

预期：ocaml_reject 19->5（tracked types），
both_reject 96->110，match348不变。
风险：multi-word检可能误杀合法多词形（cast已剥、
字符串字面量以引号开头先行返回，478重跑核迁移）；
symbol查重清单过宽误杀（只查常发prelude+三类
用户符号，不查shard内部名）。
