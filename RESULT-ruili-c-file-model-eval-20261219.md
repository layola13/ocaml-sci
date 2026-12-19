# RESULT ruili-c 文件模型评估 2026-12-19

基线：ruili-c 头 50e938f5f3aaa2bb02dfc9748d19cf137b45e767
（已推送远程，全量 855/0），本机 ~/workspace/ocaml-sci，
工作树干净。只读评估，无代码改动。探针 scratch
~/workspace/ocaml-sci-tmp/file-model-eval/。

## 1. 现状三端实测

直连集（lib/emit_c.ml:2626 起 libc_externs）含 fopen/
fclose/fread/fwrite/fprintf/fgets（生成 C 自身亦调用，
不可弱 stub 劫持）；解释器 dispatch 全缺席；emit_asm
extern stub exit 99 通用形。同 printf 落地前分叉：
可用性分叉，合法程序无静默错值。sweep 语料 235 程序
fopen/fprintf 零命中（sweep.jsonl grep 0），mismatch
读数不受影响。

- fm2.sa（fopen w + fprintf + fwrite + fclose，再
  fopen r + fgets + puts + fread + fclose）：解释器
  unknown extern 'fopen' rc1 无输出；build-c 真 libc
  输出 `file v=7` rc0，文件内容 `file v=7\nraw!tail`
  逐字节对；build-asm stub 形（fm.s 注 exits 99）。
- 新发现：fputs/fputc/fgetc 不在直连集。fm.sa 含此
  三名时 build-c 弱 stub 与 stdio.h 原型冲突 cc 失败
  （同 puts/sprintf 落地前旧形）；解释器 unknown
  rc1。ferror/feof/fseek/ftell/rewind/setvbuf/
  freopen/remove/tmpfile/perror/fscanf/scanf/sscanf/
  getchar 同不在集（emit_c.ml grep 零命中，rename
  在集属 fs 三段 helper 劫持类）。即 stdio 面现分
  三层：在集真跑（C）/解释器拒、未入集 cc 冲突、
  asm stub 99。
- FILE* 来源：唯一合法来源 fopen 返回值（fprintf
  评估已证 @extern stderr 变量语法不存在、整数 2 作
  stream C 段错误 rc139）。stdin/stdout/stderr 三
  流在 SA 程序内无名可达，fprintf(stderr,...) 形
  写不出；错误输出走 sa 核心 stderr 路径，非本面。

## 2. 解释器现成地基

- fs_files 表（lib/interp.ml:464，(int, fd * path)
  Hashtbl）+ fs_alloc_file（7383，fs_next 自
  1000000 起）+ fs_do_open（10175，Unix.openfile）
  已支撑 sa_std_fs 全族；fs_read_into（10214）、
  fs_write_all_fd（7450）现成。文件模型不需新表，
  扩 fs_files 值类型加 mode/缓冲状态即可。
- 格式化核 interp_format（snprintf 段抽核，
  fmt_idx 参数化）现成：fprintf = 核 + 写 fd，
  约 10 行分支。
- 路径策略：解释器 sa_std_fs 现直开宿主路径、无
  policy 门（policy 在 sci 运行时层，解释器为语义
  裁判直跑）；fopen 沿同一口径，不新发明门。生成
  C 端真 fopen 同样直开，三端一致。
- FILE* 编码：解释器指针为 VPtr (block, offset)
  编码 (block<<40)|offset（decode_ptr 724）。
  fopen 返回值两案：(i) VInt handle（同 fs 族
  1000000 起号段复用，判空/比较可用，fprintf 等
  分支认 VInt 查表；程序若对 FILE* 做指针算术/
  load，解释器响亮拒、C 端 UB，安全侧）；(ii) 真
  block（alloc 一块存 handle，load 可读出编码值，
  与 C 端 FILE* 内部字节不可比，多一层无收益）。
  推荐 (i)。
- errno：解释器无 errno 面（grep 仅 mysql/posix
  映射）；fopen 失败返 NULL（VInt 0）镜像 glibc，
  errno 不建模，登记。

## 3. 选项定价（请 muse 裁）

- A 最小文件模型（推荐）：fopen/fclose/fprintf/
  fwrite/fread/fgets 六名（已在直连集，C 端零
  改动）+ fputs/fputc/fgetc 入直连集三名（修 cc
  冲突，同 puts 先例各 1 行）+ 解释器九分支。
  mode 串解析 r/w/a/r+/w+/a+（b 忽略、x 排他、
  e/m 响亮拒或忽略待裁，建议未知字母响亮拒）；
  缓冲：解释器直写 fd 无缓冲（fflush 现返 0
  不变，须扩认 stream 参数形：fflush(f) 现解释
  器忽略参数已绿，C 端真刷，一致）；fgets 截断/
  尾 NUL/EOF 返 NULL、fread 短读、fwrite 返回
  项数、fputc/fgetc EOF=-1、fputs 返回非负，
  全 glibc 口径。估解释器 180–260 行 + 探针
  两例（写读回环、失败/边界响亮拒与 NULL 形）。
  fclose 后再用/双 fclose：查表缺席响亮拒
  （glibc UB，安全侧）。程序退出未 fclose：
  解释器直写无缓冲不丢数据，C 端 exit 刷缓冲，
  可观察一致；_exit 形 C 端丢缓冲、解释器不丢，
  登记分叉。
- A+ 定位族顺带：fseek/ftell/rewind/feof/ferror/
  clearerr 入直连集 + 解释器分支（Unix.lseek
  现成，feof/ferror 须每流状态位，扩 fs_files
  值类型）。估 +80–120 行。可与 A 同段或后置。
- B 哨兵流（fprintf(2,...) 转 stderr_cb）：否决，
  fprintf 评估已定，发明语义且 C 端段错误。
- C 保登记 0 行：stdio 文件面分叉留存；但
  fputs/fputc/fgetc cc 冲突是生成 C 不可编译形，
  至少入直连集三名（3 行）应先行，与 A 解耦。
- D emit_c 降级：否决，生成 C 自身调用 fopen/
  fwrite/fprintf（emit_c.ml:4640/22566/3065），
  弱 stub 劫持全程序。

建议顺序：C 的三名入集（可并入 A）→ A → resweep
实证 → A+ 按需。

## 4. 全量

本段现跑 **855 passed; 0 failed; 0 skipped**，无失败名
（375s；suite 残留已删未提交）。

## 5. 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点、
文件模型 A/A+ 待 muse 裁；recv sentinel 已裁保
不变（63269）；剩余 stub 209 名全已裁集，待镜像 0。
