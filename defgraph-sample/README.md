# 定义图样本数据（给丑小鸭 duck-db 存储查找试验）

口径：relay 85319。SA 增量缓存细化到定义级，验证 duck-db 做存储查找层：
定义哈希 → section 字节、定义引用图失效传播、并发/崩溃一致性。

生成：`python3 gen.py`（种子固定，可复现；伪随机 section 字节）。

## 三档规模（已核对）

| 档 | 目录 | 定义 | 边 | section 均 | sections.bin |
|---|---|---|---|---|---|
| 小 | `small/` | 1,000 | 3,000 | ~1KB（实测均 1035B） | 1,035,669 B |
| 中 | `medium/` | 10,000 | 40,000 | ~2KB（实测均 2044B） | 20,448,998 B |
| 大 | `large/` | 32,000 | 130,000 | ~3KB（实测均 3066B） | 98,137,243 B |

边类型：`call` 普通调用 60% / `inline` 内联边 20% / `const_ref` 常量引用 20%
（小：1800/600/600；中：24000/8000/8000；大：78000/26000/26000）。
section 大小为均值 ±50% 均匀分布，下限 64B。无自环、无重复 (src,dst,kind) 边。

## 三表格式（每档目录内）

### defs.tsv（defs 表）
制表符分隔，首行表头：
- `def_id`：整数 0..N-1
- `name`：`def_000000` 形式
- `hash`：定义体哈希（sha256 hex，64 字符）
- `sig_hash`：签名哈希（sha256 hex，64 字符）

### edges.tsv（edges 表）
- `src_id`：引用者 def_id
- `dst_id`：被引用者 def_id（dst 变 → src 失效，含 inline 边）
- `kind`：`call` | `inline` | `const_ref`

### sections（sections 表）
- `sections.bin`：全部 section 字节拼接
- `sections.idx.tsv`：`def_id` / `offset`（在 sections.bin 中的字节偏移）/ `len` / `sha256`（该 section 字节校验）

## 试验建议口径
1. 存储查找：批量按 hash 查 section 字节、批量写入，与文件缓存（一文件一 key）同口径墙钟对比。
2. 失效传播：随机改一个定义，沿 edges 反向（含 inline）算失效集，墙钟 + 漏失效探针。
3. 并发/崩溃：多进程同写、进程中途被杀后库可用性、坏条目检出（可用 sections.idx 的 sha256 校验）。
