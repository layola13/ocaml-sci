# RESULT ruili-c 残项4 descriptor env 路径形跟随段 2026-12-22

muse relay 80440 裁定「残项3入账，续派残项4同口径」。
同口径最小面 = 选项 B：只路径形 8 名跟随 descriptor，
JSON 形 4 名保 fmt 登记不扩。基线残项3头
`bf8ca4cc21c0f0b348f64d1591ffa5f904e1a4d6`（suite 1262/0），
隔离 worktree `~/workspace/ocaml-sci-residual4` 分支
`ruili-c-residual4`，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/主树/远程 ruili-c/
inventory166/169/resweep99/ococ hello。checkpoint
`4959da4`（unproven）+ 本 RESULT 收尾。不推送、不发
relay，完工回报父级核推回读。

## 现形与缺失语义（探针+语料钉子核）

descriptor 已落地三名 env_get/current_exe/current_dir
（len@+0、bytes@+16、不朽 distinct、buffer accessor
双形兼容）。路径形 8 名 home_dir/temp_dir/
xdg_cache_home_dir/xdg_config_home_dir/
xdg_data_home_dir/xdg_state_home_dir/xdg_config_dirs/
xdg_data_dirs 现形 fmt 句柄。缺失现形（emit_c/interp
同集，core_env_paths 钉子在案）：home_dir 与
xdg_*_home（无显式值且 HOME 未设）返 0；HOME 设为空
home 返 len=0、xdg 以「/」拼子目录；temp_dir 恒有值
（TMPDIR/TMP/TEMP 非空优先，否则 /tmp）；xdg_*_dirs
恒有值（显式非空优先，否则默认串）。本段保现行可观察
语义最小变更：0 形不动（同 env_get 缺失先例），其余
出口由 fmt 句柄换 descriptor；身份 distinct 不朽
（同 descriptor-a 三名先例）。core_env_paths 消费方
只 chkne 0/chk 0 + accessor len/data，无句柄身份相等
或 free 依赖，未撞冲突。

## 实现（双端同改，buffer accessor 不动）

- emit_c（lib/emit_c.ml）：sa_cx_env_home_dir/
  temp_dir/xdg_home/xdg_dirs 的 sa_fmt_new 出口换
  sa_cx_desc_new（共 7 处出口：home 1、temp 2、
  xdg_home 显式+拼路径 2、xdg_dirs 显式+默认 2）；
  descriptor 注释更新为路径形跟随口径。无新符号。
- interp（lib/interp.ml）：env_xdg_home/env_xdg_dirs
  与 sa_env_temp_dir/sa_env_home_dir 的 fmt_new 换
  desc_new；注释同步。
- buffer 三 accessor 双形兼容保留原样：descriptor
  data=+16/len=字段/free 空操作，fmt 句柄旧路。
- JSON 形 4 名 args_json/vars_json/join_paths_json/
  split_paths_json 保 fmt 句柄，登记不扩（pin 以
  join_paths_json 钉 free 真释放、free 后 len=0，
  与 descriptor free 空操作可区分）。
- emit_asm 不同步，登记分叉（同 descriptor-a/
  modstate 先例）：asm 面 8 名仍 fmt 句柄形。

## 探针与全量

探针 scratch `~/workspace/ocaml-sci-tmp/residual4/
probe.sa`（8 名 len@+0/bytes@+16、home distinct、
accessor 兼容+free 后仍可读、xdg 显式/回退/默认、
缺失五名返 0、空 HOME len=0 且 xdg 拼「/.local/share」、
join JSON fmt 形），落 pin descriptor_env_paths
双端两例（emit_c run_case + interp expect_run）。

- fail-before：interp `load base is not a pointer`
  rc1、build-c 后 cc -std=c99 -pedantic-errors 运行
  segfault rc139（fmt 小整数句柄当指针读）。
- pass-after 手工双端逐字节一致 rc0：
  `home=12:/home/tester distinct=1 bl=12 b0=47 bf=0
  bl2=12 temp=3:/t1 xdh=25:/home/tester/.local/share
  xch=20:/home/tester/.config
  xsh=25:/home/tester/.local/state
  xcache=19:/home/tester/.cache
  xdd=29:/usr/local/share/:/usr/share/ xcd=8:/etc/xdg
  sxdh=9:/xdg/data sxdd=5:/a:/b join=5 jf=0 jl2=0
  miss=11111 mtemp=3 empty_ne=1 empty_len=0
  exdh=13:/.local/share`
- 全量 suite **1264 passed; 0 failed; 0 skipped**
  （基线 1262/0 + 新 pin 两例，无失败名，flaky 未现；
  core_env_vars/core_env_paths/descriptor_a 原钉子
  未动即过）。

## 残差口径

残项 16 -> 15：#4 descriptor 其余 env 族跟随按选项 B
关闭路径形面；JSON 形 4 名保 fmt 与 emit_asm 分叉
登记在案，若 komodo 侧新消费点撞 JSON 形或 asm 面
再开段。其余残项、166/169/resweep99/ococ hello
用户本人放行维持不碰。
