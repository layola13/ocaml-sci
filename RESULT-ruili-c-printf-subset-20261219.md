# RESULT ruili-c printf 子集 2026-12-19

基线：ruili-c 头 559d959d27c07d4069050a5cade6c3d66375883b
（已推送远程，全量 847/0），本机 ~/workspace/ocaml-sci，
工作树干净。printf-eval 选项 A 落地（评估推荐，用户令主动）。
探针 scratch ~/workspace/ocaml-sci-tmp/printf-subset/。

## 1. 实现

解释器 dispatch 新增 printf/fflush/putchar/puts（lib/interp.ml
+390 行，含手工整数格式化与上限；评估估 120–200 行，实际
因整数/填充全手工对齐 glibc 而超）：

- 转换 d/i/u/x/X/o/c/s/p/f/F/e/E/g/G/a/A/%%；flags -+ #0'
  （' 分组在 C locale 为 no-op）；width/precision 字面或 *
  （负 width 左对齐、负 precision 视为省略）；长度
  hh/h/l/ll/z/j/t（q=ll），整数按长度截断（默认 int 32 位）。
- 整数手工格式化：precision 零填充、# 前缀（0x/0X/前导 0）、
  %.0d 零值空串、0 flag 与 precision/左对齐互斥、%+u/% u
  无符号不加符号，均对齐 glibc。
- 浮点经 OCaml Printf 同源格式（%a→%h），# 缺小数点时
  补点（%#.0f→"2."、%#.0e→"2.e+00"）；inf/nan 手工
  （%F 为 INF/NAN，OCaml 原生 "infinity" 不用）；符号与
  零填充手工。负零、%.17g、%.3a 差分与 glibc 一致。
- %s/%p 空指针镜像 glibc "(null)"/"(nil)"（%.2s 空→""）；
  %p 印解释器编码指针，地址跨后端不可比（登记）；
  %+p/% p 符号、%08.5p 精度时零填充失效对齐 glibc；
  %% 忽略 width/flags（glibc 同）。
- 格式串与 %s 经块内 NUL 扫描（上限 1 MiB）；@const 块无
  尾 NUL，按解释器 slack 零填充模型块尾即终止。
- 响亮拒（Runtime_error）：%n（永不支持）、位置参数、
  long double %L、宽 %lc/%ls、未知转换、尾 %、空格式串、
  缺参、width/precision >1,000,000、总输出 >16 MiB。
- fflush no-op 返 0；putchar 返字节值；puts 返 len+1
  （glibc 实测），空指针响亮拒（glibc 段错误，安全侧）。
- emit_c libc_externs 补 "puts"：此前 puts 生成弱 stub 与
  stdio.h 原型冲突 cc 失败；现与 printf/putchar/fflush
  同为 libc 直连。fprintf/snprintf 不在内，另裁。

## 2. 探针与差分

新探针两例入 test_sci（interp printf subset 混合转换/
宽度/截断/星号/返回值/putchar/puts/fflush 期望串经 glibc
差分钉住；%n/未知转换响亮拒）。

- fail-before：**848 passed; 1 failed; 0 skipped**，恰
  interp printf subset（unknown extern 'printf'）；响亮拒
  探针因 unknown extern 同为 Runtime_error 而先绿。
- 手工差分：评估 probe.sa 解释器与 build-c 输出一致
  `v=5050 s=hi c=A x=ff f=1.50 %` rc0；边缘 edge.sa
  （inf/INF/nan/-0/%#.0f/%#.0e/%#g/%+u/%5%/(null)/(nil)/
  星号负宽负精度/%.0g/%.3a/puts 返回）解释器与 build-c
  逐字节 diff 一致。响亮拒形手工核：%n/%2$d/%Lf/%ls/
  超宽/尾 % 均 rc1 同文案类。注 %q 为 ll 长度修饰
  （glibc 同），探针 "%q\n" 响亮于未知转换 '\n'。
- pass-after：**849 passed; 0 failed; 0 skipped**，无
  失败名（849 = 基线 847 + 两新探针；tls/pty flaky
  本轮绿；suite 残留已删未提交）。

sweep 唯一 mismatch core_prelude_ondemand 预期转 match
（下轮 resweep 实证，本段未跑 sweep）。

## 3. 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse 裁；
recv sentinel 已裁保不变（63269）；剩余 stub 209 名全已裁集，
待镜像 0。fprintf/snprintf 解释器子集、asm extern stub
三端一致另段定价。%p 地址跨后端不可比已登记。
