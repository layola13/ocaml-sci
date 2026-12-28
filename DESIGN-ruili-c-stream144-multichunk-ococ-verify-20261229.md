# DESIGN ruili-c 段144 多 chunk ococ 全量验真（2026-12-29）

依据 muse relay 105022：「段144 多 chunk ococ
验真实现带测试推报号，仍不切默认（streaming
仍 shadow）。」基线段143头
af0183af1b30620c57ac6507ad42e9988bdf7065。
段142/143 剩余缺口唯一项：多 chunk 无默认
对应物，ococ194 units373 全量链接运行未验
（段131 只抽样 cc -c 五份）；段143 登记多
chunk 跨 chunk foreign 引用原样，provider
在场链接运行 rc0、无 provider rc1，随多
chunk ococ 验。held（resweep99、
inventory166/169、residual11/21/24/25）、
SAB、主树 ~/workspace/ocaml-sci 不碰；
不切默认，不合并 ruili-c。

## 输入（盘上亲核）

- units：~/workspace/komodo-c-chain-20261228/
  out/ococ194-lset.units，373 份 .sa，160M，
  无 manifest（段131 同输入）。
- 整 SA：out/ococ194-lset.sa 161854581B，
  extern130（out/ococ-extern-names-lset.txt，
  本段复抽核对）。
- 既有读数（RESULT-komodo-c-chain-20261228
  + 段130/131 RESULT）：默认 build-c 整 SA
  64MiB cap rc1；抬 cap 600s 未完 RSS 约
  4.2GB；STREAM130 发射 373 chunk C
  549030805B 墙钟 282.03s 峰值 291276KB；
  STREAM131 C 534100554B、header 3584226B、
  union490/deduped110331/conflicts 空、
  hooks371、link_order1085、产物1800文件、
  墙钟285.27s 峰值380860KB，抽样 cc 五份
  rc0，全量链接运行未验。
- 机器：4 核，MemAvailable 约 665MB
  （/proc/meminfo 实测），磁盘可用 93G。
  大 C 编译并行度压低（cc 并行 2 起步，
  按峰值调整），staging 只在树内
  .tmp/stream144/（未跟踪，不提交产物）。

## 验真计划（工具 tools/stream144_ococ_gate.py）

可复跑、断点续跑（逐文件 .o 成功标记，
重跑跳过已成者），子命令：

1. emit：SA_EMIT_C_STREAM131=1 build-c
   units 目录 -> .tmp/stream144/out，
   计墙钟/峰值 RSS（ru_maxrss）、stdout/
   stderr 空核（段143 静默）、manifest
   字段（chunk 数/c_bytes/header/union/
   conflicts/hooks/link_order/VmHWM）、
   link_order 逐行文件存在核。
   默认对照：build-c 整 SA（cap rc/原文）、
   build-c units 目录无 env（目录 rc/原文），
   如实记录不冒充。
2. compile：按 link_order 逐文件
   cc -std=c99 -O0 -c（口径明示：-O0 验
   编译/链接/运行面，不宣称 -O1 性能；
   hello 既有 -O1 读数不混），逐文件
   rc/墙钟/.o 字节落 jsonl，失败逐名
   留 stderr 尾。单次调用设时限分批
   （每批 <10 分钟），续跑补齐。
3. symbols：nm 全 .o 未定义/定义集差：
   未满足集逐名（extern130 如何满足：
   core 真定义/weak stub/libc 各归类），
   重复强定义核（链接器亦验）。
   foreign/provider 面：foreign 声明名
   （sa_<name> 跨 chunk）与 provider 定义
   对账；无 provider 形以合成 pin +
   抽掉一个 provider .o 的链接探针核
   rc1 undefined（若全量链接成本允许）。
4. link：cc 全部 .o -lm -lpthread -ldl
   （hello 既有链接口径）-> 二进制，
   rc/墙钟/字节；undefined/duplicate
   逐名登记。
5. run：--version 与 --help（各 timeout
   30s，stdin /dev/null），rc/stdout/
   stderr 原文落盘；若两者皆非最小门，
   以盘上输出为准如实记，不虚报。
6. 若发现真缺陷：最小复现 -> 红 pin ->
   小步修复（冻结面逐文件说明）-> 绿；
   若无缺陷：工具 + 合成 pin 交付，
   lib/bin diff0 明示。

## pin / suite / 478 / registry

- pin stream144（test/test_sci.ml 紧随
  stream143）：合成多 chunk 全链 pin
  （provider+foreign+main 三 chunk
  STREAM131 发射，link_order 文件全在、
  hooks/dispatcher 形、foreign 声明与
  provider 定义对账、无 provider 声明
  无 stub 形），名数以实测为准。
- suite 分段（段143 seg 法：A 四段+
  B+尾，67 调用恰覆盖一次，非 full
  注明，失败逐名）；478 四模式 md5+dual
  与段143 final 对拍、478 全扫 mismatch
  口径同段143（跑了写什么）。
- registry change_log 182->183 末条
  stream144-multichunk-ococ-verify
  ruling105022，evidence 行，harness
  同步，validate/generate 后 check-view/
  gate --expect 23,0,18 复核。
- RESULT：units/链接/运行 rc 与输出、
  extern/provider 读数、默认对照、
  suite/478、uncovered/change_log、
  冻结面 diff、剩余缺口。推送分支
  ruili-c-panic-residual-design 并回读
  同号；不自己发 relay、不改水位。

## 红线

不切默认（streaming 仍 shadow/env 门控）；
不抬 cap 改默认；不碰 held/SAB/47 类型差；
不新克隆仓库；凭证不进参数/日志/文件；
单次测试上限 10 分钟（大编译分批续跑）。
