# SA3 展开器（tools/sa3）

SA3 = SA2 结构化糖层（if/else、for/while、break/continue、auto-!、表达式、
let/const、struct+点字段、string、Vec 糖、enum/match/Result、@sa: 逃生）
+ 默认不可变：`let x = ...` 不可重赋，`let mut x = ...` 可重赋。
展开产物是普通 SA，零新语义；SA 本身不动。规则与验证见 RESULT.md。

## 文件

- `sa3_expand.py`（925 行）：展开器，`expand(src) -> SA 文本`，错误抛 `Sa2Error`（带行号）。
- `probe.py`：50 项探针（运行对拍 + 错误拒绝），全过打印 `FAILS: none`。
- `RESULT.md`：2027-01-02 实现与验证记录。

## 复跑探针

需要一个 sart `sa` 二进制（check/run 子命令）。指定路径后运行：

```sh
SA_BIN=/path/to/sa python3 tools/sa3/probe.py
```

不设 `SA_BIN` 时回退 BEAR 本机 sa-cold 路径（他机不存在，须设）。
预期：50 PASS、`FAILS: none`。

## 状态

独立工具，未进 canonical、未接 CLI。rt→sa3 转写器以本展开器为目标面。
