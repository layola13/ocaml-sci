# RESULT residual6 recv/epoll sentinel（2026-12-22）

裁定：muse relay 80542「残项5入账残余14，派残项6。」
残项表 #6 recv/epoll sentinel 已裁保（63269；epoll sentinel 6
muse 65325 裁保，评估 RESULT partial-epoll-eval §四），本段
不改裁、不改语义：探针核现形 + 补 pin 缺口 + 登记关闭。
基线：残项5头 6553246d00c707ec8837f273cfd728f911ed6cc4
（suite 1271/0），隔离 worktree ~/workspace/ocaml-sci-residual6、
分支 ruili-c-residual6。主树与远程 ruili-c 不动；本段不推送、
不发 relay，完工回报父级核推。

## 结论

现形与裁定逐项一致，无偏离裁定的静默错值，无实现改动。
pin 缺口两处已补（epoll sentinel、recv retained），suite
1271 -> 1273。残余 14 -> 13（#6 已裁保关闭；下述登记面
不新增残项）。

## 探针读数（同源小程序三端，rc 编码 st*10+count）

epoll：create -> ctl(stdout, writable, data=777) -> wait。

| 形 | interp | emit_c | emit_asm |
|---|---|---|---|
| buf32 max2 精确 | 1（0/1） | 1 | 1 |
| buf16 max1 精确 | 1 | 1 | 1 |
| buf16 max2 ready | 1（0/1 零增长） | 60（6/0） | 1 |
| buf16 max2 无 ready | 0（0/0） | 60（6/0） | 0 |
| buf32 max=2^40 | 1 | 60 | 1 |
| buf64 max=2^27 | 1 | 60 | 1 |
| max0 | 10（1/0） | 10 | 10 |
| bad ep 999 | 20（2/0） | 20 | 20 |

与评估 §四双端表逐格一致。emit_c sentinel-on-cap 在
sa_cx_tm_epoll_wait（max > DATA_MAX/16 或
!sa_cx_out_ok(buf, max*16) -> 6，select 前、count 清零后）；
interp 无 cap 检查、零增长写 ready 记录；emit_asm 真
epoll fd、max 钳 1024、无 sentinel、只写实际 ready 记录
（buf16 max2 一条 ready 写 16 字节恰合）。三面分叉即
已裁安全侧分叉，保。

recv/read cap（rc 编码 st1*10+st2 / st1*16+st2*4+len_ok）：

| 形 | interp | emit_c | emit_asm |
|---|---|---|---|
| fs_file_read small8 cap64 -> cap8（/dev/null） | 0 | 60（6/0） | 0 |
| udp_recv small8 cap64 -> big cap64（双 ping） | 1（0/0,len4） | 97（6/0,len4） | 超时* |
| udp_recv 同上单 ping（retained 形） | —（首 recv 消费） | 97（6 后同包 len4） | — |

emit_c recv/read cap 位点 sa_cx_out_ok 守卫不变（io_read/
read_exact、fs_read_into、net stream/udp/unix recv 家族、
pty_read、epoll_wait，码 6/-6/-1 按臂既有）；interp 零增长
成功；emit_asm raw syscall cap 直传、无 sentinel（实际
字节受文件/包长限，/dev/null 读 0）。63269 裁保口径不变。

*登记：emit_asm udp 自发自收精确形（big cap64）亦超时
（timeout 5 rc124），与 sentinel 无关的既有 asm udp 面，
本段不扩、不新增残项，报父级知悉。

## Pin 覆盖核与补钉（test/test_sci.ml，+247 行，suite +2）

既有覆盖：core_alloc_registry_cut2 钉 fs_file_read 与
udp_recv 小 buf cap64 -> 6 及精确形；core_recv_huge_cap
钉 2^40 cap -> 6/-6 家族；interp term evbuf32 max4
（need64）成功隐钉 interp 零增长；core_term evbuf64
max4 精确形。缺口：epoll sentinel 6 无 pin；recv
sentinel 后 datagram retained（funnel 注释承诺）无 pin。

新增（emit_c run_case，cut2 之后）：

- core_epoll_sentinel（23 检）：精确形 buf32/max2、
  buf16/max1 成功 count1 data777；buf16/max2 ready 与
  无 ready 均 6/count0；buf32/max2^40、buf64/max2^27
  均 6/count0；max0 -> 1；bad ep 999 + overshoot buf
  -> 2（bad-ep 先于 cap sentinel 判）；sentinel 后精确
  wait 仍 0/count1/data777（注册与 ready 未消费）；
  close 0。
- core_udp_recv_sentinel_retained（7 检，端口 49423）：
  单 ping，small8 cap64 -> 6，big cap64 -> 0 len4
  首字节 'p'，同包 retained。

## Suite

全量 ./_build/default/test/test_sci.exe：1273 passed;
0 failed; 0 skipped（基线 1271/0，+2 新 pin；判失败看
名字，无 FAIL，新 pin 两名 ok）。suite 残留已清理，
工作树干净。

## 提交

- checkpoint(unproven) 30b1622：test/test_sci.ml。
- 本 RESULT 收尾提交（见 git log 头）。
- 未推送（父级核推）；inventory166/169、resweep99、
  ococ hello 等用户本人放行维持不碰；未碰 SAB。
