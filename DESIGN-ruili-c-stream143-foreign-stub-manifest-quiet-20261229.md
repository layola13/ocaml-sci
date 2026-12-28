# DESIGN ruili-c 段143 foreign stub 等价 + manifest 静默（2026-12-29）

依据 muse relay 104940：「段142入账。裁定:foreign
stub补等价不接受新语义;manifest文件保留但
stdout/stderr默认抑制。段143真实现这两项带测试
推报号,多chunk ococ验随后。」基线段142头
f9480d81ef97309899280a758a405217121b7d37。
流式仍 shadow/env 门控,不切默认;多 chunk ococ
验不做(随后);held/SAB/47 类型差不碰。

## probe 全貌(实测,改前)

工具 .tmp/stream143/probe.py(合成形,同源同 stem
prog,默认单文件 vs SA_EMIT_C_STREAM131=1 单
chunk 目录,另 STREAM130 直入;cc -std=c99 -O1
链接+运行)。原始读数 .tmp/stream143/probe.json。

单 chunk foreign(@export 无体)各形,改前:
- i64(rt_add):默认 prog.c 3490B 05196814
  SA_WEAK int64_t rt_add stub+调用 rt_add,链接
  rc0 运行 rc1(fatal stub 诊断);streaming
  3334B f919507d 外部声明 uint64_t sa_rt_add+
  调用 sa_rt_add,链接 rc1 undefined sa_rt_add
  (段142 同读数)。
- void 无参(rt_go):默认 SA_WEAK void rt_go
  stub 链接 rc0 运行 rc1;streaming 声明
  uint64_t sa_rt_go(void)(返回型亦不同:
  ret_c_type uint64_t vs 默认 extern_ret_type
  void)链接 rc1。
- f64(rt_mix):默认 SA_WEAK double rt_mix;
  streaming uint64_t sa_rt_mix(uint64_t) 声明
  与调用实参 double 不符,链接/编译 rc1。
- ptr(rt_ptr(&p,len)->ptr):默认 SA_WEAK
  void* rt_ptr;streaming uint64_t sa_rt_ptr
  声明,链接 rc1。
- fallible(rt_try -> i64!):默认 SA_WEAK
  struct sa_fallible rt_try;streaming 声明
  struct sa_fallible sa_rt_try,链接 rc1。
- 多 foreign(rt_add+rt_sub):默认两 stub;
  streaming 两外部声明,链接 rc1 两 undefined。
- foreign+有体 @export 混排(rt_add 无体+
  rt_mul 有体):默认 stub rt_add + static
  sa_rt_mul;streaming 声明 sa_rt_add + 外部
  链接 sa_rt_mul(无 static),链接 rc1。
- 仅有体 @export(rt_mul):两边链接运行 rc0,
  字节差仅 static 有无(默认 static sa_rt_mul,
  streaming 外部链接),prog.c 3539B vs 3525B。
- foreign 未调用:默认 stub 仍在(3331B);
  streaming 声明被 shrink 剪掉,prog.c 与
  plain 同 3128B 074cb5e8,链接运行 rc0。
- ruled 前缀(sa_std_ws_foo):默认非 fatal
  sentinel stub 运行 rc0;streaming 声明
  sa_sa_std_ws_foo 链接 rc1。
- core 名(sa_print_bytes 无体 @export):两边
  逐字节同 8214B 7351a9c9(foreign 分支本就
  排除 builtin/libc/core),链接运行 rc0。
- plain:逐字节同 3128B 074cb5e8。
- STREAM130 直入单 chunk 与 STREAM131 回退
  产物同形(manifest vm_hwm 抖动外)。

多 chunk(改前,本段不改语义):
- provider 在场(runtime 定义 rt_add + main
  foreign 声明):STREAM130 与 STREAM131 均
  链接 rc0 运行 rc0(rt_add(1,2)=3 校验过)。
- 两引用 chunk+provider:两模式链接运行 rc0。
- 无 provider(main foreign + other 无关
  chunk):两模式链接 rc1 undefined sa_rt_add。
  多 chunk 无默认对应物,foreign 在此是跨
  chunk 引用契约(段130);无 provider 形与
  ococ 全量链接运行一并随后验,本段登记不改。

manifest/stdout/stderr 面(改前):
- streaming 成功:stdout = manifest 字节
  (单 chunk 187-191B,多 chunk 264-727B),
  stderr 一行「build-c stream131: <dir> ->
  <out>」(bin/main.ml:292-301 streaming 分支
  eprintf+print_string manifest);manifest
  文件 stream130_manifest.json(单 chunk)/
  stream131_manifest.json(多 chunk)由
  emit_c_stream130/131_dir 写盘,返回值即
  文件文本。
- 默认成功:stdout 空,stderr 空(单 TU;多
  TU 一行提示段128,bin/main.ml:346 附近)。
