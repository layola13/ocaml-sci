# Mutex Vec payload 取出（epoch115）

`Mutex::into_inner` 曾只复制 raw Rc holder 内的 payload，导致一份
完整大 Vec 长期保留。Rc 最小例原版 exit2（strong_count=2），修复
后 exit42、count=1。`Mutex<Vec<T>>` 现在经 mem::take 取走 payload，
holder 留空；Result/其他非 Vec payload 维持原复制边界（不要求 Default）。

不宣称 Mutex 完整析构已实现：空 holder 和运行时 mutex handle
仍未回收；本次只修复可安全取走的 Vec 大缓冲。未改 SA 后端、bob
源码或堆大小。

验证：
- 新增 Rc drop、40轮大 Rows churn：默认2/2、SLA_MOVE=0 2/2。
- 共享捕获和 Vec 尾返回邻接：默认4/4、SLA_MOVE=0 4/4。
- unchanged bob build0、fallback1；fast16x16仍exit235。
- 诊断副本已完成19个shadow maps，越过TABLE512及三轮net，进入
  paint（par h=16）才OOM；失败请求37748744 bytes。
- 全量GHA随push触发；bob全通与274/1042执行证据仍未闭合。
