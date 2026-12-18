# RESULT ruili-c json 空 key A+ 检查次序段 (2026-12-18)

评估建议 A+ 落地：保 sentinel（空 key 码值保 3），修检查次序。
muse 裁定到后按裁定调整（码值 3 或 1 二选一仍待裁）。

## 基线

- 分支 `ruili-c` 头 `e66c88f7a6c8e06f0785569ffee14b7bc4a90252`
  （已推送远程，全量 728 passed; 1 failed，唯一 tls mtls 预存
  flaky），本机 `~/workspace/ocaml-sci`，工作树干净。
- OCaml 5.3.0 / dune 3.25.0，TMPDIR 指 workspace；未连 25027，
  未碰 SAB / 仓 AGENTS.md / emit_asm / 解释器。
- 先读 `RESULT-ruili-c-json-empty-key-eval-20261218.md` 全文。

## 提交链（本地，未自行推送）

- checkpoint `20d147c7f262939fc2ed42790a465af9a9f22135`
  （探针入 test_sci，+113 行）
- 实现 `26be3595be4a658c5d78e6c6535b1febbced4d52`
  （lib/emit_c.ml +34/-14）
- RESULT 本提交（新头）

## 实现清单

`sa_cx_json_obj_child`（get_string/get_bool/get_i64/get_f64
共用，empty_code 区分）改次序：

- empty_code == 3（get_bool/i64/f64）：handle/kind 先查，
  坏 handle 或 root 非 object 返 2（与解释器同序，空 key 或
  不可读 key 也不例外）；object 且空/不可读 key 后查返 3
  （解释器此处未捕获 Not_found 崩，sentinel 安全侧分叉登记，
  码值保 3）。
- empty_code == 1（get_string）：保现序，key 先查空 key 返 1
  先于 handle 检查，与解释器同。
- klen < 0 走空 key 查找不变；查找不到返 3 不变；注释同步
  更新登记口径。

## 探针与读数

`core_json_empty_key_order` 12 检查：get_bool 坏 handle 空
key 返 2、get_bool array 空 key 返 2、get_i64 坏 handle 空
key 返 2、get_f64 array 空 key 返 2、get_bool object 空 key
返 3（"" 存在也 3）、get_bool 坏 handle klen=2^40 返 2、
get_bool object klen=2^40 返 3、get_string 坏 handle 空 key
返 1、get_bool klen=-1 查 "" 返 0 值 1（两检查）、get_i64
正常 key 返 0 值 42（两检查）。

- 期望先手工核：次序子集程序（避开 object 空 key 崩溃臂）
  解释器 `main.exe run` ok exit 0；整探针 C 修前 err exit 1
  （次序五臂失败，符合预测）；object 空 key 两臂期望据评估
  15 例实测表（解释器崩、C 返 3），不声称整探针干净差分。
- fail-before 全量：**729 passed; 1 failed; 0 skipped**，
  恰新探针，无其他失败名。
- 手工 pass-after：build-c `cc -std=c99 -pedantic-errors
  -Wall -Wextra` 干净 ok exit 0；ASan/UBSan
  （detect_leaks=0）ok exit 0。
- pass-after 全量首轮被 runtime 重启打断（日志仅开头、无
  FAIL，如实登记），重跑 727 passed; 3 failed（core_pty、
  asm e2e pty、tls mtls，全预存 flaky 名），复跑
  **729 passed; 1 failed; 0 skipped**，唯一 `asm e2e pty`
  预存 flaky（首轮三名本轮两名 pass，flaky 互证），无新
  失败名。总例 730 = 基线 729 + 新探针 1。

## 残差

- json 空 key 崩溃分叉仍登记（object 空/不可读 key 解释器
  崩 exit 2、C 返 3）；码值 3 或 1 待 muse 裁；次序分叉已消。
- key=整数 wild 指针 C segfault 139 属未知指针洞通类，未动。
- recv/read cap sentinel 待裁不变（63269 不变）；未知指针洞
  （provenance）；abort-vs-sentinel、AGENTS.md deferred、
  emit_asm 分叉未变；剩余 stub 仅已裁强符号/不镜像集
  （tls/ssh/quic/db + C/ts/keyring）。
