# DESIGN ruili-sart 段31 跨unit extern声明+ococ194 units链接运行 (2027-01-02)

基线 ruili-sart bb6510eb (stress30)。问题: units373 build-c全过,
cc 335/373, 38件败于const VT初始化器引用跨unit函数未声明
(sa_const_VT_... = {(uint64_t)(uintptr_t)sa_ocaml_fn_...})。

盘点 (Cli.part1/2/7 实证):
- 定义unit: 函数发 static sa_<name>(...) 定义+前置声明。
- 引用unit: @export <name>(...) 声明被当普通extern, 发
  SA_WEAK 弱桩 (raw名, 无sa_前缀), call点用raw名 ->
  跨unit call实际进弱桩 exit(1), 定义的static符号不可见。
  即缺口不止const声明: 跨unit linkage整体未通。
- const VT slot引用 ec_fn_name(slot) = sa_<name>, 本TU
  无定义/声明时cc报错 (38件)。
- main仅runtime.sa一处。helper/prelude状态static per-TU
  (sa_argc_g等), 状态碎片化风险待链接运行实测。

修法 (build-c, sa_ec_d p01/p02):
1. @export声明 (syntax::is_export_decl): 不发弱桩,
   发 extern <ret> sa_<name>(<params>); call点按定义函数
   形发 sa_<name>(slot args) (与has_body同形)。
2. 定义函数去static: 前置声明+定义改外部链接,
   跨unit可解析。单TU程序行为不变, 生成C字节变
   (478抽查行为对照, 逃逸登记)。
3. const VT slot引用本TU未定义函数: 若无sig或sig非
   定义/export, 补 extern uint64_t sa_<name>(); 声明
   (任务口径), 保证const初始化器cc过。
4. 重跑: 38件build-c+cc, 373件全量build-c/cc分片
   (cc 2并行控内存), 链接, --version/--help运行
   对照OCaml shadow (opencode v2.6.6 / DESCRIPTION首行)。
5. 状态碎片化 (argc/argv/helper表static per-TU) 若
   运行暴露, 本段内按实测最小修 (如prelude全局弱定义
   合并), 修不动登记卡点不冒认。
