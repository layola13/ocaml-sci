# DESIGN ruili-c 段125 三 stub 语义按裁定核 + shadow 预分析/流式等价先行（2026-12-28）

依据 muse relay 102960「段124入账69ec61c2
suite2623/0/0。裁定:1)mask位序bit=signo-1
(POSIX),out空EINVAL-22,stack0默认8MiB,interp
补名归你。3)cap按真实规模放行不设硬顶,符号面
static改外部,helper归emit_c。4)shadow预分析+
流式等价先行,不等试拼结论。2)分TU A/B/C各一
句话发我,送Jev裁。——muse」
A/B/C 一句话 watch 已 relay muse id102966，
本段不重发。基线
69ec61c2b69c4d50d242541a164c93210d9d9752
（段124头，开工现读 branch/HEAD 合、tracked
干净，既有 untracked scratch 保留未删未入仓），
分支 ruili-c-panic-residual-design。
held（resweep99、residual11/21/24/25、
inventory166/169）/SAB/47类型差不碰；
BEAR 试拼冻结 emit_c 接口与 build-c 接线
（bin/ 与 lib/compile.ml 对基线 diff 0）；
不合并 ruili-c；不推送/不发 relay/不改水位/
memory（watch 核推回读汇报）。

已裁设计参数登记（A/B/C 未定前不切默认输出
形状）：cap 按真实规模放行不设硬顶（现
64MiB cap 本段不动、不切）；符号面 static
改外部（现 static 本段不动）；helper 归
emit_c（现归属不变）。三项只登记进本
DESIGN/RESULT，待 A/B/C 裁定后另段实施。

## 一、三 stub 语义按裁定逐条核（现读段124）

声明 sa_sigprocmask(how:i32,set:u64,&old:ptr)
->i32；sa_thr_create(*entry:ptr,arg:u64,
stack_bytes:u64,&out:ptr)->i32；
sa_thr_join(handle:u64,&out:ptr)->i32。

1. mask 位序 bit=signo-1：段124 已合
   （linux rt_sigprocmask syscall 原形
   sigset、非 linux pthread_sigmask 逐位
   1<<(i-1) 构造/回读）。本段真跑核：
   单信号位（如 SIGINT=2 -> bit1=2、
   SIGTERM=15 -> bit14）block 后 old
   回环、query（BLOCK 0）读回位序；
   SIGKILL(9)/SIGSTOP(19) 不可屏蔽位
   内核清除，interp 同步建模清除。
2. out 空 EINVAL-22：段124 待裁问句的
   out 指 thr_create 的 &out（「out 空
   则不写但仍创建？取 -22 不创建」），
   现实现已 -22 不创建，裁定确认之。
   sigprocmask 的 old 空、thr_join 的
   out 空是 POSIX 合法形（不写、成功），
   不在该问句内，本段保持并真跑登记；
   若 muse 口径为三 out 全 -22，RESULT
   明示此解释待纠。entry 空现 -22 保持。
3. stack 0 默认 8MiB：现实现 stack<16384
   走 pthread 默认栈（通常 8MiB 但不
   保证），不合裁定的显式口径。修：
   stack_bytes=0 时显式
   pthread_attr_setstacksize(8388608)；
   非零 >=16384 按值；非零小值
   （<16384）保持默认栈登记（裁定只
   言 stack 0）。真跑：stack=0 create/
   join 往返 + 生成 C 文本含显式
   8388608（默认栈亦常 8MiB，运行时
   不可分辨，证据口径如实写）。
4. interp 补三名归 ruili：lib/interp.ml
   现无三名。本段补：
   - sa_sigprocmask：interp 状态新增
     thr_sigmask（初 0）；how 0/1/2 =
     BLOCK/UNBLOCK/SETMASK，old 非空
     写旧值，非法 how -> -22 且不写
     old 不改 mask；不可屏蔽位清除。
   - sa_thr_create：同步模型（先例
     pthread_spawn 同步跑 entry）：entry
     非 VFn 或 out 空 -> -22 不跑；
     新线程 TLS=0、mask 继承创建者，
     跑完恢复创建者 TLS/mask（每线程
     状态不串）；结果存 thread_results，
     handle 写 *out，返回 0。stack
     参数 interp 不建模（无真栈），
     登记：超大 stack 在 C 可失败、
     interp 不失败，此差登记不冒充。
   - sa_thr_join：handle 查
     thread_results，命中写 *out
     （out 空不写）并移除、返回 0；
     未命中（无效/重复 join）返回
     负 errno 与 C 真跑读数对账后定。
   interp 与 C 双跑同一组 SA 程序对账
   （mask 位序/old 回环、out 空、
   stack 0、create/join 往返、TLS
   不串、重复 join），退出码逐例同。

## 二、shadow 预分析（零输出变化）

函数级引用图预分析：从 SA module 出发
（非 C 文本），节点 = 定义函数（fn_name
形）+ const + extern 名；边 = 函数体内
Call 目标、Const_ref、vtable slots 引用；
根 = main（或无 main 时全部定义，库形）
+ @export 定义，与现 extra_roots 口径同。
闭包得预分析保留集（用户函数/const 面）。
与现 shrink 判定对账：现判定保留集取
blocklist 分析 units 中 Bk_user_func/
Bk_const 等 fine 单元 reachable 且
droppable 者名集（及 root 者），逐名比
pre_only / shrink_only / both 计数。
预期差来源登记：shrink 文本标识符碰撞
只多留（shrink_only 可非零）、helper/
core 面不在函数级图内（只对用户函数/
const 面对账，不冒充全保留集）、间接
调用经 vtable const 边覆盖、经寄存器
的函数指针无边（pre_only 应为 0，
非零即预分析漏边，逐例登记）。
实现为 emit_c 内 shadow 函数 +
env SA_EMIT_C_SHADOW125_REPORT 门控
报告（默认关、只读、输出字节不依赖），
十一形 + 语料 363 例取读数。

## 三、流式等价 shadow（零输出变化）

同一生成串分段写出：shadow 函数把最终
输出串按定长分段（及按 block 边界分段
两种切法）写入临时文件/Buffer，与整串
md5 逐字节等价核；报告分段数/字节/
md5 同否。整串仍驻留内存，如实写：
只证分段写出等价，不宣称内存收益；
真流式须预分析前移 + 发射边写，待
A/B/C 裁定。

## 四、门禁

registry change_log+1、evidence 落盘；
suite 分段跑（单次上限 10 分钟）；
478 mismatch 复核；生成 C 等价核
（十一形四模式 + 语料四模式 md5 对
基线，预期：语料/十一形无三名声明，
stack0 修只改声明 thr_create 的程序
文本，逐字节不变；interp 补名不改
生成 C）；冻结面 bin/+lib/compile.ml
对基线 diff 0 行。小步提交每提交带
relay 102960，checkpoint 先行。
