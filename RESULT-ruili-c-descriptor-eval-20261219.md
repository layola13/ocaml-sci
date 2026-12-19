# RESULT ruili-c descriptor 形评估段 2026-12-19

基线：ruili-c 头 6c7c5c14860120f7160ae89cd2493d3ec280af7f
（已推送远程，全量 909/0），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md（已读，
C deferred 与派工冲突按派工走）。只读评估，无代码
改动。探针 scratch ~/workspace/ocaml-sci-tmp/descriptor-eval/。
先读 RESULT-ruili-c-thr-gaps 全文：hello 过 thr 后死于
sa_ocaml_raw_desc 对地址 1 load，sa_env_current_exe
返 fmt handle，hello 期望 descriptor 指针。

## 现状实测

- descriptor 契约（thr-gaps hello.c 原文）：
  sa_ocaml_raw_desc 与 sa_ocaml_gc_env 两消费点同形：
  d==0 为缺失/空；len 为 i64 load d+0；bytes 在
  d+16；消费方拷出或原地读，**从不 free d、从不写
  d**。即生产方所有、消费方借用、寿命默认不朽。
- 现形：sa_env_get/current_exe/home_dir/current_dir/
  temp_dir/args_json/vars_json/split_paths_json/
  join_paths_json/xdg 六名共 13 个 env getter 返
  fmt handle（1 起小整数，fmt_buffers 表/sa_fmt_bufs
  数组）；缺失 env_get/home_dir 返 0（与 descriptor
  null 形已对齐）；取数走 sa_env_buffer_data/len/
  free 三 accessor（转 sa_fmt_data/len/free，free
  失效句柄、data 注册块）。fmt 漏斗单点：interp
  fmt_new 54 调用点、emit_c sa_fmt_new 49 调用点，
  env 只是其中一族。test_sci 中 sa_env_buffer
  提及 119 处，句柄形被探针广泛钉住。
- 最小复现（本段探针）：sa_env_current_exe 双端
  h=1、buffer_len 正常（interp 59/C 57，路径长差）；
  descriptor 形 load h+0：interp rc1 响亮拒
  （load base is not a pointer），生成 C rc139
  segfault。合法 hello 程序静默崩，非响亮分叉。

## 选项定价（请 komodo 裁）

- A env 族 descriptor 化（推荐）：13 getter 改返
  descriptor 块（malloc 16+len，len@+0、bytes@+16，
  sa_reg_add 注册，默认不释放与 hello 借用形对齐）；
  interp 同形分配内存块 VPtr 写 len/bytes 并注册；
  三 accessor 兼容 descriptor（len 读 d+0、data 返
  d+16、free 释放或空操作待裁），以注册表/指针域
  区分小整数句柄。约 80–130 行 + 探针两例。代价：
  env 探针句柄值钉子要改、sweep env 例转化登记；
  其余 fmt 族保句柄形，两形共存须文档登记。
- B 全 fmt 族 descriptor 化：漏斗单点改返 descriptor
  指针，54/49 调用点自动跟随，代码约 60–100 行，
  但契约面最宽：所有 fmt 消费方句柄身份变指针、
  跨族探针钉子全改、free 后 use-after-free 从表
  守卫变真野指针、interp fmt_buffers 键改块址。
  仅当 descriptor 是 sa_std 通用字符串形才值得，
  须 muse/komodo 明裁为面变更。
- C komodo 侧 hello 改走 buffer_data/len/free
  accessor：ruili 零改动；但 descriptor 若是 sa_std
  既定契约，每个 ocaml-sa 消费方都会再撞，
  env_get 缺失返 0 的对齐也说明原契约即 descriptor。
  不推荐单走。
- D 保登记：hello 继续阻塞。

## 请 komodo 定形七问

1. descriptor 归属/释放：生产方不朽泄漏可否，还是
   消费方有 free 入口（名/形）？
2. bytes 是否 NUL 结尾？+8 pad 内容有无约定？
3. 值为空串时返 len0 块还是 0（与缺失可否区分，
   env_get 现形可区分）？
4. 消费方可否写 descriptor（len/bytes 可变）？
5. 重复调用 distinct 块还是缓存同块？
6. 范围 env 族（A）还是全 fmt 族（B）？
7. interp 是否须同 descriptor 形（现 interp 响亮
   拒、C 崩，双端都不通 hello）？

## 全量

本段现跑 908 passed; 1 failed; 0 skipped，失败名
emit_c core_http_client_ws（既往 flaky 族，与本段
无关；基线 909/0）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料落点待
muse 裁；tmpnam/tempnam 保登记；recv sentinel 已裁
保不变（63269）；剩余 stub 209 名全已裁集，待镜像
0。ococ hello 阻塞 descriptor 形，A/B/C/D 与七问
待 komodo 裁，未擅自改形。
