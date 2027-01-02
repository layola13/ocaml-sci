# 真实 LLM 真跑准备清单 + mock→真端点切换（muse 114451）

状态：准备完成，**真实 LLM 未跑**（无密钥不真跑）。mock 整链已绿
（komodo adapter 本体对 sart glue，Node 12/12 + Chrome BROWSER_OK，
差分 exact 1924 不变）。本页是真跑前最后一公里清单与切换探针读数。

## 切换原则

- guest wasm 不变，切换纯 host 配置：mock 与 real 共用同一 wasm
  （探针 wasm sha256 `37fe60f3382e…`，两模式逐字节同）。
- real 走 host-proxy 形：`baseUrl` 作 `fetchTransport.proxyBase`
  （origin 重写、glue 剥 Authorization、key 由 host proxy 注入），
  key 永不入 guest 内存，浏览器 CORS 归 proxy 不归 guest。
- 无 key 且无注 key proxy 时 real 模式响亮拒（`SA_LLM_NO_KEY`），
  拒绝发生在任何网络调用之前；坏配置 `SA_LLM_BAD_CONFIG` 同样响亮。

## 真跑前清单（逐项打勾才跑）

1. host 供给（komodo 侧）：真实 baseUrl（https）、model 名、apiKey
   ——只进 host 配置，永不进 guest 内存 / relay / 仓库。
2. proxy 就绪：origin 重写到真实 upstream、注入 Authorization
   （覆盖 guest 头）、透传 SSE 流与 status；或直连形确认 upstream
   CORS 放行（浏览器）/ Node 无 CORS 问题。
3. guest 侧不变项复核：cap_net 已 grant、`ocaml_sa_fetch_*` 三名
   JSPI 耦合已命名、入口 `mainAsync`/`callAsync` promising 形、
   请求体 provider 形（model/stream/include_usage）。
4. 状态面：session 持久化 OPFS、tool 副作用逐 settle 落盘、
   flush 时点（persist 完成/每 tool settle/turn 结束汇报前），
   Worker 死亡恢复到最后成功 persist。
5. 护栏：单 turn 超时与 max tokens 上限、429 退避、401/403 不重试、
   费用上限；错误形 errno5 + 真 status（401/429 已 mock 验）。
6. 验收读数格式：entry、http_status/errno、SSE 字节+帧数、`[DONE]`、
   finish_reason、usage、首 token/整 turn wall、OPFS persist+重读
   可见、linear memory MiB、错误形。mock 通过只算 mock。
7. 回滚：host 配置 mode 切回 mock 即回滚，guest 无需重编。

## 切换探针读数（2027-01-02，证据 rattle-evidence/real-llm-prep/）

探针 `probe.mjs` + host 侧 `switch.mjs`（`resolveLlmTransport`），
红先：switch 缺失整链不可跑；绿 **16/16**：

- mock：rc0 payload 逐字节、url guest example、Authorization host
  key、key 不在 guest 内存。
- real 无 key：`SA_LLM_NO_KEY` 响亮拒，零网络调用。
- real 坏配置（http baseUrl/畸形 url/无 model/未知 mode）：
  `SA_LLM_BAD_CONFIG` 响亮拒。
- real(proxy，注入 capture fetchImpl 模拟端点，**非真实网络**）：
  rc0 payload 逐字节、url origin 切到 baseUrl、Authorization 已剥、
  guest 头保留、key 不在 guest 内存、wasm sha 不变。
- real 模拟 401：guest rc 非零响亮形。

披露：real 模式只对注入的模拟端点跑过；真实 upstream/CORS/真
LLM turn 均未跑，等 host 供给第 1、2 项后按清单执行并报读数。

## 可复跑门（mock 全链 + 失败 loud 留痕）

探针已入仓为可复跑门 `tools/wasm-mock-switch-gate/`
（guest.sa + switch.mjs + gate.mjs + run.sh）：

```sh
SA_BIN=/path/to/sa-cold SA_PATH=/path/to/sci-corpus \
  tools/wasm-mock-switch-gate/run.sh
```

20/20：mock 全链逐字节、key 不入 guest 内存、real 无 key/坏
配置响亮拒、real(proxy 模拟端点) origin 切换、模拟 401/500
guest rc 非零。`ADAPTER_MJS=` 可注入 komodo adapter 本体跑
同一门。失败 loud 留痕：全程日志 `$GATE_LOG` 保留、尾部打印、
非零退出。真实 LLM 仍未跑，mock 通过只算 mock。
