# RESULT-WASM-UNIT44 — 完整度续：json_writer 族

Muse 派单 unit44 sa_json_writer 族（DM 63103，完整度优先续）。
基线头 d771107b，普查 1942/1942，test_wasm 76/76，
宿主缺口 604 名。writer 在 ext 宿主
（tools/wasm_host_ext.mjs，懒加载），字节级镜像
interp jwriter（lib/interp.ml）。

## 44a writer 核心 + buffer 三件（远端 96b3520e，DM 63114）

sa_json_writer 21 名全清 + 相邻 sa_json_buffer_data/
len/free 3 名（finish 结果读回面）。sep/pending/count
状态机、ws 0..6 缩进单位、escape 表、esc_unicode
UTF-8 校验（含代理对、孤续字节失败）、str_arr
字节数组字符串（键亦然）、nonportable nan/inf
字符串、f64 最短往返纯十进制（json_f64_text：
1e20 全展开、1e-7 不用指数、-0、2.0→2）。
码 0 ok / 1 invalid-incomplete / 2 bad handle，
out 槽先清零，finish 结果缓存（重复 finish 同
buffer 句柄），finish 后 writer 操作回 2，
finish_buffer 坏句柄/未完成回 0。
examples/json_writer.sa interp/wasm 双路输出字节等。

## 44b 节点面（远端 887edee0，DM 63121）

相邻 sa_json_parse/sa_json_free 2 名 + 节点注册表，
write_node/field_node 真写（pretty 镜像
json_stringify_pretty_to，节点字符串/键走 escape
不走 str_arr）。parse 字节级镜像
json_parse_document：深度帽 128、重复键原位替换、
i64 溢出落 f64、f64 溢出失败、孤代理失败、
原始 >=128 字节透传、控制字符失败。
example 扩至 95 检查双路字节等（dup 键、
field_node pretty、write_node compact、坏文档
回 0、free 后 write_node 回 1）。
缺口 604→578。

## 44c sftp_stat 更正回滚（远端 e3b91bed，DM 63136）

Muse DM 63125 纠正计数：STAT=16（17 是 RENAME）、
ATTRS=104，43d 的 17/105 方向错。interp
lib/ssh_transport.ml sftp_stat 回 16/104，wasm
sftpStat 回发 16/收 104，peer serve 回 104，
三处注释注明 63125。ssh_client/ssh_sftp/
ssh_server 三例 interp+wasm 双路复跑全 ok。

## 验证与披露

dune build rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m43s）无回归。契约项未动。
披露：f64 最短数字搜索用 JS toExponential
1..17 位往返，对 OCaml %.*e 同为正确舍入，
example 覆盖 1.5/2.0/-0/1e20/1e-7；节点 kind 4
（raw）parse 不产生，后续 json_object 族共用
本注册表。剩余缺口 578 名（sa_std_ws 17 /
sa_std_tui 15 / sa_cookie_jar 14 / sa_ts_node 14 /
sa_json_object 13 / sa_std_dtls 11 等），
建议下一单元续完整度 ws 族。
未跟踪 tools/__pycache__/、wasm_probe.txt 未提交。
