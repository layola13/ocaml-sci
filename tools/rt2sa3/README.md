# rt→sa3 转写器 v1（tools/rt2sa3）

用户 2027-01-02 定版「转 rt→sa3 转写器为主攻」。目标面是 BEAR 的 sa3
展开器（tools/sa3，sa3 分支 4de2a0a）：SA2 糖层 + 默认不可变
let / let mut，展开回普通 SA，零新语义，SA 本身不动。

链：`.rt` →（本转写器）→ sa3 文本 →（tools/sa3/sa3_expand.py）→ SA
→ `sa check/run`。

## v1 支持面（整数标量核心）

fn（标量参数/返回）、let / let mut / const、赋值与复合赋值、
return 与尾表达式、if / else if / else、while、break / continue、
已定义函数调用（含递归）、整数/bool 字面量、一元 - !、
二元 + - * / % << >> & ^ | < <= > >= == !=。

## 响亮拒绝

其余一切响亮命名拒绝（带行号，exit 2），不静默丢弃/近似。
登记见 REJECTS.md。借用/所有权、Drop、异常、cap、defcache、
泛型单态化 sa3 本身不吃，由本转写器后续批次吃或在此响亮拒。

## 复跑

```sh
SA_BIN=/path/to/sa python3 tools/sa3/probe.py     # sa3 探针 50/50
SA_BIN=/path/to/sa python3 tools/rt2sa3/probe.py  # 本转写器探针 15/15
python3 tools/rt2sa3/rt2sa3.py in.rt > out.sa3
```

2027-01-02 小猫复跑记录：sa3 probe 50/50、rt2sa3 probe 15/15，
SA 口径为本地 OCaml sa-baseline-ffd5d860（非 BEAR sart sa-cold，
全链等价未宣称，验收语料与比法待与 BEAR 定）。
