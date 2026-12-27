# PROBE ruili-c 段94 capability-contract metadata（2026-12-27，unproven）

依据 muse relay 99621「seg94按99565裁定接口段
emit_c识别capability-contract元数据pin3f4637f
严格校验畸形响亮拒」；99565 裁定段94插接口段，
其后 int64/fptosi 溢出 probe、再回块清单（本段
均不做）。基线 c6345f17ae94f800dbff3a306bf0b861
a9141463（段93头，开工现读复核，tracked 干净，
仅既有 untracked scratch 未删未入仓）。

## pin 形状证据（盘上现读）

`git fetch origin bear-ocaml-asm` 后本地
origin/bear-ocaml-asm = FETCH_HEAD =
3f4637f05389c8d94f85518df447669f945196ef，与
pin 全号逐字合（只 fetch 读形状，未合并/未
rebase/未改 pin）。pin 处实际形状（
lib/flattener.ml 1482-1532 注释与校验器、
1620-1632 函数头、1947-1959 assume_cap、
2325-2331 contract、3395-3402 handle；
lib/sla/sla_lower.ml 706-709/22044/24940/
25626-25657 生成侧；docs/SLA_FRONTEND.md
Capability contract attributes 节）：

1. 注册行：`contract <id> cap_fs|cap_net|fails
   line <n>`，id 为 ident，n 为纯数字串。
2. 释放行：`handle fails=<kinds> from
   contract:<id>:<n>|entry_policy`。
3. 根授权赋值：`<dst> = assume_cap cap_fs|cap_net
   from contract:<id>:<n>`（只 contract 引用，
   无 entry_policy 形；裸 assume_cap 行非法）。
4. 函数头后缀：`-> T fails <kinds>`，T 为单
   token（可带 `!` fallible 或 nominal 形如
   `cap_fs(i64)`）；头内出现 `fails` 而非此形
   即畸形。
5. kinds 文法：`none` 单独，或
   io/net/oom/parse/arith/unknown 的逗号表
   （pin 允许重复项；`none,io`、空表、尾逗号
   皆非法）。
6. token 参数本身是既有 nominal 形
   `__sla_cap_fs: cap_fs(i64)`，本树
   parse_nominal_type 已接受，无需新类型面。

pin 语义：flattener 严格校验后 contract/handle/
头后缀 no-op，assume_cap 绑字面量 0（与 renounced
cap 传 0 同）；畸形 trap ForbiddenSyntax。
语义执法（持有证据链/线性）留在 SLA 前端与
BEAR checker，本段不发明。

## fail-before（基线现读，.tmp/cap94/probe.py）

- 合法组合样本（contract×3 + @extern 头 fails +
  函数头 fails io,net + handle contract/entry_
  policy 两形 + assume_cap cap_fs/cap_net 两形）：
  rc=1 `unrecognized line 'contract
  sla_main_cap_fs cap_fs line 2'`；fallible 头
  `-> i64! fails arith` rc=1 UnsupportedType。
- 去 metadata 等价样本（删 contract/handle、
  头去 fails 后缀、assume_cap 换 `= 0`）rc=0，
  生成 C md5 46e00aba9865320b869a327c8f9b9f62。
- 畸形 23 例（contract 5/handle 7/assume 6/
  头 5，见 probe.py CASES）基线
  全 rc=1 响亮拒，但为通用 unrecognized/
  multi-word/UnsupportedType，无 metadata
  专用口径。
- 十一形四模式 44 份基线现读复核与段93 final
  逐份 md5 同（默认总量 427630）。

## 选择与预期

- 实现点选 flattener（SA 文本入口，emit_c/
  interp/asm 共用），逐字镜像 pin 校验器与
  拦截位置（contract 在 classify_direct、
  handle 在 classify_line 折叠前、assume_cap
  在 classify_assignment、头后缀在
  parse_header fallible 剥离前），不新发明
  形状、不放宽、不收紧。只在 emit_c 预扫会
  使 build-c 与 check/interp 口径分叉且与 pin
  不合，故不选。
- 预期：合法样本 rc=0 且生成 C 与去 metadata
  等价样本逐字节同；畸形样本全 rc!=0 且报错
  带 metadata 专用消息；十一形 44 份 + 语料
  363 例四模式 1452 份 md5 与段93基线逐份同；
  suite 净增 pin 若干名分段定版；478 语料
  match345/mismatch0/timeout10 口径不变；
  登记 change_log 132->133。
- 未覆盖/未证（预登记）：语义执法（contract
  id 与注册行对应关系、kinds 子集、token
  线性）pin flattener 亦不查，本段同不查，
  属 BEAR checker 面；多 token 返回类型带
  fails 后缀 pin 判畸形，本段同判。
