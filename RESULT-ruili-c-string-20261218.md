# RESULT ruili-c string 组整族扩面段（2026-12-18）

muse relay 61117 裁定 F 族序序 4
（compress→cookie→crypto_rest→string组）。

## 基线与提交链

- 基线：`ruili-c` 头
  `3a2fe68fcdc478bc0c95ef78b7d47448ed0d6b59`
  （crypto_rest 整族，已推远程），全量基线
  608 passed; 0 failed。
- checkpoint `a0a49e5`（3 例探针入 test_sci，替换
  stub_f_string_time pin；time 余名待 io+time_rest 段）
- 实现 `67d9110`（lib/emit_c.ml +1495/-5）
- 本 RESULT 提交收尾。工作树干净（套件残留两文件已删）。
- 本机 `~/workspace/ocaml-sci`，OCaml 5.3.0/dune 3.25.0，
  TMPDIR 指 workspace，未连 25027，未碰 SAB/仓 AGENTS.md/
  emit_asm/解释器。未自行推送，待主会话推送远程并回读。

## 扩面名清单（73 core）

盘点 string 组 76 名，集差核对解释器 dispatch 与既有 core：
族内实 74 名，`buf_length` 已随 crypto 段扩面，余 73
（盘点 76 与实数 74 差 2，登记）。语义逐字镜像
lib/interp.ml 对应臂：

- sa_str_* 10：sa_str_is_ascii / sa_str_lower_ascii /
  sa_str_upper_ascii / sa_str_starts_with / sa_str_ends_with /
  sa_str_index_byte / sa_str_last_byte / sa_str_count_byte /
  sa_str_hash / sa_str_concat
- sa_string_* 20：sa_string_from_char_code /
  sa_string_index_of / sa_string_last_index_of /
  sa_string_index_stat / sa_string_lower / sa_string_upper /
  sa_string_repeat / sa_string_pad_start / sa_string_pad_end /
  sa_string_replace / sa_string_code_point_at /
  sa_string_from_code_point / sa_string_from_bytes /
  sa_string_char_at / sa_string_char_range_at /
  sa_string_char_at_byte / sa_string_lossy_next /
  sa_string_trim_start / sa_string_trim_end / sa_string_trim
- sa_bytes_buffer_* 7：sa_bytes_buffer_new /
  sa_bytes_buffer_append / sa_bytes_buffer_data /
  sa_bytes_buffer_len / sa_bytes_buffer_clear /
  sa_bytes_buffer_free / sa_bytes_buffer_reserve
- 写臂 1：sa_fmt_buffer_write_to
- sa_growvec_* 9：sa_growvec_new / sa_growvec_push /
  sa_growvec_extend_from_slice / sa_growvec_data /
  sa_growvec_len / sa_growvec_cap / sa_growvec_set_len /
  sa_growvec_clear / sa_growvec_free
- sa_idmap_* 10：sa_idmap_new / sa_idmap_set / sa_idmap_get /
  sa_idmap_contains / sa_idmap_delete / sa_idmap_clear /
  sa_idmap_free / sa_idmap_set_u64 / sa_idmap_get_u64 /
  sa_idmap_len
- sa_idset_* 7：sa_idset_new / sa_idset_add /
  sa_idset_contains / sa_idset_delete / sa_idset_clear /
  sa_idset_free / sa_idset_len
- sa_global_* 6：sa_global_u64_add / sa_global_set_once /
  sa_global_bytes_set / sa_global_bytes_get /
  sa_global_bytes_contains / sa_global_bytes_delete
- sa_num_*_checked 3：sa_num_add_checked /
  sa_num_sub_checked / sa_num_mul_checked

句柄归属（不自起计数器）：string 产出走既有 sa_fmt 表
（next_fmt 基数 1，失败回 0 不耗句柄）；bytes_buffer 走
fs_next（基数 1000000）；idmap/idset 走 next_handle
（基数 100000）。SA_CORE_LINK，零新链接依赖（libc only）；
arity 不符回落 weak stub（手验哨兵 -1），未声明 string
程序零 `sa_cx_st_`/`sa_nh_`/`sa_fs_` 符号（手验 grep 0）。

## 语义要点（镜像含解释器怪癖，不修）

- 入参字节串 len<=0（63 位截断后）视空且不查指针；
  len>0 空指针为失败码。长度/下标/计数/句柄一律先过
  63 位截断再用。
