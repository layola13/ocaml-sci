# RESULT ruili-c snprintf/sprintf 子集 2026-12-19

基线：ruili-c 头 4826bd62649f03957c844688138b1d324bbc4f50
（已推送远程，全量 852/0），本机 ~/workspace/ocaml-sci，
工作树干净。fprintf-eval 选项 A+A+ 落地（评估推荐，
用户令主动）。探针 scratch
~/workspace/ocaml-sci-tmp/snprintf-subset/。

## 1. 实现

格式化核抽出：interp_printf 改 interp_format ~name ~fmt_idx
（lib/interp.ml，错误文案带调用名），返回字符串；printf
分支改调核后 stdout 写出，语义不变。新增 interp_snprintf
写回（约 40 行）+ dispatch snprintf/sprintf 两分支：

- snprintf 截断至 n-1、恒写尾 NUL（n>0）、返回 would-be
  长度（glibc 口径）；n=1 只写 NUL；n=0 不写、buf 可空
  （glibc 镜像）；负 n 按 size_t 巨值不截断。
- sprintf 同核无界写回，总输出 >16 MiB 响亮拒封顶
  （核内上限继承）；emit_c libc 直连集补 "sprintf" 一名，
  修此前弱 stub 与 stdio.h 原型冲突 cc 失败（同 puts 旧形）。
- 先格式化成串后写回，fmt/%s 与 buf 别名天然安全
  （glibc 别名 UB，解释器更强，登记；手工 alias 形
  sprintf/snprintf 自引用 %s 双行一致）。
- 响亮拒（Runtime_error，安全侧）：buf 空且有写待发
  （glibc 段错误，同 puts 空指针先例）、写域（实际写长
  +尾 NUL）越目的地块尾（glibc 堆溢出；合法程序 buf
  必 alloc 足够，块内偏移按剩余长计）、buf 非指针/越界；
  %n/位置参数/长双精度/宽 c/s/未知转换等响亮拒集随核
  继承，文案带 snprintf/sprintf 名。
- fprintf 保登记不做：FILE* 无合法来源，随文件模型另裁
  （fprintf-eval 选项 B 不推荐单独做）。

## 2. 探针与差分

新探针两例入 test_sci（interp snprintf subset：全写/
截断 n=6/n=1/n=0 空 buf/sprintf/%c 内嵌 NUL 字节回读，
期望串经 glibc 差分钉住；interp snprintf loud：空 buf
n>0、snprintf/sprintf %n、写越块尾四形响亮拒）。

- 手工 fail-before：probe.sa 解释器 unknown extern
  'snprintf' rc1；build-c cc 失败（sprintf 弱 stub 与
  stdio.h 冲突）。
- fail-before 全量：**853 passed; 1 failed; 0 skipped**，
  恰 interp snprintf subset；loud 探针因 unknown extern
  同为 Runtime_error 而先绿（385s）。
- 手工 pass-after：probe.sa 解释器与 build-c 输出逐字节
  diff 一致 rc0（v=5050 s=hi f=1.50 / 截断 v=505 /
  r=18 would-be / sp=42 hi r=8 / b2=98 r=3）；
  alias.sa（自引用 %s + ptr_add 内部 buf）rc0；
  loud.sa（alloc 4 写 18）rc1 "snprintf: buffer too small"。
- pass-after 全量：**854 passed; 0 failed; 0 skipped**，
  无失败名（854 = 基线 852 + 两新探针；378s；
  suite 残留已删未提交）。

sweep 语料无 fprintf/snprintf 用例，mismatch 读数预期
不变（下轮 resweep 实证，本段未跑 sweep）。

## 3. 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse
裁；recv sentinel 已裁保不变（63269）；fprintf 随文件
模型另裁；剩余 stub 209 名全已裁集，待镜像 0。
