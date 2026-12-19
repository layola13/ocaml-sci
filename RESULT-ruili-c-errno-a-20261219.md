# RESULT ruili-c errno A（2026-12-19）

errno-eval 选项 A 执行：扩 modelled errno 更新面。基线
`cfba5a4e891c9eec339685fcc54768f730b1acf2`（已推送远程，全量
884/0），本机 `~/workspace/ocaml-sci`，OCaml 5.3.0/dune 3.25.0，
TMPDIR 指 workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。探针 scratch
`~/workspace/ocaml-sci-tmp/errno-a/`。

## 实现

解释器四处失败路径补 `file_errno` 置位（消息串模型不变，
`Unix.error_message` 捕获，与 fopen 先例同形）：

- `file_read_byte` 读错误：覆盖 fgetc/getc/getchar/fgets/
  getline/getdelim/fscanf/scanf 流源；EOF 读不置位（glibc）。
- `interp_fread` 批量读错误。
- `file_write_all` 写错误（线程入 `it`）：覆盖
  fprintf/fputs/fputc/putc/fwrite。
- `interp_fclose` 关闭错误（SA 面无 raw close 形，未探针；
  glibc fclose 后 raw close 返 -1 EBADF 已钉）。

emit_c 无改动（perror 直连真 errno 本就对）。

glibc C 探针钉语义：只写流 fread/fgetc/fgets/getline/fscanf
全 EBADF，只读流 fputs/fputc/fwrite/fprintf 全 EBADF，EOF 读
errno 不变（ENOENT 残留），fclose 失败 EBADF。

## 探针与全量

新探针两例（interp errno a、emit_c errno a），stderr 分开
捕获断言（既有 harness 丢弃 stderr，本段探针内自带捕获
helper）：perror 初值 Success → fopen 缺失 ENOENT → EOF 读
仍 ENOENT → 只写流五读 EBADF → 只读流四写 EBADF，stdout/
stderr 双端逐字节对 glibc。

- 手工 fail-before：stdout 双端一致，stderr 9 行解释器旧
  ENOENT vs C EBADF。
- fail-before 全量 **885 passed; 1 failed; 0 skipped**，恰
  interp errno a（emit_c 先绿），无 flaky。
- 手工 pass-after：probe.sa 解释器与 build-c（cc
  -std=c99 -pedantic-errors）stdout/stderr 逐字节 diff 一致
  rc0。
- pass-after 全量 **886 passed; 0 failed; 0 skipped**，无失败名
  （886 = 基线 884 + 两新探针）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待 muse 裁；
errno B（strerror 数值模型）/C（__errno_location）按需另段；
remove/tmpnam 按需另段；ftell/fseek 管道 ESPIPE 形未扩
（fseek 失败仍固定 EINVAL，登记）；recv sentinel 已裁保不变
（63269）；剩余 stub 209 名全已裁集，待镜像 0。
