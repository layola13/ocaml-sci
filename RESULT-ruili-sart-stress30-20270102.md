# RESULT ruili-sart stress30 大SA压力测试 (2027-01-02)

基线: ruili-sart 942105a5, sa-cold bin 11,663,888B (rattle+.rti冷编)。
样本: komodo链 ococ194 SA 本地在 ~/workspace/komodo-c-chain-20261228/out/
- 整文件 ococ-asm.sa 161,854,771B; units 373件合计166,895,507B, 最大件2,227,077B。

## 整文件路径
- 默认: rc1 立即拒绝, 161,854,771 > 67,108,864 (64MiB) SA_MAX_SOURCE_BYTES cap, 与OCaml默认链同cap。
- SA_MAX_SOURCE_BYTES=268435456 抬cap: build-c rc0, wall 468.38s, maxrss 2,670.5MiB, user462s单核,
  生成C 624,005,897B。超线性: 整文件468s vs units分片build-c合计远低(见下)。
- cc -O0 -c 整C: 68.31s后OOM killed, maxrss 5,894.9MiB (本机8GB), 未出.o, 更未链接/运行。
  整TU路径在本机不可交付, 与OCaml segment145结论一致(默认whole-SA 64MiB cap, shadow分片)。

## units分片路径 (373件, build-c 4并行 + cc -O0 -w -c 2并行)
- build-c: 373/373 rc0, 生成C合计655,607,128B, 最大件Cli.part6.c 7,576,460B。
  最大SA件Catalog_marshal.sa(2.23MB)单件0.24s/33.5MiB。
- cc: 335/373 过, .o合计212,658,360B; 38件失败, 全为跨unit VT const引用未声明:
  例 Cli.part7.c:1673 sa_const_VT_...[] = {(uint64_t)(uintptr_t)sa_ocaml_fn_...}
  引用函数定义在另一unit, 本TU无extern声明。失败件集中 Cli.part1-7/Codemode_exec/
  Config_load/Generate_ops.part2/Runner_provider/Server_gap/Server_handlers/
  Tui_app.part1-7/Tui_dialog.part2/Tui_message/Tui_pixel/Tui_wiring/Unicode_norm。
- 两阶段总wall 558.62s (含cc), maxrss 397.2MiB。未链接, --version/--help未跑通:
  38件cc失败先于链接, 与OCaml shadow units373 rc0的差距在此一处。
- 修法候选(下一段): build-c对const初始化器引用但本TU未定义的sa_函数发extern声明,
  对齐OCaml multi-TU口径; 修后重跑38件+链接+--version/--help。

## 对照OCaml shadow (segment145)
- OCaml: provider units373 --version/--help rc0 (shadow), 默认whole-SA仍64MiB cap。
- sart: cap行为一致; 整文件抬cap可emit但468s/2.67GiB且cc OOM; 分片build-c全过、
  cc 335/373, 差跨unit extern声明一处。未冒认--version跑通。
