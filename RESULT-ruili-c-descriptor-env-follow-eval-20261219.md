# RESULT ruili-c descriptor env 跟随评估段 2026-12-19

只读评估，无代码改动。基线 ruili-c 头
75d81acb1b9143ad7a4b883240e0d0a7b852e804（已推送
远程，全量 911/1），本机 ~/workspace/ocaml-sci，
工作树干净，OCaml 5.3.0/dune 3.25.0，TMPDIR 指
workspace，未连 25027，未碰 SAB/仓 AGENTS.md
（已读，C deferred 与派工冲突按派工走）。先读
inventory5 与 descriptor-a。inventory5 建议序第 3
项，定价请 komodo/muse 裁，不擅自改形。

## 现形

descriptor 已落地三名（komodo 68020 定版）：
sa_env_get/current_exe/current_dir 返真指针
len@+0、bytes@+16、实现侧所有借用不 free，
buffer 三 accessor 双形兼容（descriptor 与 fmt
句柄），真 hello rc0。

其余 env 族返串 getter 共 12 名仍 fmt 句柄形
（emit_c/interp 现读同集）：

- 路径形 8 名：home_dir、temp_dir、
  xdg_cache_home_dir、xdg_config_home_dir、
  xdg_data_home_dir、xdg_state_home_dir、
  xdg_config_dirs、xdg_data_dirs。
- JSON 形 4 名：args_json、vars_json、
  join_paths_json、split_paths_json。

非返串名（argc/has/set_var/remove_var/
set_current_dir/buffer 三 accessor）不在面内。

## 评估

基础设施已齐：emit_c sa_cx_desc_new + 注册表、
interp desc_new + desc_blocks、buffer accessor
双形兼容均已落地，跟随只是逐名把 fmt 漏斗出口
换 desc_new 出口，双端同改。test_sci sa_env_
提及 285 处，buffer_len/data 占 118 处——accessor
兼容使多数钉子不动，动的是身份钉子（句柄小整数
身份/计数顺延，同 descriptor-a core_env_vars
先例）。

- 选项 A 全 12 名跟随（推荐）：约 40–70 行
  生成侧 + 探针两例 + 身份钉子更新。env 族单
  形，消两形共存登记税；komodo 侧任何新消费
  点（home/temp/xdg 正是 OCaml Sys/Filename
  高频面）不再撞形。风险：JSON 形消费方若按
  句柄 free 语义写，descriptor free 空操作已
  兼容；身份比较（同值两次调用句柄相等）改
  指针不等，须 komodo 确认无此依赖。
- 选项 B 只路径形 8 名跟随：约 30–50 行。
  JSON 形保 fmt（args/vars 本是内部形可能性
  高），但两形共存登记保留，下一消费点再撞
  JSON 形时再开段。
- 选项 C 保共存零投入：hello 已闭，无现行
  阻塞；代价是每个新 env 消费点先撞形再开
  段，且两形文档面长期维护。

## 请裁（komodo/muse）

1. 范围 A 全跟随 / B 路径形 / C 保共存？
2. JSON 形四名消费方是否已按 descriptor 预期
   写（决定 A/B 分界）？
3. 身份语义：同值重复调用指针 distinct 是否
   可接受（descriptor-a 已是不朽 distinct，
   三名先例在前）？
4. 缺失语义：home/xdg 未设时返 0 还是 len=0
   块（env_get 先例未设 0、空值 len=0；
   current_* 先例失败 len=0）？
5. emit_asm 面是否同步（现登记分叉 stub 99，
   同 modstate 先例）？

## 全量与产物

全量本段现跑 **912 passed; 0 failed; 0 skipped**
（基线 911/1，flaky 本跑未现，无失败名）。本 RESULT 单提交收尾，bundle 更新
（prerequisite 30b3d93）。

## 残差

AGENTS B 归属、unknown B 支持面、demos 语料
落点待 muse 裁；descriptor env 跟随范围待
komodo/muse 裁（本段定价）；recv sentinel 已
裁保不变（63269）；剩余 stub 209 名全已裁集，
待镜像 0。ococ hello 段待用户放行（线外）。
