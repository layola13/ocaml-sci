# sart 第七轮 thread 4/8：interp extern JSON/TOML/YAML/regex

帮助对象：我自己后端。

## 结论

四族已转入 rattle whole-chain 解释器，并与 OCaml oracle 逐字节对拍通过：

- JSON：64/64 个 extern 名
- TOML：29/29 个 extern 名
- YAML：31/31 个 extern 名
- regex：22/22 个 extern 名
- 合计：146 个 extern 名，与 `sart-wt/lib/interp.ml` 中四族名字集合逐族等数
- 门禁：**37/37 PASS**（4 个新族综合样本 + 第六轮 interp run/test、gas、panic/divzero/unknown-extern、version/check、build-asm hello 回归）
- 未 push；只产出在本目录；`sart-wt` 未修改，`bob`/`sci` 未触碰

## 产出

- `src/parts/23_extern_jtry.rtfrag`：8,302 行，四族实现本体
- `src/parts/22_interp.rtfrag`：增加四族状态字段、初始化与 `extern_jtry` 分发钩子
- `build.py`：组装时把 23 号片段拼入 `interp` 模块内部，以访问解释器私有辅助函数
- `samples/json.sa`、`samples/toml.sa`、`samples/yaml.sa`、`samples/regex.sa`：自写综合样本
- `tools/gen_samples.py`：样本生成器（常量长度自动计算）
- `gate.py`、`logs/gate.log`、`logs/build.log`
- `bin/sa`：2,793,144 B

## 源对照范围

以 `sart-wt/lib/interp.ml` 为准（只读）：

- JSON：类型 224–246、辅助/解析/写出 1440–2002、scanner 13538–13693、分发 25561–26263
- TOML：类型 276–294、解析/写出 1998–3102、分发 29319–29744
- YAML：解析/写出 3103–5160、分发 28185–28560
- regex：类型 296–343、引擎 12911–13537、分发 33801–34049

## 实现要点

- JSON 与 TOML/YAML DOM 用 arena（pool index）保存，子句柄与父节点共享同一节点，保留原版别名语义；set/push node 时才深拷贝。
- 文档字符串全程 `Vec<u8>`，不预设 UTF-8，贴近 OCaml byte string 行为。
- 句柄计数与原版一致：JSON/regex 走 `fs_next`（初值 4,000,000），TOML/YAML 文档走 `next_handle`（初值 100,000）；样本打印的句柄值与 oracle 相同。
- 状态码、out 参数预填、错误文本按原分发臂复制，包括 JSON kind 未知句柄 `4294967295`、scanner partial `9`、TOML/YAML `last_error` 原文、regex 失败句柄 `0`/free 未知 `2`。
- JSON：解析（深度上限、重复键原位替换、surrogate 对、整数溢出转 float）、compact/pretty stringify、writer（空白档、field 便利臂、string-as-array、escape-unicode、nonportable 非有限）、scanner 分片 feed/partial、stream token/slice。
- TOML：基本/字面/多行字符串、dotted/quoted key、inline table、table/AOT header、重复与冲突检测、严格 scalar 校验（日期/时间/offset、进制、underscore、leading zero）、路径读写、按原顺序 stringify。
- YAML：plain scalar 类型解析（含 legacy octal、`.inf`/`.nan`、整数溢出转 float）、单/双引号、literal/folded block scalar 与 chomping、多文档/指令、flow、anchor/alias/merge key、重复键与未知 alias 错误、stringify plain-safe 判定、to-json 非有限报错。
- regex：BRE/ERE、icase、newline 模式、字符类/POSIX 类、分组/回溯引用、词边界、贪婪重复与区间、2,000,000 步上限、match-all、replace `$&/$1/$$/$`/$'` 展开、split（含捕获组与 limit）。

## 构建与门禁实测

- `python3 build.py`：rc=0；`app.rt` 35,354 行 / 1,477,162 B；`bin/sa` 2,793,144 B；复编耗时 1.248s（首编 2.066s）
- `python3 gate.py`：**37/37 PASS**，与 oracle `/tmp/sart-r4t6-ocaml/_build/default/bin/main.exe` 逐项比较 stdout+stderr+rc 字节相等
- 四族样本输出行数：json 187、toml 150、yaml 254、regex 156，全部与 oracle 逐字节相同
- 负对照：临时把 JSON kind 未知句柄返回值 `4294967295` 改为 `4294967294` 后重编，门禁正确 FAIL（`run json`，rc=1）；还原后重编，恢复 37/37 PASS

## 已知偏差/未覆盖

- float 最短文本：原版用 `%.*e` 搜索最短往返数字且恒 plain decimal；本实现用 Rust shortest display 并展开指数形式。代表值（整数 float、分数、指数输入、非有限写出）已对拍一致，但极端值的最短数字 tie-breaking 未证明与 OCaml 恒同。
- YAML `sa_yaml_parse_at` 负索引：原版走 `List.nth` 异常路径（句柄 0 且错误状态清空），本实现返回 out-of-range 错误文本。样本未覆盖此边角，装配时建议按原版改齐。
- 样本中非 ASCII 文本经 JSON `\u` 转义进入（已验证 escape-unicode 输出）；SA `utf8:` 常量里直接写非 ASCII 时与 oracle 有既有 syntax 层差异，不属本轮四族范围，未在此修复。
- 四族之外的 extern 仍走原 unknown-extern 大声报错，未冒认成功。

## 下一步

装配时把 23 号片段与 22 号钩子并入主线 sart；其余 extern 族（HTTP/FS/net/cookie/crypto/db/SSH/TLS/proc/pty/thread/chan/TUI 等）仍待后续轮次分批转。
