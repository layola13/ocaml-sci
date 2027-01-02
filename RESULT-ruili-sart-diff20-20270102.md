# RESULT ruili-sart 段20：478语料差分（sart build-c vs OCaml emit_c）2027-01-02

基线：ruili-sart 65a2bfd6（登记臂+残余全清零，覆盖1255），sart bin
11,507,264B（rattle+.rti冷编17/17）。OCaml对照只读
ocaml-sci-panic-residual-design 头b0c908d，main.exe现成。
语料：OCaml树 .tmp/corpus478/corpus.json 475件 + examples
hello/fib/vtable 3件 = 478（与OCaml sweep478.py同口径；
OCaml口径interp vs C为match348/mismatch0/timeout7有效）。
本段口径：两版各自 build-c -> cc -std=c99 -O1 -lm -> 运行5s，
比rc/stdout。分三段跑（0-120/120-300/300-478，jobs4，
build超时30s、cc60s、run5s），总耗时约115s。
hello/fib/vtable不回归：7906/9683/10045B，cc运行rc0，
与gap19逐一相同（478内亦match）。

## 总数（478）

| cat | 数 |
|---|---|
| match | 115 |
| both_reject | 96 |
| cc_fail_sart | 209 |
| mismatch | 34 |
| ocaml_reject_sart_run | 17 |
| timeout_both | 4 |
| ocaml_reject_sart_cc_fail | 2 |
| timeout_ocaml | 1 |
| silent（双rc0 stdout异） | 2 |

结论先行：登记臂覆盖清零不等于478差分清零。sart build-c
在478上只有115 match + 96 both_reject；最大类是sart生成C
cc失败209件，属sart核心emit面（非本轮移植臂引入，见下），
mismatch 34件。541整合门仍待BEAR。

## cc_fail_sart 209：分类（首错重编译归类）

两类根因，均在sart核心emit/prelude面，非移植shard：

1. libc extern弱桩定义与系统头冲突（绝大多数）：
   程序声明裸libc extern（如exp/calloc/socket/open/sscanf）
   时，sart发 `SA_WEAK uint64_t exp(double x){...}` 形弱桩，
   与math.h等原型冲突 `conflicting types`。OCaml版对已知
   libc名有登记/抑制。首错例：__errno_location 9、sscanf 9、
   socketpair 8、open 6、freopen 6、getifaddrs/fputs 4、
   socket/mkdir/waitpid/stat/ioctl/readdir 3，其余长尾。
   语料中 *_src 件（calloc_src/exp_src/socket_src等）集中于此。
2. include位置在用后：`storage size of 'tv' isn't known` 10件
   （httpws*族，sa_cx_tcp_connect用struct timeval，
   #include <sys/time.h>在文件529行、用处295行）、
   'ts' 3件（select_src）。shard内include随shard位置，
   定义级shrink保留无名块但不前置。--shrink=0全发同样
   cc失败（httpwsv2例15 error），非shrink引入，是既有面。

修法方向（下一段候选，未做）：libc已知名前置抑制弱桩/
改名、include统一前置prelude。二者都在核心emit，
动前需与BEAR对冻结面。

## mismatch 34：清单分类

- sart段错误/中止（OCaml rc1响亮拒绝，sart崩）：
  -11 共7件 c37f02ce62/991d3bf503/4b5f12b7c9/ee6c4713d3/
  97ee70400b/3249eb3499/9c916a3e5b，
  -6 共2件 76b279e009/590c477aa2。真缺陷类：非法程序
  OCaml响亮rc1、sart生成C崩溃。
- sart误放行（OCaml rc1/229/235拒绝，sart rc0）：
  f5e68019b5/dc0ef19973/e9d1514175/1139c0ee17（235->0）、
  0f8cea4ae4（229->0，stdout abc）、e5037fc6e9/2891cbcbef
  （1->0 stdout %）、9b4065ca0d/e28d763336/ed9e2378c2/
  594c58504d/7407386270 gasm_store_codes/279f19d238/
  b92ed11665/ffd01e4fc5（1->0）。口径差/校验面：
  sart前端校验弱于OCaml（与ocaml_reject_sart_run 17件同源）。
- rc编码差：9457cd26d3 http2settings_src stdout同、
  OCaml rc233 sart rc0；6b33a72c04 _Exit_src stdout同
  （before）OCaml 42 sart 1；f0f1f563bd/5d1407100e 1->3；
  0cede79068 0->1；c27d50e63d gasm_empty_codes 0->1。
- silent 2件（双rc0 stdout异，最重）：
  bca931cadb（hello|/ vs XXXXX|5 形，字符串填充差）、
  e792e2da46（f=0.00 vs f=1.50、r=168 vs r=18，浮点/
  格式化差）。
- 环境/句柄：4646e287c2 descriptor_env_paths_src
  OCaml rc0 sart rc233；146bb75a67 thr_gaps_src
  OCaml rc0全输出 sart rc7半输出。

## 其余类

- ocaml_reject_sart_run 17：畸形小程序OCaml build-c拒绝、
  sart接受运行（rc0为主，ffaea7017d rc4，ec3ed6e647/
  06da46269e sart运行超时）。前端校验口径差，与上同源。
- timeout_both 4：856b063763、aa9be8cd9b/561a74df1f/
  ca81c6fbd7 server_src（常驻服务器，预期）。
- timeout_ocaml 1：29755ec96b OCaml运行超时、sart rc0
  （OCaml sweep中此例单跑复核为match，属时序）。
- both_reject 96：两版同拒，口径一致面。

## 证据

差分脚本与逐件jsonl在 ~/workspace/rattle-refactor/diff20.py、
diff20-out/sweep-{0-120,120-300,300-478}.jsonl（仓外，
478件生成C/二进制在diff20-out/sweep/<hash>/）。
未推，等主会话推回读。未发relay/BEAR，未改memory，
未碰held/SAB/OCaml树（只读语料与main.exe）。
