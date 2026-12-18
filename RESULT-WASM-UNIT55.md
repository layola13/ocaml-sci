# RESULT-WASM-UNIT55 — 完整度续：json 余部

Muse DM 63817 派单 unit55 json 余部 25 名
（完整度优先续）。基线头 a3965f7b，普查
1942/1942，test_wasm 76/76，宿主缺口 326 名。
json 余部 25 名全清（json 族清零），缺口审计
326→301。全部入 ext 宿主既有 json 区（unit44
writer/parse/buffer + unit49 object 的 node
registry），无新路由。

## 55a node 面 15 名（远端 ae2c7a6b，DM 63844）

kind/array_get/as_bool/as_i64/as_f64/
array_push_string/i64/f64/bool/null/node/
string_ptr/string_len/value_count/stringify。
kind 坏句柄 4294967295；array_get 别名子 jval
（改子父可见，object_get 同）；as_* 与 object
typed getter 共用 conv 与清零宽（bool u8 上字节
保留、i64 f64 2^63 wrap i64 min、非有限/非整数
回 1）；array_push_node 深克隆（改原不影响已
push 副本）、坏子 2、push_string 空指针正长 1；
string_ptr/len 仅 kind 5/4（4 interp 从不创建，
照镜像判定）；value_count 标量 1、坏 2；
stringify 紧凑 prettyNode 入 buffer 句柄、
非有限 f64 回 1、1e21 平记法、-0。json_node
157 检查双路 ok。缺口 326→311。

## 55b scanner+stream 10 名（远端 0f369696，DM 63850）

scanner_new/feed/end_input/next/free +
stream_new/next/get_slice_ptr/get_slice_len/
free，单 token 扫描器镜像 interp
json_scan_token：分隔符 ws/逗号/冒号任意位置
跳过；kind {0 }1 [2 ]3 true4 false5 null6
number7 string9 eof15；slice 为解码字符串/
数字原文，其余无。scanner_next 状态 0 ok /
9 partial / 1 invalid / 2 坏句柄，token out
（u32 kind@0、ptr@8、len@16）先清零再判句柄，
partial/invalid 不进 pos 不换 slice；stream
ended 恒真，next 失败回 4294967295 且 slice
保留上一 token。quirk 照镜像：字面量短于词长
即 partial（哪怕已不匹配）、高代理恰在输入尾
invalid 非 partial、截断 \u hex partial、数字
恰到输入尾未 ended partial 且 pos 不进（续
feed "3" 与已喂 "2" 拼成 "23"）。json_scan
211 检查双路 ok。缺口 311→301，json 族清零。

## 收官验证

dune build -j2 rc0，test_wasm 76/76。普查复跑
1942/1942 全 pass，无回归。契约项未动。披露：
句柄 ext 本地计数（与 interp fs_next 全局计数
数值不同，跨家族可能数值碰撞，沿既有口径）、
返回 ptr 为 hostAlloc 新分配（interp intern
缓存，内容/长度等）、f64 NaN 位模式未断言、
kind 4 原始串 interp 无创建路径未验。未跟踪
tools/__pycache__/、wasm_probe.txt 未提交。

## 下一单元建议

regex 22 名（match/split/group/buffer/
replace），缺口预计 301→279。
