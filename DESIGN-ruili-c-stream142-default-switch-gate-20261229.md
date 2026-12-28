# DESIGN ruili-c 段142 切默认门禁证据包（2026-12-29）

依据 muse relay 104873：「段141入账,清单归零。
裁定:暂不切默认。段142做切默认门禁证据包:
streaming与默认全语料逐字节对拍+478+hello+
耗时,缺口逐名列,推后报号。」基线段141头
2a73ce153e2e3afd531dd792cb509fa89c9877d3。
只出证据,不切默认,流式仍 shadow/env 门控,
默认行为零变化,不改语义。

## 入口与口径（现读）

- 默认：bin/main.ml do_build_c 无 stream env
  时 load_and_verify 单文件,emit_c_files_opt
  (shrink/constpool 默认开) multi-TU 默认
  (段128,cap256/shard,单 shard 写单文件),
  产物落 -o 同目录,成功 stdout 空(多 TU 时
  stderr 一行提示),目录输入响亮。
- streaming：SA_EMIT_C_STREAM131=1(段132
  stream_env_mode 契约,双开 131 胜)时输入须
  chunk 目录,emit_c_stream131_dir;单 chunk
  回退段130 形(段141 定版):<stem>.c(+TU
  shard/header/tu manifest)+
  stream130_manifest.json,stdout=manifest
  字节,stderr 一行。STREAM130 直入同形。
- 故「切默认」的可比面 = 单文件默认 vs 单
  chunk 目录 streaming(同源同 stem prog)。
  多 chunk 无默认对应物(默认目录响亮),
  其等价面已由段130-141 pin/合成核覆盖,
  本段只登记为门禁缺口,不冒充对拍。
- 语料口径:478 = .tmp/corpus478/corpus.json
  475 例 + examples/{hello,fib,vtable}.sa
  3 例(段141 corpus141.py/sweep478.py 同
  口径)。fam_aligned 94388/94606
  uncovered218 是同一 478 逃生模式 dual
  报告的族对齐读数,非另一套语料;本段
  复跑四模式 dual 复核该读数不变。
- 478 回归口径同段141:interp vs 默认 C
  cc 运行,match/mismatch0/emit_reject/
  match_stub/stub_surface/timeout 分开报,
  timeout 单跑 30s 复核有效口径。

## probe（实测 5 形）

- hello/plain:默认 prog.c 与 streaming
  prog.c 逐字节同(hello md5 c522e7de 同
  段141),streaming 多 stream130_
  manifest.json 一份,stdout 多 manifest。
- foreign(@export rt_add 无体):默认发
  SA_WEAK stub(rt_add,unimplemented
  extern 诊断+exit1)且调用 rt_add;
  streaming 发外部声明 uint64_t
  sa_rt_add(...)且调用 sa_rt_add
  (段130/141 登记语义)。C 字节不同,
  且链接面不同:streaming 需外部提供
  sa_rt_add,否则链接失败。切默认若直
  路由,此形行为/链接面改变,是门禁
  头号缺口,须裁定接受或先补 stub 等价。
- 分片(300 export worker 可达):默认与
  streaming 6 份产物(prog.c+2 shard+
  2 header+tu manifest)逐字节全同,
  streaming 仅多 stream130_manifest。
  语料 478 内无分片例(363 可发射全单
  文件,段141 产物核),分片等价靠合成形。
- 拒绝形 3 例(ForbiddenSyntax):两边
  rc1、stderr 原文同、streaming 无产物
  目录。拒绝面等价待全语料逐名核。

## 实施计划

1. tools/stream142_gate.py 可复跑工具:
   compare(478 全量逐字节对拍,分类
   both_reject/identical_c/c_diff/
   rc_mismatch/extra_missing,缺口逐名
   hash+name+文件+md5+字节差+首差行+
   foreign-stub 分类;c_diff 例另做
   cc -c 与链接对照)、hello(默认/
   streaming md5+cc 运行)、timing
   (同机串行 3 轮交替序,逐例耗时
   落盘,总/中位/比值)、synthetic
   (分片/foreign/plain/拒绝/多 chunk
   无默认对应物登记)。原始读数 JSONL
   落 .tmp/stream142/。
2. pin stream142 5 名入 test/test_sci.ml
   (紧随 stream141):gate_identical_
   file_set(文件集差恰 manifest 一份)、
   gate_foreign_gap(foreign 差形定版:
   默认 stub vs streaming 外部声明)、
   gate_sharded_identical(300 export
   分片文件集+字节同除 manifest)、
   gate_reject_parity(坏源两边响亮无
   产物)、gate_default_off(env 关
   Stream_off 且默认产物无 manifest 面)。
   冻结面 bin/main.ml、lib/compile.ml、
   lib/emit_c.ml 全部 diff0(只加工具+
   pin+registry/evidence+RESULT)。
3. 478 全扫(sweep 口径)+四模式 dual
   复核 fam/uncovered+hello+耗时,
   suite 分段(A 四段+B+尾,67 调用
   恰覆盖一次,沿段141 seg 脚本法)。
4. registry change_log 180->181 末条
   stream142-default-switch-gate
   ruling104873,evidence 逐行,
   harness 同步,validate/gate 复核。
5. RESULT 写门禁结论:过/不过/缺什么
   逐名清单,不自切默认。

## 缺口预登记（RESULT 逐名定版）

- foreign stub 语义差(语料内例数待全量
  对拍逐名列)。
- 产物集差:streaming 多 manifest 文件+
  stdout manifest+stderr 行,切默认须
  裁定是否保留该面。
- 多 chunk 无默认对应物;ococ194 units
  373 chunk 全量链接运行未验(段131
  登记,源不在本树,本段不复跑)。
- 语料无分片例;fam_uncovered218 不变;
  47 类型差待 BEAR;刀五未做。
- held(inventory166/169、residual11/
  21/24/25、resweep99)与 SAB 不碰。
