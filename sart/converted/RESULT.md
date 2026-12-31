# sart 编译修复第一轮 — RESULT 2026-12-31

用户令：开始编译修复 sart（1318b67，48文件360k行OCaml拼写对照）；
补充：先完成ASM目标，优先 parse/flattener/verify/emit_asm/obj_encode/CLI
的ASM链，C/WASM/JS后排。8线程分工，rattle+.rti预编译接口复用
（pilot pre/*.rti，--unproved档），默认不可变+let mut。
bob/sci未编译未运行，例子全自写。**不冒认全量通过**：本轮是最小
可编译子集+全文件错误普查，主体仍未译。

## 编译到哪（8线程探针全过，exit 42）

ASM链优先：
1. parse：sa_types 194行**完整转**（5枚举+28函数），探针逐个调用全过，
   二进制111,880B。syntax 459行未转（parse普查11错），
   flattener 4801行未转（21错，ref/mutable/:= 86/28/98待定mut）。
2. verify/cap：capability 80行+compile 37行**完整转**，63 checks全过；
   compile依赖以stub标注待真模块替换。referee 2193行未转（11 parse错，
   可变处~138，依赖Syntax/Sa_types）。
3. emit_asm：抽18组小函数308行探针33项全过；剩余146,612行（99.86%），
   emit_builtins约135,853行是真大头，fnctx/Hashtbl等价物未定版。
4. obj：ELF常量+编码+Vec<u8>字节写探针262行全过（nostd+std两路）；
   本体4975行未转（encode 21错/parse 8错parse口径），
   Hashtbl/Bytes容器语义是最大阻塞。
5. runtime：layout+util+trap+sa_types+capability五模块1121行单crate
   **完整转0错误**，63项探针全过，88处let mut。
8. CLI/test：CLI参数核心+test harness探针全过；main其余~3590行、
   test三文件59,366行等库线程，断言具名下限2437处。

后排（已做子集，不扩）：
6. interp：值表示+eval_op核心探针全过；未转约33,990行，exec独占20,369行。
7. C/WASM/JS：emit_js桩全量+c/wasm小工具377行探针40断言全过；
   主体99%+未编（emit_c 163错/emit_wasm 233错parse口径），等类型层。

## 错误数口径

原文件直编错误数是parse恢复口径（上限/跳段），**不是工作量**：
语义层错误要parse清零后才暴露。真实剩余量看行数与构造计数
（各thread NOTES/RESULT/CENSUS）。

## 共性定版（本轮实测）

- owned字段struct/enum须 `#[derive(Drop)]`，rattle值不可默默丢弃。
- 无 `static mut`：全局可变走 `Mutex<T>`（lock直接返guard）。
- nostd无Clone derive，须std .rti复用；.rti复用编译约0.04–0.15s/探针。
- ref/Buffer/计数器→`let mut`+`&mut`穿线；其余默认不可变。

## 下一步（ASM链顺序）

syntax类型层 → flattener → referee（接已转capability）→
emit_asm fnctx/Hashtbl定版后emit_function → obj容器定版后本体 →
CLI do_*接库。C/WASM/JS等ASM链通后再排。

## 分支

converted/ 112文件整合入 sart-wt `sart/converted/thread1..8`
（排除bin产物），提交推送 sart 分支（见下行回读）。
