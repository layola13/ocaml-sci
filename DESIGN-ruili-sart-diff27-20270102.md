# DESIGN ruili-sart 段27：fallible响亮panic wrapper + _getpid 2027-01-02

基线 bd331914（段26 match348/mismatch1/silent0，
cc_fail7 = fallible6 + _getpid1）。
BEAR裁决：不许静默吞，wrapper非fallible时错误
显式panic，不返回垃圾uint64。

## 盘点

1. raw-fallible臂仅2名：sa_fs_metadata /
   sa_fs_metadata_free（sa_ec_c p01），臂体
   `return sa_cx2_fs_metadata*(...)` 返回
   struct sa_fallible。wrapper return_fallible时
   ret=struct，合法；非fallible时ret=uint64，
   cc_fail（6件语料此形）。
   OCaml版非fallible wrapper取 sa_fr.value
   静默丢status（fallible loss真type对齐），
   本段按BEAR裁决不照抄静默形。
2. status口径：cx2_fs_metadata错误status=
   sa_cx_fs_err()非零码，_free坏句柄status=2。
   panic码：sa_panic既有码表100/101/105/107/
   134/9001，105=null or invalid pointer，
   与坏句柄/路径错误同类；status原值不入
   panic码（避免与既有码表混义），登记此口径。
3. _getpid：语料声明extern _getpid（Windows名），
   Linux无此符号链接失败1件。OCaml在prelude发
   POSIX shim `static int _getpid(void){return
   getpid();}`。sart内部helper的_getpid引用均在
   _WIN32分支，POSIX走getpid，不需shim；
   仅用户extern声明时需发，避免hello增字节。

## 实现

1. sa_ec_d p01 ec_extern_def：raw-fallible且
   !return_fallible时改写臂体为
   `struct sa_fallible sa_fr = <call>;
    if (sa_fr.status) sa_panic(105);
    return sa_fr.value;`
   return_fallible形不变。
2. sa_ec_d p02 ec_emit_module：sigs含无body
   _getpid时，include块后发POSIX shim
   （_WIN32不发，真符号在process.h）。

## 验证

探针：metadata非fallible形真路径ok、坏路径
响亮panic rc=128+(105&127)=233且stderr PANIC；
_free坏句柄panic；fallible形不变；
_getpid探针cc+运行。478重跑同口径报cc_fail
迁移，hello/fib不回归。
