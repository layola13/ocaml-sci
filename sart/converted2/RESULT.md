# sart 第二轮 RESULT 2026-12-31
ASM链8线程，rattle+.rti，默认不可变+let mut，探针亲测，不冒认全量。
1 syntax 459/459全转，0错，探针exit42。
2 flattener前半2408行转2667行，0错exit42；后半2393行剩余。
3 referee 2193行全量转2808行，8/8探针+9/9负例；syntax/cap_contract stub标注。
4 emit_asm fnctx/Hashtbl定版HashMap，核心约560行转630行探针57项；剩约146000行。
5 emit_builtins普查135852行95.67%模板文本，98.7%可机械变换，全模板132276行整编rc0 0.094s；亲测完成度约1.2%，字节oracle未建。
6 obj_parse 2128行全转2417行，真.rti生成三路过，差分108/109（1处源bug）。
7 obj_encode转1084/2811行，93检查过，单场景与OCaml逐字节一致1448B；剩1727行。
8 CLI约1444/3692行，54/54探针，22 stub标注；剩cache/其他命令/do_test。
下一轮自动继续：flattener后半、emit_op/emit_function接syntax、emit_builtins批量+oracle、obj_encode encode_inst/relax、CLI cache、cap_contract真转。
