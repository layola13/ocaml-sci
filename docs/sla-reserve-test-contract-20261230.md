# Fallible reserve 旧测试契约修正

epoch116 GHA 52734973630：1851 passed、2 failed。旧 r9j 测试要求
512MiB slot 请求被截断到32MiB仍返回 Ok，且要求截断警告；这与
epoch116 的真实 fallible reserve 契约冲突。

test_sla 走解释器，其 malloc 有独立分配大小门，不能把 native 的
nullable arena OOM 行为混作解释器验收。因此原大请求改为 u64
overflow，检查临时与 named Vec 均返回 Err、旧容量不变、后续 push
正常；小请求的实际 exact 成功断言保留。警告检查改为真实的
TryReserveError payload 降级警告。

native 大请求/arena压力仍由 vec_try_reserve_success/overflow/pressure
三项检查，并未删除、跳过或放宽它们。SA 后端和解释器均未修改。
