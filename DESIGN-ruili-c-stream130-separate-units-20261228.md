# DESIGN ruili-c 段130 流式读入 + separate units 接口（2026-12-28）

依据 muse relay 103535「裁定:流式读入+separate units接口,
cap不抬。prepare分片驻留,逐TU释放。」基线 7441f09b
（段129头，suite2651/0/0分段，478 mismatch0，
fam94388/94606 uncovered218，change_log168）。
背景（relay 103531）：ococ194 SA 161854581B/5447746行，
默认64MiB cap触发；抬cap探针600s未完 RSS约4.2GB，
瓶颈整SA解析/prepare全量驻留。

komodo供料：103551 separate-supply 3e60aba
（docs/SEPARATE-SUPPLY.md契约）、103560 chunks-only
8c6c673。本地clone ~/workspace/komodo-c-chain-20261228/
ocaml-sa 现读无 SEPARATE-SUPPLY.md（docs/ 19份无此名），
如实登记：契约按 relay 摘要推进——prog.units/prog.chunks
目录、每chunk一份 .sa+manifest.json、chunk段序
注释/preamble/extern头/foreign @export声明/const头/
函数体、runtime chunk声明全部extern、manifest含
foreign/inits/segments名单，chunks-only产物
<out>.chunks、manifest chunks_only布尔/linker null。
komodo新代码未获用户运行放行，不运行；盘上既有产物
out/ococ194-lset.units（373份 .sa，最大
Catalog_marshal.sa 2227077B，runtime.sa 583386B，
无manifest.json）只读作流式量测输入，形状与契约
摘要合（extern头/@export foreign声明/@const/函数体）。

## probe：驻留点现读

整文件路径峰值构成（全量同时驻留）：
1. lib/util.ml read_channel_capped：整文件 string，
   cap 64MiB（SA_MAX_SOURCE_BYTES可覆，本段不抬不动）。
2. lib/flattener.ml read_file_lines：content + split后
   每行string拷贝 + line记录表；collect_file @import
   展开全表；flatten_lines materialize/check_forbidden/
   collect_macros/collect_defs 逐遍全表拷贝；
   ctx.insts_rev 指令表（每条含raw_text等）+ sig_tbl +
   consts_rev 全量；产物 module{sigs;consts;insts数组}。
3. Referee.verify 对 insts 数组全量。
4. lib/emit_c.ml emit_c_prepare：emit_c_full_blocks_pieces
   全文C string + blocks/families/piece_groups 登记表；
   shrink blocklist分析、constpool再产全文拷贝；
   prepared 同时持 ep_result 与 ep_source 两份全文；
   emit_c_files_opt 分区再产 shards 拷贝表；
   bin/main.ml 持 files 全表内容后才逐个写盘。
即峰值 ≈ 源文本+行表+指令表+C全文×数份+分片表，
与程序总规模线性叠加，cap只挡源文本一份。

单chunk现读实测（既有binary，段129头）：List.sa
197191B check OK 7093 insts；runtime.sa 583386B
16416 insts；最大 Catalog_marshal.sa 2227077B
433 insts；hello.sa 13199 insts。List.sa build-c
0.278s 产678142B C、无main。chunk独立
parse+verify+emit成立，单chunk远在64MiB cap下
（最大2.2MB，约cap的1/29）。

## 定刀：env门控shadow流式路径

- 入口：SA_EMIT_C_STREAM130=1 时 build-c 输入须为
  chunk目录（prog.units/prog.chunks形）；未设env
  行为逐字节不变；设env而输入非目录响亮报错。
- 逐chunk：读manifest.json（若有）按其中 .sa 名单
  出现序定序（去重、只取盘上存在者），无manifest
  按文件名序、runtime*在前；每chunk单独
  Flattener.parse_file（cap逐chunk适用、64MiB不抬）
  + Referee.verify + emit_c_files_opt，产物立即
  写盘后释放引用并 Gc.full_major，下一chunk。
  峰值只随最大单chunk，不随总规模。
- 产物：out目录下每chunk <stem>.c（超256函数时
  另带其 _tu 分片/头/manifest，沿段128形状）+
  stream130_manifest.json（segment130/relay103535、
  chunk表：名/源字节/insts/C文件表/字节、总量、
  进程VmHWM峰值RSS自报）。
- 接口面新增逐项列明待裁（不擅自切默认）：
  (a) env名 SA_EMIT_C_STREAM130；
  (b) lib/emit_c.ml 新入口 emit_c_stream130_dir
      （无.mli故对外暴露，签名待裁）；
  (c) stream130_manifest.json 字段集；
  (d) chunk定序规则（manifest序/runtime优先）；
  (e) 每chunk runtime/helper静态面重复发射
      （static单例分裂风险：registry/glock/const
      shadow/TLS状态——段126已登记集中runtime
      理由；本段shadow只量测+等价核，切默认前
      须裁runtime chunk唯一发射/其余chunk只声明
      的形状，foreign @export声明已给跨chunk
      引用面）；
  (f) inits/segments名单的链接期顺序语义
      （manifest字段未在本地契约文档核到，
      本段只透传登记不解释）。
- 等价核：合成多chunk夹具按契约段序手写
  （runtime chunk extern头+导出helper、mid chunk
  foreign @export声明+const+函数、main chunk），
  流式产物 cc链接运行 vs 整文件concat同程序
  rc/stdout同；hello.sa单chunk目录流式 md5 =
  整文件build-c md5；逐chunk流式C md5 = 逐chunk
  直跑build-c md5。
- 量测：盘上 ococ194-lset.units 373 chunk全量
  流式跑（只读输入、产物落 .tmp/stream130），
  量墙钟/峰值RSS/产物总量；未跑完如实报阶段。
- pin、registry change_log169、RESULT、suite分段
  +478同段129口径。held/SAB/47类型差不碰；
  不合并ruili-c；完工不推送不发relay，待watch核推。
