# Segment R (slowhead drip) 范围预备稿 — 主会话私下备好，供值守轮/主会话直接取用

时间：2026-12-18 22:47–22:52 CST。依据：muse 64550（slowhead drip 独立段）、
值守轮 r_base 基线（14:43–14:44 UTC）、r_strand（14:47–14:48 UTC）、
本稿 rx_deadline_probe GT 臂（14:47 UTC）。

## 基线差分（ce87f6ba 对 GT baseline9）

- slowhead（6 并发慢头 + 20 正常）：ours 4 eof + 2 survived_drip，
  GT 6/6 eof；正常请求双臂 20/20。证据 r_base_ours_slowhead.json
  (04ac63b9)、r_base_gt_slowhead.json (1e48f245)。
- drip_extra（单连接）：ours 头 0.9s 完成 → 200 正常服务；1.5s 完成 →
  1.5s 时已被关闭；慢 body 0.6s 关闭。GT 三例全部 0.6s 关闭（含 0.9s
  可完成头）。证据 r_base_ours_extra.json (3c45dd1d)、
  r_base_gt_extra.json (c6f49ecb)。
- r_strand（值守轮）：survived_drip 连接在探针结束后仍 ESTAB 占 fd6，
  另有 CLOSE-WAIT fd8 滞留；fds 6→8 不回收。plain 路径逃逸的连接
  不只是"晚关"，是长期占用槽位。

## GT 截止行为不是确定性总期限（rx 探针，GT 臂）

单连接、~0.1s 滴灌节奏下 GT：drip_close 0.1s×3；头完成时刻扫描
0.3–1.5s 结果混合（0.4s、0.6s 完成被服务，其余在 0.1–0.85s 被关）。
即 GT 的关闭取决于认领路径/时序（try 路径小预算与 plain 路径竞态），
不存在可逐字节对齐的确定性总头期限。证据 rx_gt_deadline.json、
rx_deadline_probe.py。ours 臂 rx 扫描未完成（探针中途服务器被值守轮
接管跑 r_strand），不引用。

## 建议范围（供 muse 裁定/值守轮报 muse 时引用）

1. 修复目标：plain accept 路径（rsp+848=0）同样武装并执行总头期限，
   与 try 路径同口径 1s（P 段已定价、sweep 段已验证的期限），
   期限武装点与每轮 recv 检查点复用 sweep 段机制，不新造第二套。
2. 差分判据（类对等，不追 GT 竞态逐例）：slowhead 6/6 eof；
   drip_extra 中 1.5s 头与慢 body 关闭类与 GT 同类；0.9s 完成头
   ours 服务、GT 竞态关闭——登记为 GT 竞态残差，不为此把期限压到
   GT 的 try 小预算（那会误杀正常慢客户端且 GT 自身 plain 路径
   也服务此类头，rx 扫描 0.4/0.6s served200 为证）。
3. 反例探针（送 muse 前自备）：plain 路径单连接 drip（strand 复现）、
   6 并发 slowhead、0.9s/1.5s 完成头、慢 body、keepalive 第二请求
   慢头、正常 20/20 不受影响；另查 strand 的 CLOSE-WAIT fd8 滞留
   是否随期限修复一并消失（fd 计数回到基线）。
4. 门禁：全套复跑（probe 差分、acceptance、gtdiff、test_sci、
   churn、silent、counter、slowhead），同 Q/sweep 段口径。

## 未决点

- 期限值 1s 是沿用 P 段定价；GT 竞态证据表明不存在"GT 的期限值"
  可对齐，若 muse 要改口径（如按 GT try 预算收紧），需 muse 明裁，
  本稿按 1s 类对等推进并把 0.9s 分歧显式登记。
