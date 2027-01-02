# DESIGN ruili-sart 移植段15：sa_io14+sa_str9+sa_std_tui8整批31名

承 gap14（c4fedb49，覆盖1100、登记臂缺口141）。
OCaml 对照只读头 b0c908d。census 复核：gap141，
sa_io 14、sa_str 9、sa_std_tui 8 为最大三族，本段整批。

## 31名与臂形（census.py，guard n>=g，全 value 臂）

- sa_io 14：buffer_data/free/len（sa_fmt_*，g1）、
  close（sa_cx_io_i63，g1）、flush/stderr/stdin/stdout
  （无 helper 常量臂，g0）、read（g4）、read_exact（g3）、
  read_line（g3）、write（g4）、write_all（g3）、
  writev_all（g4），helper sa_cx_io_*。
- sa_str 9：eq_ignore_ascii_case（g4）、
  trim_ascii_end_len/start_index（g2）、utf8_char_at（g4）、
  utf8_char_at_byte（g5）、utf8_char_count（g2）、
  utf8_char_range_at（g5）、utf8_lossy_next（g5）、
  utf8_validate（g2），helper sa_cx_st_*。
- sa_std_tui 8：clear/invalidate/supported（g1）、
  feed/resize/size（g3）、render（g4）、set_cell（g7），
  helper sa_cx_tui_*。

## 做法（同 gap13/14 口径）

1. 31名探针 .sa（全零参）双版 build-c：OCaml 版取臂体
   与 helper 闭包源，sart 版 --shrink=0 取既有定义集。
2. closure：臂体 seed helper 名，OCaml 生成 C 块闭包，
   sart 已有定义不重复发；新 shard ec_helpers_ao，
   p02.rt 接线 an 后，ec_body_ac 加31臂。
3. 适配只做既有口径：i63 改名、DATA_MAX 数值、
   stage/reg_add 去除、形状冲突改名自包含，逐项登记，
   不改语义。
4. 验证：臂行逐字对照、cc 两版、全零参运行、
   真 harness（io 写读往返、str utf8/trim/eq、
   tui supported/size/clear 坏句柄形）、
   hello/fib/vtable 不回归、逃逸两路 md5。
5. 覆盖预期 1100->1131，登记臂缺口 141->110。
   478/541 未随附不冒认。
