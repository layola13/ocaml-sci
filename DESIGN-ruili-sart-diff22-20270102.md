# DESIGN ruili-sart 段22：r18 guard移植+silent分类 2027-01-02

基线 a3e6725f（段21：match215/both_reject96/cc_fail_sart7/
mismatch135/silent10/ocaml_reject_sart_run17/timeout_both4/
timeout_ocaml2/ocaml_reject_sart_cc_fail2）。

## guard面盘点（OCaml只读头b0c908d）

- 名单 r18_guard_externs（lib/emit_c.ml:3023）约90名：
  send/sendto/write/read、fopen/fdopen/freopen/socket/lseek、
  null-path族（access/chmod/.../stat/lstat/truncate等）、
  bad-ptr族（accept/clock_gettime/fcntl/getline/poll/select/
  pipe/waitpid/getcwd等）、stream族（clearerr/fclose/fread/
  fwrite/fprintf等）、fmt族（printf/snprintf/sprintf/sscanf/
  scanf/fscanf）、freeifaddrs/closedir/readdir/abort、
  sa_global_* 4名（sart已有store_out/loud，不重复）。
- 调用点语句：emit_c.ml:67128起 r18_guard match（约440行）
  + r18_post（fopen/fdopen/tmpfile/freopen/getifaddrs注册）
  + open accmode/fgets/realpath条件call改写。
  守卫在call前以raw slot参执行，响亮形
  `error[Runtime]: <msg>` + exit(1)。
- helper chunk：guard_chunk_families（emit_c.ml:8122起）。
  语料478的OCaml生成C中实际出现的sa_cx_guard_*定义并集
  50个约40KB（cap/cap_in两版差为registry有无分支，
  printf_fmt/scan_spec/sscanf/scan_stream差为注释/空格级，
  取长版）。外部依赖仅 sa_reg_lookup、sa_derived_find、
  sa_cx_glock/gunlock。
- sart现状：无分配registry（sa_reg_init空桩，
  sa_reg_lookup_ex恒-1先例段17），无glock（历段去glock
  直调impl），已有sa_cx_guard_loud/store_out一份
  （sa_ec_d/p01.rt shard内）。故适配：
  sa_reg_lookup恒-1（unknown-foreign放行口径与OCaml
  注册洞一致，wild<1MiB与null仍响亮）、
  sa_derived_find恒0、glock/gunlock空操作。
  cap/cap_in的registry剩余字节检查因此不生效，
  登记为已知缺口（真registry不在本段）。
- 全局状态块（streams/ifaddrs set表等）不在函数定义
  并集内，须从OCaml生成C一并抽取（static全局/typedef）。

## sart接法

1. 新shard ec_helpers_at：guard helper并集（去已有的
   loud/store_out）+ 状态全局 + registry/glock适配桩，
   逐字移植，适配逐项登记。shrink定义级闭包按token
   保留（宏拼接名问题：guard名均为直名，无拼接）。
2. 调用点：ec_inst Call分支（sa_ec_d/p02.rt）现只拿
   ec_call_expr表达式。新增 ec_r18_guard(func,args)
   返回guard语句串（raw slot参，缺参补0，同OCaml
   r18_a口径），Call语句前置；r18_post需dst，
   在Call分支按func/dst追加。open accmode/fgets/
   realpath条件call改写进ec_call_expr。
   仅extern（无body）且名单内才加；同名用户函数不加。
3. snprintf/sprintf/sscanf/scanf/fscanf的extra/dests：
   OCaml extra为varargs的f64转换表（extra在emit_c
   上文构造），sart无此表——先盘点extra语义，
   等价构造或登记差异。silent f64 varargs问题与此相关：
   printf %f收到sa_bits整数而非double。
4. silent10分类（段21 jsonl亲核）：
   - f64 varargs未转换：7b0e71eae0/e792e2da46/
     1921eb84c2/f35e3aba7a/bca931cadb（%f打印0.00、
     %n计数错位连带）；
   - errno口径：sin/cos/tan/pow _src（inf errno
     OCaml 33 EDOM、sart 42未动）、a4d978fcbb
     （22 vs 21）；
   - bca931cadb另有字符串填充差（hello|/ vs XXXXX）。
   本段能修则修（f64 varargs若extra表可等价构造），
   修不了登记根因不冒认。

## 门

rattle+.rti冷编17/17、hello/fib/vtable不回归、
逃逸两路md5同（新基线登记）、478同口径重跑报
match/mismatch/silent迁移。单测上限10分钟分段。
