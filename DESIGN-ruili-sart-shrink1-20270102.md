# DESIGN ruili-sart 移植段1：shrink shard 可达闭包（2027-01-02）

用户令：ocaml 暂停先推送、用 rattle+.rti 重构、按 BEAR 基座继续、
建自己分支。基线 RESULT-sart-baseline-20270102（ruili-sart 4081b73）。

## 盘点（build-c 现状）

- 入口 app/glue/p06.rt do_build_c_cmd：--shrink/--constpool flag 与
  SA_EMIT_C_SHRINK/SA_EMIT_C_CONSTPOOL env 已解析（ec_opt_on，
  命名与 OCaml 对齐），但注释明说 no-op，未传入 ec_emit_module。
- ec_emit_module（sa_ec_d/p02.rt）：EC_PRELUDE + 前向声明 +
  ec_helpers_a..ac 共 29 个 extern shard helpers **无条件全发** +
  extern/builtin/weak stub + consts + 函数体 + main。
  helpers 是 expand_t(id) 压缩文本表，无 registry 元数据。
- hello C 构成（493,908B）：prelude 3,269B + 29 shard 约
  490,005B（99.2%）+ builtin/const/main 约 634B。
  OCaml 版 35,049B 靠 shrink（-45.60%）+ registry-only blocklist
  只发可达 helper。sart 侧差距几乎全在无条件 shard。
- constpool：sart 无实现，consts 逐个发射；hello 仅 1 个 const，
  本段不做，登记后续。

## 方案（最小闭环）

shard 级可达闭包，shrink 默认开（对齐 OCaml），逃逸
--shrink=0/--no-shrink/SA_EMIT_C_SHRINK=0 关时全发、
与改前 byte-identical。

1. ec_emit_module(m, shrink)：先拼非 helper 文本 rest
   （extern/builtin/unknown/consts/函数/main）与 head
   （prelude+前向声明），顺序不变：head + shards + rest。
2. 种子 token = head+rest 中 sa_/SA_ 命名空间标识符
   （通用 C 词每 shard 都有，纳入会全保留，实测修正）。shard 入选条件：shard 文本中出现任一已需 token
   （保守：引用即入选，不只定义处，假阳性只多发不多删）。
3. 闭包迭代：入选 shard 的全部 token 加入已需集，重复至不动点。
   跨 shard 依赖（后 shard 用前 shard helper）由此覆盖；
   宏/拼接生成的符号名不在文本中是已知风险，靠 examples +
   cc 编译验证兜底，登记 RESULT。
4. glue 把已解析的 shrink 值传入；constpool 仍 no-op 登记。

预期：hello/fib/vtable 无 shard callee，29 shard 全剪，
C 约 493,908B -> 约 4KB 量级；引用 sa_std extern 的模块
按闭包保留相关 shard。

## 验证门

- shrink 关：hello C 与基线 md5 一致（byte-identical）。
- shrink 开：hello/fib/vtable build-c rc0、cc -O2 rc0、
  运行输出正确；字节数前后对照。
- 478/541 语料仓内未随附，不冒认。