- index_byte 回相对下标（i-from），last_byte 回绝对下标；
  index_stat 恒 0；code_point_at 读字节非标量；
  from_code_point 非法/代理/>0x10FFFF 回 U+FFFD；
  负 from：空 needle index_of 回 from 本身、非空回 -1；
  replace 空 needle 非 all 前置、all 交织；
  repeat 次数<=0 或空串仍产空句柄；pad 目标<=长或
  pad 长 0 回原串副本，空 tile 回原串。
- UTF-8 严格标量校验（overlong/代理/截断拒绝）；
  char_at/char_range_at 先清零出参再回 0/3；
  char_at_byte 0/1（标量中）/3（越界或负）；
  lossy_next 替换符 65533 + lossy 宽，界外回 1；
  trim 空白集 space/tab/LF/CR/VT/FF。
- bytes_buffer：append 未命中 2、坏数据 1；data 空/
  未命中/已 free 回空指针；free 未命中/二次 free 回 2；
  表 append-only，free 标死保留字节，append 换新缓冲
  旧块不释放（已驻留指针存活镜像解释器）。
- fmt_write_to：坏 fmt 句柄 2；wh=1 stdout、wh=2 stderr、
  wh=0 或其他（net 句柄查无）2；写失败 6。
- growvec 结构 {data,len,cap,rsv} 偏移 0/8/16/24；
  rsv 页取整，max=0 视 1048576。解释器溢出检查两处
  bug 逐字镜像：elem_size=1 的 new 恒 panic 1216、
  extend_from_slice add_len 非 0 恒 panic 1216
  （Int64.to_int max_int = -1 所致，双端手验 exit 192）；
  push 满 panic 1215；push 按 elem 1/2/4 存 U8/U16/U32，
  其余（含 0、3）存 U64。
- idmap/idset：new 出参写句柄回 0；h=0 回 1、未命中 3；
  idmap get 键未命中置 out_len=0 回 3、表未命中不动
  out_len；cap 不足回 9（out_len 先写，负 cap 不拷贝）；
  get_u64 长度非 8 回 1 不动出参；set_u64 存 8 字节 LE。
- global 按字节键：u64_add 缺省 0 回绕；set_once 出参
  已存在 1 否则 0；bytes_get 同 idmap get 形；
  负键长视空键。
- num checked 溢出 panic 9001，公式逐字镜像
  （mul 用 uint64 回绕 + 除法校验避 UB）。

## 探针与验证

- 3 例差分探针共 576 检查（core_string_text 346 /
  core_string_state 74 / core_string_map 156），期望值
  先按 interp.ml 手推、后解释器逐例跑 ok exit 0 确认。
- fail-before 全量 607 passed; 3 failed，失败恰为
  3 例新探针（text/state code=139 weak stub 哨兵、
  map code=1），无其他失败名。
- pass-after 全量两跑：首跑 609 passed; 1 failed
  （唯一失败 asm e2e pty，fail-before 该例 ok、与本段
  无关的预存 flaky），复跑 610 passed; 0 failed
  （608-1 stub pin+3 探针），三探针 ok。
- 手验：三探针 build-c + cc -std=c99 -pedantic-errors
  -Wall -Wextra 零警告、运行 ok（state 探针经
  fmt_write_to wh=2 向 stderr 写 hi，stdout 仅 ok）；
  ASan/UBSan（detect_leaks=0）三例干净；
  panic 五形双端一致（growvec_new elem=1 与 extend
  非空 1216 exit 192、push 满 1215 exit 191、
  num add/mul 溢出 9001 exit 169）。

## 残差登记

- 盘点 string 组 76 名与实数 74 差 2（buf_length 已扩，
  本段 73），盘点口径待后续族段复核。
- global 空指针键/值（len>0）解释器未捕获 Runtime_error
  崩溃，C 回 1（安全侧分歧，同既往登记类）。
- growvec free 后使用/二次 free、bytes_buffer 已驻留
  指针跨 append 内容：解释器为受管内存，C 为裸指针，
  探针不钉（同既往 intern 指针类残差）。
- 超大正长度/小缓冲过读类、窄声明参数截断 ABI 分歧
  沿既往登记，未扩探针。
- stub_f_string_time pin 已随本段移除，time_rest 10 名
  待 io+time_rest 段（61117 序）扩面时重钉。