- streaming 失败:stderr「error: build-c
  stream131: ...」rc1,无 stdout;此为失败
  诊断,不在抑制范围。

## 裁定实现形

1. foreign stub 等价 = 单 chunk 不激活
   stream130 链接语义。emit_c_stream130_dir
   在 chunk 数恰 1 时不置 stream130_active/
   stream130_foreign(保持 false/[]),于是
   foreign 走默认 extern 面:SA_WEAK stub
   (裸名、extern_ret_type、fatal/ruled
   sentinel 同默认)、调用裸名;有体 @export
   回 static。单 chunk streaming 的 C 产物
   与默认逐字节同(目标形),链接/运行语义
   即默认,不接受新语义。STREAM131 单 chunk
   回退委托同一入口(段141),自动同形。
   理由:另一形(foreign 发 SA_WEAK
   sa_<name> stub)单 chunk 字节仍不同(名/
   返回型面),且多 chunk stream131 union
   同名冲突(weak stub 与 provider 强定义
   同名异文,keep-first 会吞 provider,序
   依赖)须另改 classify/union,属多 chunk
   面,随 ococ 验后再议;本段不 churn 多
   chunk 契约(段130-141 pin 全保留)。
   多 chunk(>=2)foreign 跨 chunk 引用语义
   原样:provider 在场链接运行 rc0(probe
   实测),无 provider 链接 rc1 登记随
   多 chunk ococ 验。
2. manifest 静默:文件保留(内容不变,
   emit_c_stream130/131_dir 写盘与返回值
   不变),bin/main.ml streaming 分支默认不
   再 print manifest 到 stdout、不再 eprintf
   成功行。调试出口 env opt-in:
   SA_EMIT_C_STREAM_VERBOSE,unset/0 抑制
   (默认),1 恢复 stdout manifest+stderr
   成功行两形,其它值响亮 Emit_error exit 2
   (段132 stream_env_mode 同风格,解析器
   Emit_c.stream_verbose_of 单一真相源)。
   解析只在 streaming 分支内、发射前:
   默认路径即使该 env 为 1/非法也逐字节
   不变(stdout/stderr/产物/rc)。失败诊断
   stderr 与 rc 不变。

## 实施计划

1. lib/emit_c.ml:emit_c_stream130_dir 单
   chunk 不激活 linkage(+注释段143);
   stream_verbose_of/stream_verbose 解析器
   (+注释);stream130_active 头注释补单
   chunk 例外。lib/compile.ml diff0。
2. bin/main.ml:仅 streaming 分支
   (292-301 附近)加 verbose 门;默认分支
   一字不动。RESULT 逐文件说明 diff 范围。
3. pin(test/test_sci.ml,紧随 stream142):
   更新 stream141 single_fallback_
   equivalence 的 foreign 断言与 stream142
   gate_foreign_gap(差形定版被本裁定取代,
   改等价断言,名保留或改名在 RESULT 注明);
   新增 stream143 pin:foreign 各形单
   chunk 与默认逐字节同(void/多/混排/
   有体 static)、manifest 文件在且返回值
   等文件文本、verbose 解析器默认关/
   opt-in 开/非法响亮、多 chunk foreign
   原样(provider 声明形+无 stub)。
   stdout/stderr 抑制本体在 bin 层,unit
   pin 覆盖解析器,CLI 面由 gate 工具实测。
4. tools/stream142_gate.py 更新到段143
   口径:compare 断言 streaming 成功
   stdout/stderr 空(363 例)、文件集差恰
   manifest、C 逐字节同;synthetic foreign
   改等价+链接 rc0+运行同默认,加 verbose
   opt-in 恢复形与默认带 verbose env 不变
   形;hello stdout 空。读数落 .tmp/stream143/。
5. 验证:suite 分段(段142 seg 法,67 调用
   恰覆盖一次,非 full 注明,失败逐名);
   478 compare 复跑+hello md5/运行;
   478 mismatch 口径沿段142(sweep/dual
   读数如复跑则报,不复跑注明沿用基线:
   默认产物逐字节不变由 compare 363/363
   与 hello 证明)。单次测试上限 10 分钟。
6. registry change_log 181->182 末条
   stream143-foreign-stub-manifest-quiet
   ruling104940,evidence 行,harness 同步,
   validate/generate 后 check-view/gate
   --expect 23,0,18 复核。
7. RESULT:两项实现、probe/对拍读数、suite
   分段、478 mismatch、hello md5、
   uncovered218、change_log182、流式仍
   shadow 未切默认、剩余缺口只剩多 chunk
   ococ 验(随后,含无 provider foreign 形)。

## 红线

不碰 held(inventory166/169、residual11/21/
24/25、resweep99 收尾)、SAB、47 类型差;
不切流式默认;不做多 chunk ococ 验;不合并
ruili-c;不推送/不发 relay/不改水位/memory,
待 watch 核推回读汇报。
