# RESULT ruili-c mem/dl/signal 整族扩面 (2026-12-18)

基线：`ruili-c` 头 `d958edb4f683134d43b70841571e7dfb92b496b5`
（task 组，已推远程），本机 `~/workspace/ocaml-sci`，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指 workspace，
未连 25027，未碰 SAB/仓 AGENTS.md/emit_asm/解释器。
全量基线 624 passed; 0 failed。

提交链：checkpoint
`e9881fd17d341c3bd09dcadce10ce779a8a17a24`
（4 例探针入 test_sci，+622 行）→ 实现
`625381b2afbb7c0d415124404fca542665d55ec5`
（lib/emit_c.ml +220/-1）→ 本 RESULT。
muse relay 61117 F 族序末段（序 9），纯序至此走完。

## 扩面名清单（11 名：4 core + 7 libc 直连）

盘点 mem/dl/signal 族 11 名整族进面，两种形态：

- core 镜像 4：sa_mem_free / sa_mem_realloc /
  sa_mem_copy / sa_mem_copy_nonoverlapping
  （SA_CORE_LINK 弱定义，语义逐字镜像 lib/interp.ml）
- libc 直连 7：mmap / munmap / mprotect / signal /
  dlopen / dlsym / dlclose（入 libc_externs，无 core
  定义、无弱桩，guarded include sys/mman.h/dlfcn.h）

直连理由（实测）：首版曾把 7 名做成弱 core 定义镜像
解释器假语义，ASan 运行时 init 调 dlopen 拿到假句柄
直接段错误——弱定义同名劫持宿主程序，正是
libc_externs 注释登记的 hijack 类。盘点原文亦登记
「mmap/munmap/mprotect/signal 是 libc 直连候选（同
sa_math 口径），dlopen/dlsym/dlclose 须 -ldl 且句柄
是真指针」，本段按登记落地。

**链接注记：generated C 用到这 7 名时须链接 `-ldl`**
（同 sa_math `-lm` 体例，注记已写入 generated C 头部
注释）。glibc ≥ 2.34 dlopen 已在 libc 内，-ldl 为
空转兼容；旧 glibc/其它 libc 须真链。signal 不
include <signal.h>（ISO 原型收/返函数指针，SA ptr
槽过它 pedantic 报错），改发 SA 形声明
`extern void *signal(int, void *);`，ABI 同为指针。

## 语义（core 四名镜像解释器）

- sa_mem_realloc(p, n)：n 63 位截断后 <0 → panic
  1704（exit 168）。活基址 tracked：缩/零保指针恒等
  （同解释器 block id），长则 calloc 新块拷 min(old,
  new) 尾零填；null/内部指针/已释放 → 新零块（内部
  内容不拷、原块不动）；未 tracked 非空（如 libc
  malloc 块）→ 直 realloc 并登记。
- sa_mem_free(p)：活基址/内部指针 → free 整块并标
  dead；已释放/死区内 → no-op（解释器 remove 同
  no-op）；null no-op；未 tracked 非空 → 直 free
  （配 libc malloc）。
- sa_mem_copy / sa_mem_copy_nonoverlapping：两名同
  memmove 形（解释器经临时拷贝）；count 63 位截断
  ≤0、dst/src null → no-op。
- tracked 表 append-only（ptr/len/alive），无计数器
  （句柄是真指针）；helper 块 sa_cx_mem_* 仅族声明
  时发出，未声明程序零 sa_cx_mem_ 符号（实测）；
  arity 不符回弱桩（实测 sa_mem_realloc 一参形）。

## 探针与读数

4 例入 test_sci：core_mem_mmap 37 检查、
core_mem_copy 17 检查、core_mem_dl 9 检查、
core_mem_realloc_panic exit 168。fail-before 全量
624 passed; 4 failed，失败正是四新探针
（mmap 段错误 139、copy/dl err、panic 形 ok/0）。
pass-after 全量 **628 passed; 0 failed**。
手工 build-c + cc -std=c99 -pedantic-errors -Wall
-Wextra -ldl 四例全过（仅探针自带未用 helper 警告），
ASan/UBSan 四例全过。

解释器对拍：core 四名逐项一致；直连七名解释器是假
语义（mmap 忽略参数返新零块、signal 返 signum、
dlopen/dlsym 忽略参数返 8 字节零块、dlclose 返 0
不删块），探针 6 检查钉真实 libc 读数、与解释器
分叉：munmap(calloc 块/内部指针) 真 -1 对解释器 0
（2 检查）、signal(2,0) 真 0（前 handler）对 2、
signal(0/-1/999) 真 -1（SIG_ERR）对 signum 本身
（共 3 检查，-1 一项巧合一致）、dlopen 缺失文件
真 null 对非空（1 检查）。解释器跑三探针均 err
exit 1（分叉检查计入），panic 例 exit 168 一致。
dlopen/dlsym 路径/名 const 带显式 `\0` 转义
（真 dlopen 须 C 字符串；hex: const 不解码，实测
为 ASCII 原样，未用）。

## 残差登记

- 直连七名与解释器假语义全分叉（上节 6 检查为
  样本）：mmap 参数全生效（size 0 真 MAP_FAILED
  -1 对解释器非空零块，探针 isnull=0 两边巧合过）、
  mprotect 真改保护、signal 真装 handler、dlopen
  真加载、dlsym 真符号、dlclose 真卸载；解释器
  侧改真语义不在本段授权（不改解释器）。
- sa_mem_realloc 长大换指针（解释器 block id 恒等，
  旧指针再 free 解释器删新块、C 侧 dead 区 no-op
  泄漏新块）；未 tracked realloc 尾不零填；未
  tracked 双 free/内部指针 realloc 崩（解释器
  no-op/新块）；地址复用 ABA（dead 区判定可能
  吞掉复用地址的真 free，仅泄漏不崩）。
- copy src null count>0：解释器崩、C no-op
  （安全侧分叉，未钉）；超大 size：解释器
  Bytes.make 抛错崩、C calloc 失败返 null；
  slack 越界写：解释器零填长大、C 堆溢出。
- 直连名声明 arity/类型与真原型不符时按声明槽
  强转（窄声明 ABI 分叉既有类）；Windows 无
  mmap/dlopen，链接期响亮失败；dlsym(RTLD_DEFAULT
  =null) glibc 头 __nonnull，UBSan 陷阱，探针未钉。
- 既有残差不变：abort-vs-sentinel、仓 AGENTS.md
  C-backend-deferred、emit_asm 分叉、partial
  override、json 空 key 崩对返 3 等。

F 纯序（compress→cookie→crypto_rest→string→
env/os→io+time_rest→js→task→mem/dl/signal）至此
走完；余 stub 以 IO backbone（fs→process→
std_net+net_plain→http_server→http_client）与
强符号协议族、C 类、ts 为主，待 muse 下序。
