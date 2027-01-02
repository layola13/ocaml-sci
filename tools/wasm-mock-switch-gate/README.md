# wasm mock-switch gate（可复跑门）

mock→真端点切换探针的可复跑门：mock 全链 + 失败 loud 留痕。
无真实网络、无密钥；real 模式只对注入的模拟端点跑。

```sh
SA_BIN=/path/to/sa-cold SA_PATH=/path/to/sci-corpus \
  tools/wasm-mock-switch-gate/run.sh
# 可选：对 komodo adapter 本体跑同一门
ADAPTER_MJS=/path/to/fetch-transport.mjs \
  SA_BIN=... SA_PATH=... tools/wasm-mock-switch-gate/run.sh
```

- `guest.sa`：adapter 形 guest（`ocaml_sa_fetch_*` 三名）。
- `switch.mjs`：host 侧 mock/real 切换（`resolveLlmTransport`），
  无 key real 响亮拒 `SA_LLM_NO_KEY`、坏配置 `SA_LLM_BAD_CONFIG`，
  拒绝在任何网络调用之前。
- `gate.mjs`：mock 全链逐字节、key 不入 guest 内存、real(proxy)
  origin 切换+Authorization 剥、模拟 401/500 guest rc 非零。
  默认内置 host 桥；`ADAPTER_MJS` 注入时用 adapter 本体。
- 失败 loud 留痕：`run.sh` 全程写 `$GATE_LOG`
  （默认 `./mock-switch-gate.log`），失败打印尾部并以非零退出，
  日志保留不删。

背景与真跑清单：`docs/WASM-REAL-LLM-PREP.md`。
披露：真实 LLM/upstream/CORS 未跑，mock 通过只算 mock。
