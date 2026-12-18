# RESULT-WASM-UNIT47 — 完整度续：cookie_jar 族

Muse 派单 unit47 cookie_jar 族（DM 63225，完整度优先续）。
基线头 0fc0a936，普查 1942/1942，test_wasm 76/76，
宿主缺口 546 名。sa_cookie_jar 14 名 + 相邻 cookie
值层 29 名全清，缺口 546→503。

## 47a cookie 值层 29 名（远端 b00eb6aa，DM 63240）

parse_set_cookie/new/free/name/value/domain/path/
serialize[_pair]/expires/max_age/flags/same_site/
is_host_only/set_*/clear_expiry/is_expired/
domain_match/path_match/header_pair_count/at/
last_error 入 pure 宿主（PURE_NAME 路由扩
sa_cookie_），字节级镜像 interp RFC 6265 值层：
token/cookie-octet 校验、OWS trim、引号剥离、
属性大小写折叠、坏属性忽略、Domain 剥点小写、
Path 须 / 开头无 CTL、5.1.1 cookie-date 解析
（time/day/month/year 顺序无关、2 位年 70 分界）、
IMF-fixdate 序列化、Max-Age 饱和 2^62、SameSite
0-3、out 槽清零与缺席回 3、错误文案
（invalid Set-Cookie value / cookie name / cookie
value / Cookie header pair / null bytes）。
字节串走 latin1 保非 ASCII path 字节 1:1。
examples/cookie.sa 149 检查 interp/wasm 双路 ok。
缺口 546→517。

## 47b cookie jar 14 名（远端 374d1f5c，DM 63251）

jar_new/free/set_policy/policy/store/header/count/
at/clear/evict_expired/save/load/request_header/
store_response 入 pure 宿主，镜像 interp 存储
模型：policy 0 全收/1 全拒/2 仅 host-only（忽略
Domain 属性）、Domain 须 domain-match 请求 host、
Secure 须可信源（https/wss/localhost/127.0.0.1/
::1）、default-path、Max-Age 优先于 Expires 且
饱和加、过期删除 outcome 2/忽略 3、替换保
creation seq 与位置、header 先懒淘汰过期再按
path 长降序 + seq 升序、host-only 精确匹配、
save Netscape 文件（#HttpOnly_ 前缀、域前点=
非 host-only）、load 严格原子（任一行坏整 jar
不动，错误文案带行号，>16MiB 回 6）、
request_header/store_response 走墙钟。
examples/cookie_jar.sa 98 检查双路 ok，save
文件双路字节等（畸形 load 需预置
/tmp/cookie_bad.txt 两字段行）。缺口 517→503。

## 验证

dune build -j2 rc0，test_wasm 76/76，普查复跑
1942/1942 全 pass（3m39s）无回归。契约项未动。

## 披露

- cookie/jar 句柄为 pure 宿主本地计数（两者共用
  一计数器），与 interp 全局句柄号不同（不透明，
  语义等）；与 tui 等其他 pure 家族句柄可能数值
  碰撞，跨家族误用不保证回 2。
- jar_save/load 路径按 UTF-8 解码（fs 家族惯例），
  interp 为原始字节路径；非 ASCII 路径字节不等。
- load 整文件读入后查 16MiB 帽，interp 先查
  长度；结果码相同。

剩余缺口 503 名（ts_node 14 / json_object 13 /
dtls 11 / ts_query 10 等）。建议下一单元续
完整度 sa_ts_node 14 名。
