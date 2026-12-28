# RESULT ruili-c 段132 env131 契约（2026-12-28）

依据 muse relay 103895：「21:00整点检查放行：
段131入账612890a。下一段132不等逐项裁：接口
待裁清单里不涉held/SAB/47类型差的第一项先做
shadow/env门控默认零变化，真实现带测试，推后
报号」。段131 接口待裁清单第一项 = env131 名
SA_EMIT_C_STREAM131。基线段131头 612890a，
DESIGN checkpoint 2f4fa12，实现 13e875d，
registry 0c51055。

## probe：当前解析语义（现读+实测）

- 唯一读点 bin/main.ml do_build_c：恰
  `= Some "1"` 激活 stream131，再 `||` 同形
  读 stream130。lib/emit_c.ml 不读这两个 env，
  入口 emit_c_stream130_dir /
  emit_c_stream131_dir 无条件执行，门控全在
  bin；两处读法无不一致（lib 不读），但解析
  无名、无登记、无测试。
- 实测（段131头二进制，examples/hello.sa）：
  131=1 rc1 走 stream131（非 chunk 目录响亮）；
  未设/0/true/yes/01/空串/" 1"/2 全 rc0 默认
  路径，产物 md5 c522e7de... 与未设逐字节同。
  非法/拼写近似值静默当关。
- 组合：双开走 stream131（131 优先，代码顺序
  副产物）；131=0+130=1 走 stream130；
  131=garbage+130=1 静默降级 stream130；
  131=1+130=garbage 静默忽略 garbage。

## 契约（真实现，13e875d）

| SA_EMIT_C_STREAM131 | SA_EMIT_C_STREAM130 | 结果 |
|---|---|---|
| 未设 / "0" | 未设 / "0" | 默认路径（零变化） |
| "1" | 未设 / "0" | stream131 shadow |
| 未设 / "0" | "1" | stream130 shadow |
| "1" | "1" | stream131（131 优先） |
| 其他任何值 | 任意 | 响亮拒绝 exit 2 |
| 任意 | 其他任何值 | 响亮拒绝 exit 2 |

- 单一真相源 lib/emit_c.ml：
  `stream_env_mode` 类型（Stream_off /
  Stream130 / Stream131）+ 纯解析
  `stream_env_mode_of ~stream130 ~stream131`
  + `stream_env_mode ()` 读 env 委托纯解析。
  bin/main.ml 只调它分派，不再自己读 env。
- 合法集两变量同：未设/"0" 关、"1" 开。
  其余一切值（空串、true/yes/on、01/2/-1、
  带空白）raise Emit_error，消息含变量名、
  原值（截断 64 字）与合法集「unset, 0 or
  1」；bin 捕获 `error: build-c: ...` exit 2
  （同 --format 未知值 usage 口径；build
  失败 exit 1 不变）。两变量先各自校验，
  任一非法即拒，即使另一已开。
- 选响亮拒绝而非登记兜底：shadow 门控用途
  是验证流式路径，静默当关让验证误测默认、
  读数全错无信号；warn 后当关仍产默认产物
  冒充 shadow 产物，不取。与 Emit_error
  「fail loudly, never silently」口径一致。
- 默认零变化：未设/"0"/"1" 现行合法用法
  行为逐字节不变；变化只在现行静默兜底的
  非法值上（静默当关/忽略 -> exit 2）。
  流式仍 shadow，不切默认。

## 等价核 / bin 级实测

- 未设、0+0：rc0，hello 默认产物 md5
  c522e7de... 同 probe。131=true/01 rc2；
  130=garbage rc2；131=1+130=garbage rc2；
  131=garbage+130=1 rc2；双开走 stream131；
  131=0+130=1 走 stream130。错误消息形如
  `error: build-c: SA_EMIT_C_STREAM131='true'
  is not a legal value (unset, 0 or 1)`。
- hello 单 chunk（131=1）回退 md5
  ea68f57de6283bccf0d2b0566e85b9b8 = 段131。
- 合成 3 chunk（131=1）：c_bytes 45610、
  header 7850、union 85 定义/27313B、
  deduped 232、conflicts 空，同段131；
  cc 按 link_order 链接运行 rc0，stdout
  「mid\nok\n」。
- 语料 478 四模式 1452 份 md5 + dual 逐例
  同段131 final，diffs0（默认零变化证）；
  fam_aligned 94388/94606，uncovered 218；
  默认 17616826、逃生 32390255、shrink_only
  17620004、pool_only 32385693。

## pin / suite / 478 / registry

- pin stream132 3 名（env131_default_off /
  env131_activates_and_precedence /
  env131_illegal_loud，纯解析单测：未设/"0"
  关、"1" 开、双开 131 优先、9 个非法值逐个
  raise 且消息含变量名、130 非法在 131=1 时
  仍 raise），A4 含 3 名全 ok。
- suite 分段 2660/0/0 非 full（基线 2657
  +3；A450+450+450+871=2221/0，B426/0，
  尾13/0，67 调用恰覆盖一次，stdin</dev/null；
  A1/A2/A3/B/尾日志 md5 同段131 9d453a81/
  1ffaca1d/234c347d/c6cf2b7d/e8e34230，A4
  e90dd400 含 stream132 3 名；test_sci.ml
  还原 pin 版 md5 8cce74e8。A 链首跑外层
  570s timeout 中断于 A3 中途，test_sci.ml
  暂留门控版，A3 孤儿进程跑完 450/0 后
  git checkout 还原 md5 复核，A4 单独重跑
  定版；TMPDIR 落 .tmp/stream132/tmpdir）。
- 478 全扫 match344/mismatch0/
  emit_reject115/match_stub5/stub_surface3/
  timeout11，silent0；timeout 中 4 例单跑
  30s interp/C rc0 stdout 同（29755ec96b/
  e4bc24474d/acfa451075/ad9bab9cfa），有效
  口径 match348/timeout7，同段131 有效口径。
- registry entries/candidates/tombstones
  23/0/18 不变，change_log 170->171 末条
  stream132-env131-contract ruling103895；
  evidence 11 行；validate violations 空、
  generate 后 check-view diffs 空、gate
  --expect 23,0,18 ok，registry_sha256
  aded20498f5f2e2f2b5bbb3d7070c49e7bf4f39
  65872429b8646d9cb71d093c1。

## 冻结面

相对 612890a：bin/main.ml +17/-4（仅 env
解析接线）、lib/emit_c.ml +54/-2（解析入口
+两处注释，emit 逻辑零改）、test/test_sci.ml
+53（pin 3 名）；lib/compile.ml diff0。
其余为 DESIGN/RESULT/registry/evidence/
harness 同步。

## 接口待裁清单（剩余，原样登记）

env131 名契约本段定版（如上）。剩余：
lib 入口 emit_c_stream131_dir、common 头名
sa_stream131_common.h、carrier 规则
（runtime 优先否则首 chunk）、hook 命名
sa_reg_init__<stem>、dispatcher 形状
（carrier 内 sa_reg_init 顺序调 hook）、
manifest131 字段集、link_order 文件、
inits/segments 匹配规则、单 chunk 回退。
不擅自切默认。

## 残差

刀五仍未做；fam_uncovered 218 不变；
47 pin 类型差待 BEAR；流式未切默认（接口
待裁如上）；held（resweep99、residual11/21/
24/25、inventory166/169）与 SAB 未动；
不合并 ruili-c；不推送不发 relay 不改水位/
memory，待 watch 核推回读。
