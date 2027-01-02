# known-fork-registry（生成视图，勿手改）

由 known-fork-registry.json 生成、勿手改。判定只读单源，视图永不作判定输入。
schema_version: 2
counts: entries=23 candidates=0 tombstones=18 change_log=273
layers: A=24 B=12 C=5
registry_sha256: a69c873fa16c141c933f14f4fedac58ccf1faa7a6f58e363536030d54fb05c76

## entries

### KF-DIR-05
```json
{
  "id": "KF-DIR-05",
  "layer": "C",
  "class": "dir",
  "key_type": "class-rule",
  "key": "dir-d2",
  "name": "DIR D2随166",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "响亮"
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "held 缺口",
  "normalize": {
    "equiv_class": "dir",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "held 随166",
  "batch": "D2",
  "ruling": {
    "dispatch_relay": 83256,
    "ruling_relay": 83278,
    "closure_relay": 83929,
    "files": [
      "DESIGN dir-held3-closure(ocaml-sci-dir-held3-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "对应批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T4形锁入表",
  "last_seen": "segment2闭合(83929补号)",
  "gaps": [
    "D2随inventory166 held不催放行"
  ]
}
```

### KF-LDN-01
```json
{
  "id": "KF-LDN-01",
  "layer": "B",
  "class": "loud-name",
  "key_type": "class-rule",
  "key": "writev",
  "name": "writev",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "unknown extern 'writev' (not implemented by the ocaml-sci interpreter)"
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "sa: unimplemented extern writev (weak stub)"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "loud-name",
    "allow_fields": [
      "rc",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "待实施批",
  "batch": "writev/sendmsg乙",
  "ruling": {
    "dispatch_relay": 83112,
    "ruling_relay": 83159,
    "files": [
      "DESIGN-ruili-c-writev-sendmsg-20261223.md",
      "RESULT-ruili-c-writev-sendmsg-design-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "segment2 T3",
  "gaps": [
    "响亮名只锁双端响亮现形;乙真实现落地即退役;pin未锁(G5类)"
  ]
}
```

### KF-LDN-02
```json
{
  "id": "KF-LDN-02",
  "layer": "B",
  "class": "loud-name",
  "key_type": "class-rule",
  "key": "sendmsg",
  "name": "sendmsg",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "unknown extern 'sendmsg' (not implemented by the ocaml-sci interpreter)"
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "sa: unimplemented extern sendmsg (weak stub)"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "loud-name",
    "allow_fields": [
      "rc",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "待实施批",
  "batch": "writev/sendmsg乙",
  "ruling": {
    "dispatch_relay": 83112,
    "ruling_relay": 83159,
    "files": [
      "DESIGN-ruili-c-writev-sendmsg-20261223.md",
      "RESULT-ruili-c-writev-sendmsg-design-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "segment2 T3",
  "gaps": [
    "响亮名只锁双端响亮现形;乙真实现落地即退役;pin未锁(G5类)"
  ]
}
```

### KF-NBR-01
```json
{
  "id": "KF-NBR-01",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "panic-asm-guard",
  "name": "ASM守卫面(PQ7)",
  "shapes": {
    "asm": {
      "rc": null,
      "wait": "SIGSEGV",
      "stdout": "",
      "stderr": "null/OOB SIGSEGV;heap累积帽1GiB+16MiB"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "登记邻面",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "RESULT-ruili-c-panic-residual-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "97341自选最弱面第七十五段 sa_std_ws client8+tls add_ca 9名守卫修 probe107形段内静默0 pin11 suite2280/0分段定版",
  "gaps": [
    "PQ7登记另议不混panic文段;邻面不构成归一资格",
    "PQ7 heap帽实施已落地(muse86022裁1217文案growvec out of memory/neg-max panic1216/扩帽1GiB+16MiB):ASM heap_cap=1090519040常量化40处(字面只剩无关16MiB协议帽10处),单块fork全消,累积>1090519040仍ASM panic107登记残差(probe n02精确填满1GiB+16777192 ok/16777200 fork107);1217三端整行文rc193+OOM守卫(ASM mmap[-4095,-1]判/emit_c null查/interp Bytes捕获),neg/max/i63 panic1216三端,ASM push有符号比;probe29形before match9/fork20->after match25/fork4静默0(fork=g04/g05 ASM NORESERVE真预留/n02累积超帽/n03头1217),pin pq7 17名;动态扩容后续设计段未做,RLIMIT_AS 256MiB下ASM启动segfault登记代价",
    "null-OOB SIGSEGV维持登记未动(PQ7其余点);sa_std_ws client8名+sa_std_tls_client_add_ca_file共9名已修(97341自选最弱面第七十五段,面界ws_client_supported/connect/add_ca_file/send_text/send_binary/ping/recv/close+tls_client_add_ca_file,ws client弱名单整簇+tls弱名单唯一残名同形add_ca):ASM send/recv/close活ws-slot检3处(旧未知/neg/huge/cross句柄send/recv返-5 close返0,interp-22),connect url len65536帽(旧neg/huge/bit63走拨号-5)+https scheme拒(旧走拨号),tls add_ca PEM BEGIN/END CERTIFICATE扫描(旧可读非PEM返0,interp-5);interp len全i64帽connect65536/wsca500/tlsca180(旧plus32 bytes_of_ptr PANIC OOB 2形/tlsca len181无帽期望未达3形)+句柄i63全比+send len16MiB帽;emit_c镜像9名(旧weak stub哨兵全形fork)connect守卫后返-5/add_ca真文件检(ws存在0/-22,tls绝对路径+PEM0/-5)/recv清双slot返-22/余句柄op-22,weak stub145->136;probe before107形match0/fork107/静默105 interp期望未达3 interp!=ASM61形->after107形match107/fork0/段内静默0 interp期望未达0,pin oi1 10名+asm guard text净增11,suite2280/0分段定版,478 match345/mismatch0/timeout10静默0未解释0(478首跑wsclient_src cc_fail暴露emit_c probe_externs漏9名,核正后stub_surface5->3 match343->345;timeout抖动29755ec96b一跑11/未解释1二跑定版10/0);残差活ws路形(connect活握手/send/ping/recv/close活session,emit_c connect守卫通过返-5余恒-22)、tls add_ca ASM PEM扫描首8192字节界、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_ssh server面9名已修(96743自选最弱面第七十四段,面界server_listen/server_accept/server_auth_next/server_auth_accept/server_auth_deny/server_bind_close/server_channel_accept/server_channel_exec/server_session_close,段73 RESULT称server10名计数误按盘上dispatch核正9名):ASM accept/bind_close句柄magic解引用前heap-range守卫2处(旧非零无效句柄野指针segfault15形);interp listen port u32截断(旧全64域plus32/bit63/huge62别名拒,期望未达3形)+server句柄i63全比4处(accept/channel_accept/bind_close/auth_next组);emit_c镜像9名(旧weak stub哨兵全形fork)listen守卫后返6/accept+channel_accept out先查清slot返2/余坏句柄2不清slot,weak stub154->145;probe before116形match0/fork116/静默101 interp期望未达3->after116形match116/fork0/段内静默0 interp期望未达0,pin oh1 10名+asm guard text净增11,suite2269/0分段定版,478 match343/mismatch0/timeout10静默0未解释0(match_stub6->5/stub_surface6->5 server语料例各1转match;KF-TMO-06/07/08 stderr前缀核正去weak-stub诊断行;首跑timeout11未解释4含29755ec96b interp超时抖动,二/三跑定版同);残差活server路形(listen活绑定/accept活连接/auth_next/accept/deny活session/channel_accept/exec活channel/bind_close/session_close活句柄,emit_c listen守卫通过返6余恒返2)、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_ssh client/session/channel/sftp/buffer面17名已修(96597自选最弱面第七十三段,面界supported/client_connect/auth_password/auth_keyfile/exec/hostkey_fingerprint/session_close/channel_read/channel_write/channel_close/channel_send_exit/sftp_read/sftp_write/sftp_stat/buffer_data/buffer_free/buffer_len,watch清单16名实17名按盘上核正,buffer三名27形已三端一致收缩未动,余14名真修复):ASM session/channel句柄magic解引用前heap-range守卫10处(旧非零无效句柄野指针segfault113形,共享.Lssh_srv_valid亦覆channel/server入口,server10名面留下一段);interp client_connect host len非空255帽(旧65536帽len0拨号)+port u32截断(旧全64域plus32/bit63别名拒)+session/channel句柄i63全比;emit_c镜像14名(旧weak stub哨兵)supported flags3/connect守卫后7/session+channel坏句柄2不清slot,weak stub168->154;probe before203形match27/fork176/静默63 interp期望未达5->after203形match203/fork0/段内静默0 interp期望未达0,pin og1 10名+asm guard text净增11,suite2258/0分段定版,478 match341/mismatch0/timeout10静默0(match_stub17->6 ssh语料例转match共11例,match330->341;首跑match340/timeout11未解释3,二/三跑match341/timeout10;KF-TMO-06/07 timeout形emit_c stderr前缀因ssh_supported镜像去stub诊断行已同步核正,核正后timeout登记等价10/未解释0);残差活拨号/握手/auth/exec/sftp/channel真路形、ssh server10名面、host DNS解析差(interp坏IP名解析超时对ASM数值解析速拒)、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_tls shaped面15名已修(96457自选最弱面第七十二段,面界buffer_data/buffer_free/buffer_len/close/connect/hello_ja3/hello_ja3_string/hello_ja4/negotiated_json/peer_cert_chain_json/read/session_blob/start_tls/supported/write,buffer三名+supported31形已三端一致收缩未动,余11名真修复):interp connect/start host len255帽+profile len1MiB帽+port/fd全64域(旧Int64.to_int截断bit63/plus32 host/profile/port别名6形),negotiated/peer/session/hello句柄i63全比;emit_c镜像11名(旧weak stub哨兵)connect/start守卫后-5/坏fd-22不关fd/profile空或JSON对象形校验/read/write清slot-22/close零0其余-22/json清slot-22/hello不清slot-22(interp/ASM一致),weak stub179->168;probe before204形match31/fork173/静默173 interp期望未达6->after204形match204/fork0/段内静默0 interp期望未达0,pin of1 10名+asm guard text净增11,suite2247/0分段定版,478 match330/mismatch0/timeout10静默0未解释0(match_stub18->17 shaped语料例转match;首跑timeout14未解释4/次跑timeout10未解释1 rsakeygen抖动,三跑定版);残差活握手/session真路形(connect/start活路/read/write/close活session/negotiated/peer/hello/session_blob活形)、emit_c profile深层描述符故障(未知preset等返-5对interp/ASM-22/-1)、emit_c P-384 key parse-fail-5、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_tls client/server session IO面10名已修(96344自选最弱面第七十一段,面界client_connect/connect_config/start_tls/client_read/client_write/client_close/client_peer_cert_json/server_read/server_write/server_close,无收缩):interp host len255帽(同ASM)+cfg/port/fd/handle i63全比(旧Int64.to_int截断bit63 host len/cfg/port别名6形,cfg bit63别名0无配置),shaped read/write/close共路同修;ASM start_tls fd全64域+getsockopt SO_TYPE校验-22不关fd(旧坏fd/stdout握手尝试返-5共8形,mode4 shaped共守卫);emit_c镜像10名(旧weak stub哨兵)connect守卫后-5/start坏fd-22活socket-5/read/write清slot-22/close零0其余-22/peer清slot零-22其余-1,weak stub189->179;probe before158形match0/fork158/静默158 interp期望未达6->after158形match158/fork0/段内静默0 interp期望未达0,pin oe1 10名+asm guard text净增11,suite2236/0分段定版,478 match329/mismatch0/timeout10静默0未解释0(首跑match328/timeout11未解释1单例interp超时抖动次跑定版);残差活握手/session真路形(connect活路/start活socket/read/write/close活session/peer活形)、shaped面、emit_c P-384 key parse-fail-5、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_tls server ctx面10名已修(96235自选最弱面第七十段,面界server ctx10名create/create_memory/free/require_client_cert/set_alpn/set_version_bounds/accept/negotiated_json/peer_cert_chain_json/session_verify_result,无收缩):interp句柄/len/fd/version_bounds i63全比(旧Int64.to_int截断bit63翻转活句柄/len/fd别名+vb bit63=0),path len4096帽/PEM+alpn len1MiB帽;ASM version_bounds全64比(旧u32截断huge62/plus32/bit63别名0/2/3)+accept fd全64上限2147483647(旧movsxd i32截断plus32别名raw fd);emit_c镜像10名(旧weak stub哨兵)含PEM/DER/key-match(RSA n/e+pss/EC P-256派生点/Ed25519派生pub),ctx侧表live校验/free失效/double free-22,accept活ctx-5(握手活路残差),session json/verify清slot返-22,weak stub199->189;probe before172形match0/fork172/静默169 interp期望未达11->after172形match172/fork0/段内静默0 interp期望未达0,pin od1 10名,suite2225/0分段定版,478 match329(tlssrvctx_src stub_surface->match)/mismatch0/timeout10静默0未解释0;残差活session握手/negotiated/peer/verify活形/read/write/close/shaped活路形、emit_c P-384 key parse-fail-5、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_tls守卫面18名已修(95964自选最弱面第六十九段,面界18名config7+supported3+status2+buffer6,面界收缩:status2+buffer6共8名probe44形全match证已守卫同形,不重复施工;余config7+supported3共10名真修复):interp config handle i63全比(旧Int64.to_int截断bit63翻转活句柄别名setter/free误伤)+len 1MiB帽(sname len无帽/cafile over1m静默,neg/huge62/bit63 len返-22);ASM config_free清magic失效(旧free后setter仍活)+sname/cafile/camem len unsigned 1MiB帽(旧neg len SIGSEGV);emit_c镜像config7+supported3(旧weak stub哨兵)含PEM校验移植,cfg侧表live校验/free失效/supported活答;probe before144形match44/fork100/静默91 interp期望未达6->after144形match144/fork0/段内静默0 interp期望未达0,pin oc1 10名,suite2215/0分段定版;残差shaped buffer3/peer_cert/connect/read/write/close/server ctx/accept/shaped hello等活路形、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_net顶层杂面22名已修(95757自选最弱面第六十八段,面界22名,面界收缩:error_code 6名+interface_addresses_json共7名probe25形全match证已守卫同形,不重复施工;余15名真修复):addr_format cap i63有符号截断(旧ASM无符号neg/huge62/bit63写穿);addr_reverse_lookup ASM /etc/hosts真反查(旧存IP文本/olen miss清零/无符号cap/null buf SIGSEGV),emit_c null buf改interp mem_copy_in空操作0;hostname null olen响亮/cap i63/null buf空操作,ASM uname栈256->512(390字节utsname砸返回地址全形SIGSEGV);to_socket_addr_first/list null out响亮/port+hlen i63(bit63 port=0)/空host解::同interp getaddrinfo \"\"/hlen>1MiB+null host+内嵌NUL返6,addr_list blk加magic;addr_list_next/remaining/reset/free .Lob1_alist validator(heap+magic+count/idx,旧裸解引用小/负/huge SIGSEGV,cross blk误读,free clobber,next miss清out),活表null out响亮;socket sockopt四名ASM侧表1024x48同interp/emit_c任意i63三元组(旧raw syscall+olen=cap+null out SIGSEGV),setsockopt vlen>1MiB三端返6(interp加帽,旧零增长拷贝/emit_c over-read/ASM EINVAL),get null olen/out响亮;poll_wait count/timeout i63(bit63 count=0,timeout钳[-1,INT_MAX])/.Lob1_poll_fd validator(编码fs fd活检或sock blk magic,旧raw-fd启发式cross polled fd0/1/2+wild SIGSEGV)/miss不预清masks/mask仅1/2位dup-fd成员语义;raw_socket null out先响亮/dom/typ/proto i63全比(旧edi i32截断造socket);probe before265形match120/fork145/静默87->after265形match265/fork0/段内静默0,pin ob1 10名,suite2205/0分段定版;残差reverse DNS PTR(ASM hosts-only)/poll timeout>INT_MAX钳制/sockopt侧表1024活表帽+数据拷贝泄漏/addr len>1MiB帽回声差(累积帽)/over-alloc slack ASM邻块读/wild非null指针/abort面及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_net unix addr生产面2名+sockaddr abstract kind已修(95552自选最弱面第六十七段,面界收缩:stream passcred/mark/peer_cred 4名probe50形全match证已守卫同形,不重复施工):addr_from_pathname/addr_from_abstract_name ASM plen i63(neg/huge62空,旧raw len存blk+4000拷贝截断/null ptr SIGSEGV)/null ptr正len返6/null out响亮store(旧裸[rdx]SIGSEGV)/1MiB帽,addr blk变长(len>4000 align16(len+32) magic+全拷贝,旧4000帽截断len报全长),.Lnua_blk变长magic校验(len界1MiB+magic在剩余heap内,remaining按magic偏移非平4096),free变长墓碑;emit_c null out响亮(旧if(out)静默)/1MiB帽(旧无界memcpy)/stage slack零填充,sockaddr生产空abstract(plen1仅前导NUL)改kind1 len1同interp ADDR_UNIX前导NUL/ASM(旧kind0,path_ptr null/reuse挂);interp核正零改;probe before139形match94/fork45/静默18->after139形match139/fork0/段内静默0,pin oa1 10名,suite2195/0分段定版;残差addr len>1MiB帽回声差(累积帽)/over-alloc slack ASM邻块读/wild非null指针/abort面及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_net unix datagram句柄守卫已修(95432自选最弱面第六十六段):全19名(unbound/bind/bind_addr/pair/connect/connect_addr/try_clone/from_raw_fd/local_addr/peer_addr/set_passcred/passcred/set_mark/shutdown/send_to/send_to_addr/recv_from/peek_from/peer_cred)ASM kind2 sock blk校验.Lnu1_udp(伪造/小/跨类stream/listener/tcp/addr句柄miss2,跨udp接受同interp net_udps,旧.Lsa_net_fd raw-fd启发式误收/dup任意fd/裸解引用SIGSEGV),bind/connect/send plen i63(neg/huge62空path)/>107返6(旧105帽)/null ptr正len返6/bind/connect内嵌NUL返3/send内嵌NUL返6,bind_addr/connect_addr/send_to_addr addr经.Lnua_blk校验(伪造/跨类/已free miss2)超sockaddr帽返6,null out响亮store(send/recv成功后null out返6同interp store序),from_raw_fd fd i63,passcred/mark改侧表sa_ny1_opts按i63句柄(未知id亦存/clone默认0/全i64,旧blk+144/+152解引用+esi截断),peer_cred任意句柄答进程ids(旧SO_PEERCRED raw-fd启发式失败填0),shutdown how i63/io错6,send/recv len/cap i63 io错6且out槽不动(旧errno映射+预清零),null buf recv临时缓冲丢弃rc0,sa_to_addr abstract改kind1前导NUL+非unix sockaddr unnamed kind0(同interp/emit_c);emit_c null out响亮(unbound/bind/bind_addr)+send/recv null out成功后6+recv scratch(cap>alloc/null buf同interp)+of_sockaddr family校验;interp核正零改;probe before273形match91/fork182/静默131->after273形match273/fork0/段内静默0,pin nz1 10名,suite2185/0分段定版;残差from_*生产面len形、abort面、wild非null指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;sa_std_net unix listener/stream句柄守卫已修(95307自选最弱面第六十五段):全18名(listen/listen_addr/accept/accept_addr/connect/connect_addr/pair/listener local_addr/try_clone/from_raw_fd/stream local_addr/peer_addr/try_clone/from_raw_fd/set_passcred/passcred/set_mark/peer_cred)ASM sock blk kind盖章(listener1/stream0/datagram2仅盖章)校验.Lnl1_lst/.Lnt1_str(伪造/小/跨类tcp/udp/datagram句柄miss2,旧raw-fd启发式误收/dup任意fd/裸解引用SIGSEGV),listen/connect plen i63(neg/huge62空path)/>107返6(旧105帽)/null ptr正len返6/内嵌NUL返3,listen_addr/connect_addr addr经.Lnua_blk校验(伪造/跨类/已free miss2)超sockaddr帽返6,null out响亮store,from_raw_fd fd i63,passcred/mark改侧表sa_ny1_opts 4096x32按i63句柄(未知id亦存/clone默认0/全i64,旧blk+144/+152解引用+esi截断),peer_cred任意句柄答进程ids(旧SO_PEERCRED raw-fd启发式失败填0);emit_c null out响亮(accept_addr has_outa/pair共享helper连带datagram pair同形);interp核正零改;probe before217形match79/fork138/静默87->after217形match217/fork0/段内静默0,pin ny1 10名,suite2175/0分段定版;残差unix datagram句柄面(仅kind2盖章,ops未动)、from_*生产面len形、abort面、wild非null指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;plain sa_net_unix_addr守卫已修(95211自选最弱面第六十四段):全7名(kind/is_unnamed/path_len/path_ptr/abstract_len/abstract_ptr/free)ASM addr blk magic(+4080)校验.Lnua_blk miss形同interp/emit_c(kind0/is_unnamed1/ptr null/len0/free status2)(旧裸[rdi]解引用:伪造/小/neg/huge62/alias句柄SIGSEGV,跨类sock/net_addr blk读外国kind/len静默,free任意非null返0且不墓碑,free后仍读活值),free墓碑清magic,double free status2,pathname len0生产面改unnamed kind0(旧kind1 len0),addr blk 256->4096 bytes帽200->4000(旧path_ptr 201字节后截断静默);interp/emit_c核正零改;probe before101形match38/fork63/静默24->after101形match101/fork0/段内静默0,pin nx1 10名,suite2165/0分段定版;残差unix stream/listener/datagram句柄面(kind0 blk跨类)、from_*生产面len neg/huge/null、abort面、wild非null指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;plain sa_net_tcp opt/timeout/close/shutdown/flush守卫已修(95030自选最弱面第六十三段):全11名(set_read_timeout/set_write_timeout/read_timeout/write_timeout/set_nodelay/set_ttl/set_nonblocking/shutdown/flush/stream_close/listener_close)ASM setter kind0 blk校验.Lnt1_str miss2不存+侧表共享键rtime/wtime/nodelay/ttl全宽i64(旧地址区间检查误拒堆句柄/esi截断,plain->std getter交叉读不到),getter侧表任意句柄+null out响亮(旧blk偏移读伪造句柄SIGSEGV;interp/emit_c原缺臂unknown/weak stub,本段补齐同std),shutdown/set_nonblocking kind0校验miss2 io6(旧.Lsa_net_fd raw-fd启发式误收listener/udp/fdalias),close kind0/1校验+墓碑清blk magic+忽略close syscall错(旧raw-fd关任意fd/from_raw无效fd报errno),flush核正恒0;probe before125形match46/fork79/静默51->after125形match125/fork0/段内静默0,pin np1 10名,suite2155/0分段定版;残差unix句柄面(kind0 blk跨类)、abort面、wild非null指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;plain sa_net_udp数据面守卫已修(94777自选最弱面第六十二段):全9名(bind/connect/send/recv/peek/send_to/recv_from/peek_from/local_addr)bind核正零改,ASM connect/send/recv/peek/send_to/recv_from/peek_from/local_addrkind2 blk校验.Lnu1_udp miss-2/2(旧.Lsa_net_fd raw-fd启发式误收stdio/任意fd与listener/stream/close后句柄),len/cap/hlen i63截断,负/>1GiB/null buf/host返-6/6,len0空数据报,cap0 recv消费/peek保留,null buf临时缓冲丢弃,port16位wrap,io错-6/6(interp catch-all,旧errno映射),recv_from out在miss/错时不动(旧预清零);emit_c/interp零改;probe before128形match62/fork66/静默52->after128形match128/fork0/段内静默0,pin nu5 10名,suite2145/0分段定版;残差unix句柄面(kind0 blk跨类)、plain tcp_stream opt setter共享键/timeout getter blk偏移、plain tcp close/shutdown/flush面、abort面、wild非null指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记;plain sa_net_udp opt/join/close守卫已修(94632自选最弱面第六十一段):全11名(set_read_timeout/set_write_timeout/set_broadcast/set_ttl/set_multicast_loop_v4/set_multicast_ttl_v4/join_multicast_v4/leave_multicast_v4/join_multicast_v6/leave_multicast_v6/close)setter核正零改(前4名live kind2校验miss2不存,后2名任意句柄侧表存同interp共享臂,std getter交叉回读全宽i64),ASM join/leave kind2 blk校验.Lnu1_udp miss2(旧恒0,伪造/小/fdalias/listener/stream/close后误收,额外参数忽略同interp),close kind2校验miss2+墓碑清blk magic(旧.Lsa_net_fd raw-fd启发式关stdio/任意fd、close后std/plain ops仍命中)+close syscall错忽略rc0(from_raw无效fd);emit_c/interp零改;probe before132形match86/fork46/静默46->after132形match132/fork0/段内静默0,pin nu4 10名,suite2135/0分段定版;残差unix句柄面(kind0 blk跨类)、plain sa_net_udp数据面(bind/connect/send/recv/peek/send_to/recv_from/peek_from/local_addr raw-fd面)、plain tcp_stream opt setter共享键/timeout getter blk偏移、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net udp余面守卫已修(94474自选最弱面第六十段):全8名(send_vectored/send_to_vectored/recv_from_vectored/recv_msg/recv_multi/try_clone/from_raw_fd/set_nonblocking含plain)ASM kind2 blk校验.Lnu1_udp(伪造/小/listener/stream句柄miss2槽不动,旧.Lsa_net_fd raw-fd启发式误收stdio/任意fd、clone dup任意fd、null out解引用SIGSEGV),count/blen/hlen/cap/slot/max i63,count0响亮预存rc1先于句柄/主机,negcount总0 rc0(send_to先解析),count>DATA_MAX/16归6,null iovs归6,send blen<=0空段跳过/>1GiB/null buf归6,send_to blen负归6/主机null-hlen<=0-超限归6/port16位wrap,recv_from blen负-超限归6/null buf消费后归6/null out成功6(out先于outa),recv_msg cap负-超限归6槽清零包保留/null buf丢弃rc0/cap0仅peek包保留flags8,recv_multi interp环形(首包阻塞后poll0,arg归1槽清零,slot>1GiB归6,null buf消费后归6 lens不动),try_clone null out响亮/槽0/miss2/dup错6,from_raw_fd i63负归2/null out响亮/fd低32位截断同interp stub,set_nonblocking miss2/io6;emit_c vectored count0 null out响亮/negcount/null out-outa成功6/recv null buf消费后6,recv_msg null buf丢弃rc0,recv_multi null buf消费后6;interp零改;probe before133形match49/fork84/静默48->after133形match133/fork0/段内静默0,pin nu3 10名,suite2125/0分段定版;残差unix句柄面(kind0 blk跨类)、plain sa_net_udp opt/join/close面、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net udp opt守卫已修(94342自选最弱面第五十九段):全31名(13对set/get:read/write_timeout,broadcast,ttl,recv/send_buffer_size,multicast_loop/ttl_v4,multicast_loop/hops_v6,only_v6,multicast_if_v4/v6;take_error;join/leave_multicast_v4/v6)ASM opt侧表扩4096x192共22键(bcast/mloop4/mttl4/mloop6/mhops6/mif4/mif6新增,ttl/onlyv6/rtime/wtime/rcvbuf/sndbuf共享键),setter任意句柄id侧表存全宽i64+live kind2 blk镜像/setsockopt(旧堆区间外rc2/esi截断/blk偏移读SIGSEGV),getter侧表读+null out响亮,mif4 set null ptr归6/get null out rc0,mif6 get U32存+null out响亮,take_error kind2校验miss2槽不动/null响亮(旧任意句柄存0),join/leave std恒0;emit_c mif6 null out响亮(interp mem_store U32,旧静默rc0);interp零改;probe before116形match21/fork95/静默13->after116形match116/fork0/段内静默0,pin nu2 10名,suite2115/0分段定版;残差udp vectored/recv_msg/recv_multi/try_clone/from_raw_fd/set_nonblocking与unix句柄面(kind0 blk跨类)、plain sa_net_udp opt/join面、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net udp数据面守卫已修(94200自选最弱面第五十八段):全12名(bind/connect/connect_addr/send/send_to/send_to_addr/recv/recv_from/peek/peek_from/local_addr/peer_addr)ASM kind2 sock blk校验.Lnu1_udp(伪造/小/listener/stream/addr句柄miss2,旧.Lsa_net_fd raw-fd启发式误收stdio/任意fd、connect寄存器错位传句柄作host、local/peer null out解引用SIGSEGV),addr blk magic+fam校验.Lnu1_addr miss2,host hlen i63(bind空host any、connect/send_to空host归6,null/超1GiB归6),port 16位wrap,len i63负归6/len0空包/>1GiB/null buf归6,cap i63(recv cap<=0槽0不消费,peek/recv_from cap负归6,cap>1GiB归6 DATA_MAX哨兵),null buf recv/peek临时丢弃,null out bind/local/peer响亮store、其余成功归6槽不动,io错归6,parse4 inet_aton短形;emit_c bind nullout响亮/解析失败6,std/plain分流nullout成功6,null buf staging丢弃(cut2/DATA_MAX哨兵不变);interp零改;probe before110形match36/fork74/静默42->after111形match111/fork0/段内静默0,pin nu1 10名,suite2105/0分段定版;残差udp opt/vectored/recv_msg/recv_multi/try_clone/from_raw_fd/set_nonblocking/take_error与unix句柄面(kind0 blk跨类)、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net tcp_connect族守卫已修(93578自选最弱面第五十七段):全4名(connect/connect_timeout/connect_timeout_all/connect_timeout_addr)null out响亮store先行(interp store to non-pointer rc1,旧ASM解引用SIGSEGV/emit_c静默跳过),port i63归一+16位wrap(connect)与timeout臂port i63>65535归1、负wrap,hlen i63<=0空host作::1(interp getaddrinfo \"\"),null/NUL/超限host归6,tmo0归1、huge tmo select EINVAL上限归3(活连接亦然),tmoneg/bit63按无符号大值poll上限,addr句柄i63 heap界+magic+fam(2/10)校验miss2(cross listener/stream/伪造/小/fdalias),连接失败connect归6/timeout臂归3;emit_c同口径核正;interp零改;probe115形before match55/fork60/静默27->after match115/fork0/段内静默0,pin nc1 10名,suite2095/0分段定版(A1656+B426+尾13);残差udp/unix句柄面(kind0 blk跨类)、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net tcp_stream句柄守卫已修(93437自选最弱面第五十六段):全11名(read/peek/write/read_vectored/write_vectored/local_addr/peer_addr/try_clone/from_raw_fd/set_nonblocking/send_file)ASM kind0 sock blk magic校验.Lnt1_str(伪造/小/listener/file句柄miss2,旧.Lsa_net_fd raw-fd启发式误收stdio/任意fd、clone dup任意fd、local/peer/clone/rawfd null out解引用SIGSEGV),cap/len/count/blen i63(read cap<=0槽0,peek/write neg与>1GiB归6,vectored count0响亮预存rc1/neg槽0/>64M归6/null iovs归6,blen<=0跳过/>1GiB归6),null buf read/peek临时丢弃、vectored read null buf消费后归6、write null buf归6,null out成功归6(local/peer/clone/rawfd响亮预存),io错归6,send_file文件编码fd活校验(ff1形,stream/listener作file与未知file miss2,offset负归1,count<=0 sent0);emit_c peer null out响亮、std peek/write null outmiss2/错6/成功6、peek null buf临时、vectored count0响亮/neg槽0/read null buf归6/null out成功6、send_file offset负归1;interp零改;probe149形before match60/fork89/静默53->after match149/fork0/段内静默0,pin nt1 10名,suite2085/0分段定版(A1646+B426+尾13);残差tcp connect/connect_timeout三名、udp/unix句柄面(kind0 blk跨类)、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net tcp_stream opt守卫已修(93253自选最弱面第五十五段):全22名(set_read_timeout/read_timeout/set_write_timeout/write_timeout/set_nodelay/nodelay/set_ttl/ttl/set_recv_buffer_size/recv_buffer_size/set_send_buffer_size/send_buffer_size/set_linger/linger/set_quickack/quickack/set_deferaccept/deferaccept/set_keepalive/keepalive/set_keepalive_params/take_error)ASM opt侧表扩4096x144共15键(ttl/onlyv6/rtime/wtime/nodelay/rcvbuf/sndbuf/linger_on/linger_ns/quickack/deferaccept/keepalive/ka_idle/ka_intvl/ka_cnt)i63键(旧bit63清零,负句柄别名形fork),未知句柄id亦存全宽i64(旧opt/timeout setter区间外rc2、esi截断,getter解引用SIGSEGV),live sock blk magic校验后镜像blk偏移+setsockopt,linger/kap侧表全宽(旧解引用),getter/linger/take_error null out响亮store(take_error任意句柄存0 rc0);interp/emit_c本已同形零改;probe112形before match20/fork92/静默2->after match112/fork0/段内静默0,pin ns1 10名,suite2075/0分段定版(A1636+B426+尾13);残差tcp_stream其余句柄面(connect/read/write/peek/vectored/local/peer_addr/try_clone/from_raw_fd/set_nonblocking/send_file)、udp/unix句柄面、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net tcp_listener守卫已修(93133自选最弱面第五十四段):全14名(tcp_listen/accept/accept_addr/listener local_addr/try_clone/from_raw_fd/set_nonblocking/set_reuseaddr/set_reuseport/set_only_v6/only_v6/set_ttl/ttl/take_error)ASM sock blk扩176加magic/kind1校验(伪造/小/stream/udp句柄miss2,旧.Lsa_net_fd raw-fd启发式accept/local_addr/set_nonblocking误收、try_clone dup任意fd、opt setter rc2、ttl/only_v6解引用SIGSEGV)、opt侧表4096x32按bit63清零句柄id存ttl/only_v6(未知id亦存,clone默认0)、null out响亮store、listen port截u16/hlen i63归一(负/位63空host any,超1GiB或null正len返6)、from_raw_fd i63负返2、local_addr/set_nonblocking失败返6,take_error miss槽不动;emit_c null out响亮判定序(共享helper,store_out选集net前缀)、listen解析失败返6(旧3);probe131形before match49/fork82/静默48->after match131/fork0/段内静默0,pin nl1 10名,suite2065/0分段定版(A1626+B426+尾13);残差tcp_stream/udp/unix句柄面、abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_process command_ext守卫已修(93038自选最弱面第五十三段):全16名(run/spawn/spawn_stream_command_ext及pidfd/uid_gid/groups/chroot各3名+exec_command_ext)ASM exec改走spawn_common spawn+wait返退出码(旧execve原地替换/空与null argv SIGSEGV)、非零pgid只记录不setpgid(pgid0/setsid结果忽略)、groups count<=0钳0、chroot ptr/len在haschr=0时忽略,interp argv/arg0内嵌NUL归ENOENT3;probe236形before match197/fork39/静默24->after match236/fork0/段内静默0,pin pr3 10名,suite2055/0分段定版(A1616+B426+尾13);残差abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_process创建守卫已修(92760自选最弱面第五十二段):全10名(spawn/run/spawn_cwd/run_cwd/spawn_stream/spawn_bidi/spawn_stream_cwd/spawn_bidi_cwd/exec_capture/exec_capture_cwd)ASM spawn_common i63归一/帽/null/NUL堆缓冲+xerr errno回读+bidi stdin方向,emit_c判定序/null loud,interp bidi in_w保留(父进程持stdin写端,子进程dup2 in_r),capture_cwd cfg槽冲突/空prog ENOENT/empty槽清零;旧ASM alen/entlen/cwdlen无符号判(bit63拒/neg/huge崩或误判),null argv/ent/cwd解引用SIGSEGV,内嵌NUL截断前缀静默成功,empty槽残留,capture_cwd cfg槽冲突,bidi stdin方向反;emit_c判定序/null out静默;probe110形before match14/fork96/静默40->after match110/fork0/段内静默0,pin pr2 10名,suite2045/0分段定版(A段首跑pt1 spawn nul file时序FAIL1,单跑三端ok,重跑A1606/0定版);残差abort面、wild非null指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_process句柄/状态守卫已修(92642自选最弱面第五十一段):全23名(child_id/wait/wait_raw/try_wait/try_wait_raw/kill/send_signal/send_process_group_signal/kill_process_group/pidfd/into_pidfd/read_stdout/read_stderr/close+exit_status_code/signal/core_dumped/stopped_signal/continued+id/parent_id/user_id/group_id)ASM经.Lproc_blk堆界magic校验(pid[2,2^31),pidfd/file/small/forged句柄miss2),句柄/cap/signum i63(bit63+live命中),child/pidfd/into miss槽0且null out响亮store rc1,wait/try miss槽不动且null out/ready归6,read miss/无pipe返2槽不动cap<=0存0超1GiB归6null buf消费null out归6读错归6,pgid默认-1(plain send/kill pg返2),close只关校验pidfd/proc blk并清magic墓碑(file/伪造miss2不再通用关raw fd),负信号-1..-19映射,status continued按i63全宽判;旧ASM伪造/小/描述符句柄解引用SIGSEGV,wait/try/read miss预零槽,close通用关fd(1000001关stdout)且不失效,pgid默认pid,负信号原样EINVAL,read cap无符号,continued按edi截断(big32+65535误报1);emit_c child/pidfd/read null out静默跳过;probe140形match40/fork100/静默23->match140/fork0/段内静默0,pin pr1 10名,suite2035/0分段定版;残差proc blk字段形启发式误判/句柄值形(ASM堆指针,interp/emit_c fs_next计数)/pidfd_open失败归6对interp铸表/null buf超64KiB单读截断/wild指针及spawn/run/exec/abort面与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_fd/pidfd守卫已修(92426自选最弱面第五十段):全13名(fd dup_raw/from_raw/into_raw/close_raw/is_terminal/as_raw/dup+pidfd kill/send_signal/wait/wait_raw/try_wait/try_wait_raw)ASM fd臂经ff1句柄表(dup/dup_raw/from_raw注册,into墓碑失效,unknown/小/stdio句柄返2,is_terminal miss返2槽不动),句柄/fd i63,raw fd符号按i63判而syscall edi截断镜像interp Unix stub/emit_c(int),null out响亮store rc1(is_terminal miss不存),pidfd/proc blk堆界校验后才解引用(pidfd magic/proc字段形,伪造描述符区2000000 miss2不SIGSEGV),dup_raw/from_raw对pidfd/proc blk铸新pidfd blk,as_raw/into_raw对pidfd blk返proc blk,pidfd miss返2槽不动,wait/try null out/ready归6(interp catch-all),kill ESRCH归6,负信号常量-1..-19映射OCaml Sys;旧ASM fd臂接受1..3 stdio与unknown raw fd,描述符区解引用SIGSEGV,dup/from_raw不注册,into不失效,is_terminal miss返0,raw fd按edi判符号,null out SIGSEGV,pidfd臂描述符窗解引用/miss轮询raw fd(wait miss0清槽,neg挂),kill吞ESRCH返0;emit_c null out静默跳过,wait/try null静默;probe158形match49/fork109/静默80->match157/fork1/段内静默0,pin fd1 10名,suite2025/0分段定版;残差close-stdout后print形(interp响亮Bad file descriptor rc1,ASM/emit_c静默rc42)、负信号-20以下映射未逐形核、proc blk字段形启发式误判、1024条表帽与伪造编码活fd/fd复用、句柄值形(ASM fd+1000000/描述符指针,interp/emit_c fs_next计数)及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_fs剩余17名守卫已修(92301自选最弱面第四十九段):全17名(open_read/open_write/open_options/open_create_excl/file_from_raw_fd/file_read/file_read_at/file_read_exact_at/file_write/file_write_at/file_write_all_at/file_seek/exists/try_exists/len/canonicalize/read_link)ASM路径守卫(plen i63,空路径返3,null plen>0返6,内嵌NUL返3,plen>4095返6;exists/try同归3/0,canonicalize空/NUL回显fmt,plen4096..1MiB回显或root fallback),open/from_raw注册ff1句柄表(fd+1000000存路径,truncate连带按路径),句柄i63归一(bit63+live命中),unknown/小/未分配句柄返2(std_close连带1..3返0其余miss2),cap/len/off/whence i63,超1GiB cap/len返6不消费,read/read_at null buf消费,read_exact_at scratch短读buf不动且null buf消费,write负len返6/len0返0,custom只留EXCL/DIRECTORY/NOFOLLOW位,read_link目标帽512->4096,null out判定序(open/from_raw/try/canonicalize/read_link响亮store rc1,file臂成功返6,len成功返6);旧ASM plen无符号>4095返6(bit63+len拒,neg/huge62返6对空路径3),null path SIGSEGV,内嵌NUL截断前缀静默成功,句柄裸fd+1000000(unknown/0/1000000命中stdio或raw fd,bit63+live拒,close小fd真关),cap/len/off raw(neg/huge62/bit63消费或fault,huge40消费对哨兵6,read_exact_at短读部分写buf,seek whence esi截i32),custom位or进open flags(512截断文件),read_link 600字目标截512,canonicalize neg/bit63 plen回显巨大崩;emit_c null out静默跳过,write/write_at/write_all_at超DATA_MAX先行/落位差,read_exact_at null buf返6,write len0只读句柄返6,from_raw超INT_MAX fd截断;probe200形match94/fork106/静默82->match200/fork0/段内静默0,pin sf1 10名,suite2015/0分段定版;残差1024条表帽与伪造编码活fd/fd复用身份及句柄值形(ASM fd+1000000,interp/emit_c fs_next计数)及canonicalize plen>1MiB帽与read_link目标4096帽及wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fs_file句柄守卫已修(92248自选最弱面第四十八段):全12名(open/create/close/read/read_exact/write/write_all/flush/sync/sync_data/truncate/seek)ASM open/create路径守卫(plen i63,空路径返3,null plen>0返6,内嵌NUL返3,plen>4095返6),1024条句柄表键fd+1000000编码存路径(truncate按存路径镜像interp Unix.truncate:只读句柄可截,已删路径返3,目录返6,close失效),句柄i63归一(bit63+live命中),表miss回退编码fd(>=3且fcntl存活,std_fs_open_*句柄连带可用),unknown/小/未分配句柄返2(flush恒0),cap/len/size/whence/offset i63(负/huge62 cap-len空读空写,bit63+2取2),超1GiB cap/len返6不消费,read_exact scratch短读buf不动,null buf读消费返0,write/sync错误归6,seek判定序句柄miss2先于whence1;旧ASM plen无符号>4095返6(bit63+len拒,neg/huge62返6对空路径3),null path SIGSEGV,内嵌NUL截断前缀静默成功,句柄裸fd+1000000(close/sync 0与1000000命中stdio,bit63+live拒,truncate ftruncate对只读句柄返1/已删返0/目录返1),cap/len raw(负/huge62/bit63读写消费或fault,huge40读消费对哨兵6,read_exact短读部分写buf,只读句柄write返2,sync /dev/null返1,seek whence esi截i32且offset huge62接受);emit_c null buf read/read_exact原返6,改消费返0镜像interp mem_copy_in null no-op;probe124形match76/fork48/静默46->match124/fork0/段内静默0,pin ff1 10名,suite2005/0分段定版;残差ASM1024条表帽(fd差1024覆槽)与伪造编码活fd/close后fd复用身份及std_fs_open_*句柄truncate走ftruncate回退(只读/已删形)与句柄值形(ASM fd+1000000,interp/emit_c fs_next计数)及wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fs路径变更守卫已修(92142自选最弱面第四十七段):全18名(remove_file/remove_path/rename/make_dir/create_dir/make_dir_mode/create_dir_mode/mkdir_p/remove_dir/remove_dir_all/copy_file/set_permissions/set_times_ms/hard_link/symlink/chown/lchown/mkfifo)ASM全名经.Lsa_meta_path_guard(plen i63,plen<=0空路径返3/mkdir_p返0,null plen>0返6,内嵌NUL返3,plen>4095返6),双路径硬6(null/huge)先于NUL3,copy源先读判目录返6/同文件(dev+ino)返0不截断且目的NUL后判,lchown改chown跟随interp Unix.chown,mkfifo改mknod133+S_IFIFO,set_times全宽i64 ms float秒转换(负分数EINVAL,bit63/huge62远时float舍入,零零now),std_fs_remove同守卫观测连带,ASM metadata *_ms float镜像interp作set_times观测连带;旧ASM plen无符号>4095返6(bit63+len拒,neg/huge62返6对空路径3/mkdir_p0),null path SIGSEGV,内嵌NUL截断前缀静默成功(remove/rename/copy命中前缀),lchown用lchown94不跟随(悬空链返0对interp3),mkfifo误调chdir80(不存在返3/存在目录改cwd),copy先截断目的再读(自拷贝清空静默,目录源建/截断目的),set_times exact idiv(远ms差float舍入,零零设epoch对interp now);emit_c双路径NUL3胜null第二路径6与目录copy源6,set_times i63截ms(bit63设epoch);interp fs_mkdir_p原NUL部分创建先行组件,改预检NUL返3无副作用;probe165形match84/fork81/静默61->match165/fork0/段内静默0,pin mv1 10名,suite1995/0分段定版;残差copy源256MiB帽(interp/emit_c静默截断,ASM流式无帽)与metadata json ms整数形及wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fs整文件守卫已修(92079自选最弱面第四十六段):全9名(read_file/read_to_string/read_file_base64/write_file/write_file_base64/read_file_view/read_buffer_data/len/free)ASM路径守卫(plen i63,空路径返3,null plen>0返6,内嵌NUL返3,plen>4095返6),maxb i63(负/huge62开后返6,bit63+2取2),blen i63(负/huge62空写,bit63+3写3),null/超DATA_MAX data开前返6文件不动,read_buffer走fmt描述符validator+句柄i63(bit63+live命中)+free毒化,null out槽响亮store to non-pointer rc1,b64解码pad分支修正(非pad组原只出1字节,pad组原出3字节),std read三名同守卫观测连带;旧ASM plen无符号>4095返6(bit63+len拒,neg/huge62返6对空路径3),null path SIGSEGV,内嵌NUL截断前缀静默成功(写命中前缀文件),maxb无符号(neg/huge62全读,bit63+2忽略帽),blen无符号(neg/huge62巨大写),null/超帽data先截断文件再失败,read_buffer data=h+16/len=[h]无校验unknown SIGSEGV free no-op死后仍活,null out SIGSEGV;emit_c null out静默跳过,超DATA_MAX blen先截断再返6,write_b64先解析路径(NUL返3胜坏解码6),三端同修;probe104形match43/fork61/静默33->match104/fork0/段内静默0,pin rf1 10名,suite1985/0分段定版;残差ASM read_all 16777215 alloc帽(超帽文件截断,interp/emit_c无帽)与句柄值形(interp/emit_c fmt小句柄,ASM描述符指针,跨producer fmt句柄喂read_buffer表属不同)及空内容buffer_data interp null对ASM/emit_c非null与wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fs_dir守卫已修(92003自选最弱面第四十五段):全16名(read_dir_entries/read_dir_json/dir_entries_len/entry/free/bulk/dir_entry_name_ptr/file_name_ptr/name_len/file_name_len/kind/ino/free/dir_buffer_data/len/free)ASM 4096条句柄表1000000基id键全句柄,句柄/plen/maxe/idx i63归一(bit63+live命中,bit63+1 plen真解析,bit63+2 maxe取2,负/huge62 maxe取0且目录仍开),free/entry_free失效后len0/entry2/字段0/bulk0,plen<=0空路径返3,null path plen>0返6,内嵌NUL返3,plen>4095返6,dir_buffer走fmt描述符validator+free毒化,null out槽(store路径)响亮store to non-pointer rc1(std read_dir先零槽判定序不变,std get/entry成功路才存,哨兵在bad2/bad3存活),std read_dir entries/json/get同表同守卫观测连带;旧ASM句柄为entries裸指针(unknown/neg/huge62/bit63/big32解引用SIGSEGV,live+1/-1移位读静默,free/entry_free no-op死后仍活静默),plen无符号>4095返6(bit63+1拒,neg/huge62返6对空路径3),null path SIGSEGV,内嵌NUL截断前缀路径静默成功,maxe/idx无符号(neg/huge62/bit63 maxe全读,bit63+0 idx拒),bulk cap无符号(neg/huge62/bit63全拷),dir_buffer data=h+16/len=[h]无校验free no-op,std get先零槽吞哨兵,null out SIGSEGV;emit_c bulk cap i63(bit63+2拷2对interp全宽有符号0)与null out静默跳过,interp bulk cap超2^62截断负崩List.nth,三端同修;probe106形match37/fork69/静默28->match106/fork0/段内静默0,pin dr1 10名,suite1975/0分段定版;残差ASM4096条帽(超帽覆最旧槽miss,interp/emit_c无帽)与句柄编号跨fs族交错(ASM仅dir计数,interp/emit_c fs_next共享)及json句柄值形(dir_buffer live bit63形与跨producer fmt句柄)与wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fs_metadata守卫已修(91936自选最弱面第四十四段):全40名(metadata/metadata_json/37字段getter含st_别名/free)ASM 4096条句柄表1000000基id键全句柄,句柄/plen i63归一(bit63+live命中,bit63+1 plen真解析),free失效后字段返0,plen<=0空路径返3,null path plen>0返6,内嵌NUL返3,plen>4095返6,std metadata/json同表同守卫观测连带;旧ASM句柄为stat裸指针(unknown/neg/huge62/bit63/big32字段解引用SIGSEGV,live+1/-1移位读stat静默,free no-op死后仍活静默),plen无符号>4095返6(bit63+1拒,neg/huge62返6对空路径3),null path SIGSEGV,内嵌NUL截断前缀路径静默成功,probe61形match25/fork36/静默12->match61/fork0/段内静默0,pin md1 10名,suite1965/0分段定版;残差ASM4096条帽(超帽覆最旧槽字段miss,interp/emit_c无帽)与句柄编号跨fs族交错(ASM仅metadata计数,interp/emit_c fs_next共享)及json句柄值形与wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_task守卫已修(91839自选最弱面第四十三段):全13名(spawn/spawn_supervised/join/detach/current/live_count/deadlock_guard_arm/trap_info/monitor/net_wait/sleep_ns/sleep_ms/yield)ASM 4096条真表键全句柄,detach/monitor句柄i63归一(bit63+live命中),net_wait interest i63归一,spawn/supervised/current/live_count/monitor/net_wait null out槽响亮store to non-pointer rc1(ASM exit_group231,emit_c loud store,判定序不变:entry null先返2);旧ASM 64槽(h-1)&63别名(第65 spawn覆槽0,detach65后detach/monitor首句柄静默返2),detach/monitor精确匹配拒bit63+live,net_wait interest esi截i32(2^32+1/2^62+1静默有效),ASM null out SIGSEGV,emit_c spawn/monitor/net_wait/current/live_count null out静默跳过,probe88形match73/fork15/静默7->match88/fork0/段内静默0,pin ta1 10名,suite1955/0分段定版;残差ASM 4096条帽(超帽覆最旧槽detach/monitor miss,interp/emit_c无帽)与wild非null entry/out指针及sleep_ns大值真睡与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_thread/sa_thr守卫已修(91743自选最弱面第四十二段):全13名(tls_get/set/mutex_lock/unlock/cond_wait/broadcast/local_supported/local_slot/current_id/yield_now/as_pthread_t/into_pthread_t/raw_pthread_join)thr null mutex/cond静态替身词镜像interp key(-1,0)/no-op,as/into/raw_join null out槽响亮store to non-pointer rc1(ASM exit_group231),supported null -22符号扩展,local_slot表64扩4096条,raw_join句柄i63归一unknown返2槽0 live真等待报result U32二join返2;旧ASM raw_join任意非零返0槽0不等待(unknown静默/live结果丢),as/into null out SIGSEGV,supported -22零扩展,local_slot超64 key别名cell0,ASM/emit_c thr null mutex/cond SIGSEGV,emit_c as/into/raw_join null out静默跳过,probe77形match48/fork29/静默10->match77/fork0/段内静默0,pin th1 10名,suite1945/0分段定版;残差mutex自重锁(interp返35/ASM+emit_c真futex阻塞)与cond_wait负timeout/大timeout(interp同步110/0,真等待)及current_id非主线程tid对interp pid与ASM单槽spawn句柄/local_slot4096帽及wild指针与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_pty守卫已修(91659自选最弱面第四十一段):全10名(spawn/read/write/poll/resize/winsize/pid/kill/try_wait/close)句柄与spawn file/argv/entry len及read cap/write len i63归一(bit63+live命中,负/bit63 len返1或0/6判定序不变),entry null/负slen返1,file/argv内嵌NUL子进程不exec退127,read cap非正返0且钳65536,write负或超DATA_MAX返6,winsize rows>=32768返6(interp packed符号),kill sig i32在[-28,-1]经OCaml信号编码映射,try_wait信号状态仅interp proc表子集作128+sig余作128;旧ASM句柄精确匹配拒bit63+live,spawn/read/write len无符号(负/huge62/bit63 spawn返5或走巨大循环,read cap负/huge62/bit63阻塞或返6,write bit63走巨大写),NUL截断exec路径静默,emit_c entry null/负返6,ASM/emit_c winsize rows>=32768报真值,kill负sig原样EINVAL返6,try_wait全信号128+sig,probe140形match106/fork34/静默34->match140/fork0/段内静默0,pin pt1 10名,suite1935/0分段定版;残差spawn帽(ASM 64槽/argv256/串7936返5,emit_c flen/alen/slen 1MiB/65536帽返6,interp无帽)与write len超DATA_MAX interp panic101明细文及wild指针与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_term守卫已修(91544自选最弱面第四十段):全7名(raw_enter/raw_leave/winsize/epoll_create/epoll_ctl/epoll_wait/epoll_close)ASM epoll改纯表+poll镜像interp/emit_c select(句柄/flags/op/events/max/timeout i63归一,bit63+live命中,flags仅524288位,ctl身份为原始target值(bit63别名独立条目),epoll句柄非fd(raw/winsize/ctl target返2),stdin target可注册,wait got仅1/4位(ERR/HUP映射请求位)timeout i32钳位负阻塞,max非正返1,close/leave零句柄返2不命中空槽,epoll槽64/条目64/raw会话64);旧ASM真epoll fd(flags/op/events/timeout edi/ecx截i32,max无符号钳1024,bit63句柄拒,epoll句柄作fd,stdin ctl EPERM返6,close/leave(0)命中空槽返0,16槽帽返5),probe133形match101/fork32/静默32->match133/fork0/段内静默0,pin te1 10名,suite1925/0分段定版;残差emit_c residual6 sentinel(缓冲小于max*16返6裁定保留)与live fs句柄面(interp term_fd仅net/emit_c含fs/ASM fd+1000000编码+fcntl存活检,伪造编码句柄)与多ready记录序(interp hash序/emit_c+ASM插入序)与64槽/条目帽及raw/winsize活tty面(env尺寸对ioctl)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_tui守卫已修(91448自选最弱面第三十九段):全15名(supported/create/destroy/enter/leave/resize/size/clear/invalidate/set_cell/write_text/render/flush/feed/poll_event)句柄i63归一(bit63+h命中活会话,判定序不变),write_text代理/超0x10FFFF cp跳过存格仍计written,CSI参数片严判(非数字或超OCaml max_int整片归0,mouse x/y int64至事件字段U32截断),poll timeout全宽钳位(超i32max钳max,低于i32min作-1阻塞);旧ASM lookup拒bit63+h返2,write存代理cp渲染异字节,CSI参数跳非数字且溢出回绕(冒号片1:1作11,2^64+11作11),poll timeout edi截i32(huge62/big32作0即时超时,-big32作0),emit_c参数int64溢出回绕且mouse x/y截int(big32 x错位),probe129形match115/fork14/静默14->match129/fork0/段内静默0,pin tu1 10名,suite1915/0分段定版;残差wild指针及enter/flush活终端面与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_time守卫已修(91272自选最弱面第三十八段):全23名(instant_ns/cpu_ns/unix_s/unix_ms/unix_ns/sleep_ns/sleep_ms/iso_from_unix_ms/parse_iso/get_full_year/get_month/get_date/get_hours/get_minutes/get_seconds/get_milliseconds/get_day/set_field/format_utc/utc_now/buffer_data/buffer_len/buffer_free)parse_iso len i63归一(huge62归负返1,bit63+24真解析24,超DATA_MAX三端panic101,槽先清零判定序不变)utc_now byte23不写哨兵存活;旧ASM parse len无符号(bit63+24/10/23返bad静默,超帽len返ok静默错收)emit_c parse len未i63归一(huge62/huge62+24 panic101,bit63+24返bad)utc_now写byte23=0覆盖哨兵静默,probe108形match100/fork8/静默4->match106/fork2/段内静默0(fork2仅panic101明细文),pin ti1 10名,suite1905/0分段定版;残差sub-cap over-read与wild指针及panic101明细文及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_net纯助手守卫已修(91054自选最弱面第三十七段):全9名(sha256_hex/ja3_hash/ja4_hash12/error_code_from_status/posix/wsa/native/error_platform/error_code_name)len/cap/code i63归一(huge62归负,bit63归0,digest负len空串超DATA_MAX或null正len返6cap负/huge62/bit63截断9olen先清零且null olen响亮store to non-pointer,null out跳拷贝仍报olen,name cap0只报olen null out返1 cap负返9不拷贝判定序不变);旧ASM digest cap/plen无符号(负plen SIGSEGV,负cap写穿,null olen/input/out返1)error_code四名与name code edi截i32(2^32+k别名k,huge62作code0)name cap无符号(负/huge62/bit63写满名),emit_c digest负len返6 null out返6 null olen跳过,interp name cap负String.sub崩rc2,probe119形match71/fork48/静默31->match119/fork0/段内静默0,pin ne1 10名,suite1895/0;残差sub-cap over-read与wild指针及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_ws帧面守卫已修(90878自选最弱面第三十六段):全5名(accept_key/frame_parse/unmask/frame_build/build_unmasked)len/cap i63归一(huge62归负,bit63归0,负len空串/返家族码,超DATA_MAX返家族码,cap负/huge62/bit63截断9,olen先清零且null olen响亮store to non-pointer,null out跳拷贝仍报olen,null mask build作unmasked,parse null槽先行store后返9且null mask槽跳过,判定序不变,alias快照);旧emit_c accept_key/frame_build双名弱stub返-1,ASM parse fin/opcode槽互换且dlen无符号(null data返1,null槽静默跳过)unmask/build/accept len/cap无符号(负len SIGSEGV,负cap写穿,null olen返1,mask/payload别名读已覆盖字节),probe108形match25/fork83/静默75->match108/fork0/段内静默0,pin ws1 10名,suite1885/0;残差sub-cap over-read与wild指针及heap累积帽build快照分配失败返1及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_url_parse守卫已修(90790自选最弱面第三十五段):单名12参ulen i63归一(huge62归负,bit63归0,非正或超DATA_MAX返1,null url返1,null out/len/port独立跳过且null out cap0仍报len,cap负位作巨大,len槽截断判定前清零,port U32末写,判定序不变,dest与输入重叠时快照输入);旧ASM ulen无符号(负/huge62/bit63/超帽len越界扫描以巨大len解析静默错组件/槽)组件源指向输入(dest别名输入时先行copyout覆盖未读组件),interp/emit_c原已i63/快照对齐,probe99形match90/fork9/静默9->match99/fork0/段内静默0,pin ur1 10名,suite1875/0;残差sub-cap over-read与wild out/len/port指针及heap累积帽快照分配失败返1及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_compress守卫已修(90667自选最弱面第三十四段):全6名(supported/encode/decode/buffer_data/buffer_len/buffer_free)fmt/len i63归一(huge62归负,bit63归0,bit63+1 fmt归1,负len空串,data切片先于fmt判定,null正len响亮expected pointer,超DATA_MAX panic101,fmt4返8其余坏fmt返1,null out槽成功路响亮store to non-pointer,unknown/dead buffer返null/0/2,判定序不变);旧ASM fmt edi截i32(2^32+1别名gzip)len无符号(负/huge62/bit63 len SIGSEGV)fmt判定先于data(坏fmt+null正len/超帽静默返1/8)null out SIGSEGVdecode块载荷无界检(截断deflate静默收)gzip n<18误收buffer三名无校验(unknown data非null,负句柄SIGSEGV,free no-op死后仍活),emit_c fmt/len未i63归一(huge62 len panic101,bit63+1 fmt拒)fmt先于data null data/out静默返1,probe101形match56/fork45/静默11->match96/fork5/段内静默0(fork5仅panic101明细文),pin cp1 10名,suite1865/0;残差live句柄bit63形与sub-cap over-read及panic101明细文及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_std_multipart守卫已修(90469自选最弱面第三十三段):全18名(parse/free/count/part_name/part_filename/part_content_type/part_header/part_body/builder_new/builder_free/builder_add_field/builder_add_file/builder_boundary/builder_content_type/builder_finish/buffer_data/buffer_len/buffer_free)len/cap/idx i63归一(huge62归负,bit63归0,负len空串,超DATA_MAX panic101,null正len响亮expected pointer,null out/olen槽响亮store to non-pointer,cap短返9且olen先写,absent filename/ct返100olen0,unknown part返3,unknown builder/buffer返2,判定序不变);旧ASM parse/header/add len无符号(负body/add len SIGSEGV,bit63 body错过空串)write_out cap无符号(负/huge62/bit63 cap写穿)idx无符号(bit63错过part0)零句柄别名slot255 gen0(free/builder unknown零误收)buffer三名无校验(unknown data非null,负句柄SIGSEGV,free后仍活),emit_c input_len/cap/idx未i63归一(huge62 len panic101,huge62 cap写穿,bit63 idx错过)null槽静默跳过null输入SIGSEGV,probe101形match40/fork61/静默15->match95/fork6/段内静默0(fork6仅panic101明细文),pin mp1 10名,suite1855/0;残差live句柄bit63形与sub-cap over-read及panic101明细文及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_cookie值层守卫已修(90380自选最弱面第三十二段):29名(last_error/parse_set_cookie/new/free/name/value/domain/path/serialize/serialize_pair/expires/max_age/flags/same_site/is_host_only/set_domain/set_path/set_expires/set_max_age/clear_expiry/set_secure/set_http_only/set_partitioned/set_same_site/is_expired/domain_match/path_match/header_pair_count/header_pair_at)len i63归一(huge62归负,bit63归0,负len空串,超DATA_MAX或null正len返家族码parse/new/pair_at 0与match/pair_count 1,unknown句柄返2,判定序不变,set_flag on全宽判);旧ASM parse/new/match/pair len无符号(负/huge62/bit63 parse SIGSEGV,负value/match/pair len错过空串,pair_at超帽越界读,null负len错null-bytes err文)set_flag on截i32(bit63作off),emit_c ck_bytes未i63归一(huge62超帽失败/new value SIGSEGV)parse超帽错null-bytes err文,probe89形match62/fork27/静默21->match89/fork0/段内静默0,pin ck1 10名,suite1845/0;残差jar14名子簇未覆盖与live句柄bit63形及sub-cap over-read及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_json writer/scanner/stream守卫已修(90250自选最弱面第三十一段):31名(writer21:new/begin_object/begin_array/write_bool/write_i64/write_f64/write_string/write_null/write_node/end_object/end_array/object_field/field_string/field_bool/field_i64/field_f64/field_null/field_node/finish/finish_buffer/free+scanner5:new/feed/end_input/next/free+stream5:new/next/get_slice_ptr/get_slice_len/free)ws/klen/vlen/len i63归一(bit63 ws归0,huge62 len归负,负len/klen/vlen空串/空key,超DATA_MAX或null正len返1/stream_new返0,unknown句柄返2,判定序不变);旧ASM ws/klen/vlen/len无符号且unwrap/finish/free野句柄解引用(负/huge len与负/bit63句柄SIGSEGV)field先append后验scalar(unknown node/over vlen残留{)stream/scanner free不毒化magic(二free返0死后仍活),emit_c ws/klen/dlen/len未i63归一,probe111形match68/fork43/静默16->match111/fork0/段内静默0,pin jw1 10名,suite1835/0;残差live句柄bit63形与sub-cap over-read及ASM scanner feed累积1048560帽/writer depth256帽及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_json核心守卫已修(90161自选最弱面第三十段):核心33名(parse/kind/object_get/array_get/object_key_at/object_get_string/object_get_bool/as_bool/object_get_i64/as_i64/object_get_f64/as_f64/object_set_string/object_set_i64/object_set_f64/object_set_bool/object_set_null/object_set_node/object_remove/array_push_string/array_push_i64/array_push_f64/array_push_bool/array_push_null/array_push_node/string_ptr/string_len/value_count/free/stringify/buffer_data/buffer_len/buffer_free)len/klen/vlen/index i63归一(负klen/vlen空key/value,klen0或超DATA_MAX或null正len返家族码obj_get/get_string/set/remove1与get_bool/i64/f64 3,bit63归0,huge62归负,parse负/超帽返0,句柄判定序不变);旧ASM len/klen/vlen/index无符号且unwrap/free/buffer野句柄解引用(parse负len与set/push负vlen及负/bit63句柄SIGSEGV,负klen错过空key),emit_c核心len/klen/vlen/index未i63归一,interp get_bool/i64/f64空key未捕获Not_found崩修返3,probe140形match91/fork49/静默24->match140/fork0/段内静默0,pin js1 10名,suite1825/0;残差writer/scanner/stream子簇未覆盖与live句柄bit63形及sub-cap over-read及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_yaml守卫已修(90036自选最弱面第二十九段):全31名(parse/parse_at/count_documents/new/free/last_error/kind/get_string/get_i64/get_f64/get_bool/array_len/table_len/array_get_string/array_get_i64/table_key_at/set_string/set_i64/set_f64/set_bool/set_null/set_table/array_push_string/array_push_i64/array_push_f64/array_push_bool/array_push_null/array_push_table/remove/stringify/to_json)len/plen/vlen/index i63归一(负plen/vlen返1异toml空path,parse负len err返0,bit63归0,huge62归负,parse_at负index空流null root非空返0err空,超DATA_MAX parse返0err空其余返1,doc判定先于plen/vlen,slot预清不变);旧ASM len/plen/vlen/index无符号(parse/count负len SIGSEGV,getter负plen miss,write check doc前1e6帽,free(0)命中空槽返0,stringify/to_json浮点1.5印.5@),emit_c len/plen/vlen/index未i63归一且snapshot超DATA_MAX panic101,probe127形match85/fork42/静默24->match127/fork0/段内静默0,pin ya1 10名,suite1815/0;残差live句柄bit63形与sub-cap over-read及ASM活表64 doc帽与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_toml守卫已修(89951自选最弱面第二十八段):全29名(parse/new/free/last_error/kind/get_string/get_datetime/get_i64/get_f64/get_bool/array_len/table_len/array_get_string/array_get_i64/table_key_at/set_string/set_datetime/set_i64/set_f64/set_bool/set_table/remove/array_push_string/array_push_datetime/array_push_i64/array_push_f64/array_push_bool/array_push_table/stringify)len/plen/vlen i63归一(负归一空path/value或parse负err返0,bit63归0,huge62归负,超DATA_MAX parse返0其余返1,slot预清与doc判定序不变);旧ASM plen/vlen无符号(setter负plen/vlen SIGSEGV,getter负plen错root/miss,parse bit63 len返0),emit_c len/plen/vlen未i63归一且snapshot超DATA_MAX panic101,probe93形match72/fork21/静默8->match93/fork0/段内静默0,pin to1 10名,suite1805/0;残差live句柄bit63形与sub-cap over-read及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_regex守卫已修(89858自选最弱面第二十七段):全22名(compile/match/group_ptr/group_len/group_start/group_count/free/match_free/match_all/match_list_count/match_list_at/match_list_free/replace/replace_all/buffer_data/buffer_len/buffer_free/split/split_count/split_ptr/split_len/split_free)len/idx i63归一(len<=0空串 null正len返0 len超DATA_MAX返0,idx bit63归0 huge62归负miss),free五名毒化magic(二free返2 死后访问miss match_after_free返0),split limit有符号(负limit首片即停);旧ASM len/idx无符号(负len match/match_all/split/replace返0或replace rlen负SIGSEGV,超DATA_MAX越界读编译/match,bit63 idx miss)free不毒化(二free返0 死后全活)split limit无符号(负作无界),emit_c len/idx未i63归一(huge62 len超DATA_MAX返0 bit63 idx miss),probe86形match64/fork22/静默20->match86/fork0/段内静默0,pin rx1 10名,suite1795/0;残差live句柄bit63形(interp i63截断命中,ASM指针magic/emit_c全宽miss)与replace buffer 65528 cap(ASM bufblk固定,interp/emit_c无帽)及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_deno守卫已修(89755自选最弱面第二十六段):两名(sa_deno_atob/sa_deno_btoa,uuid仅结构形)len i63归一,len<=0空句柄,null正len响亮error[Runtime]: expected pointer rc1先于超帽,len超DATA_MAX panic101,atob pad宽容(=槽位值0只抑本字节,描述符实长);旧ASM len无符号(负/huge62/bit63 alloc回绕SIGSEGV或0句柄)null正len SIGSEGV超帽返0 atob pad严格拒,emit_c null返0且超帽先于null,probe52形match33/fork19/静默9->match50/fork2/段内静默0,pin dn1 10名,suite1785/0;残差超DATA_MAX panic101明细文(interp block明细对ASM/emit_c canonical,rc229同)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_io守卫已修(89639自选最弱面第二十五段):十名(sa_io_stdin/stdout/stderr/flush/close/write/write_all/read/read_exact/read_line)句柄1/2/3 i63归一,write/write_all len i63归一(len<=0不写slot=len,null正len响亮expected pointer先于坏句柄,坏句柄返2 slot不动,h3写stderr其余写stdout,null slot写后响亮store to non-pointer),read坏句柄返2 slot不动 cap<=0 slot0返0 cap超DATA_MAX slot0返6,read_exact坏句柄返2 len<=0返0 len超DATA_MAX/null buf正len/EOF返6,read_line坏句柄返2 slot不动 maxb<=0空buffer maxb界内读行;旧ASM read/read_exact/read_line用recvfrom syscall45(pipe/file stdin全坏 read cap0返2),write_all/read_exact坏句柄返6,write h1写fd0,write负len无符号巨写,read_line界为saved-r14无界,emit_c/ASM句柄全宽(bit63形拒),null data静默返0/null slot emit_c跳过ASM SIGSEGV,interp read负cap Bytes.create崩/read超帽真分配;ASM改read syscall0+fd映射+界上栈,三端i63+null响亮+超帽守卫,probe83形match43/fork40/静默29->match81/fork2/段内静默0,pin io1 10名,suite1775/0;残差write/write_all超DATA_MAX panic101明细文(interp block明细对ASM/emit_c canonical,rc229同)与read_line maxb超16MiB ASM截断界与read null buf有数据形及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;buffer句柄守卫已修(89550自选最弱面第二十四段):十名(sa_fmt_buffer_data/len/free/write_to+sa_io_buffer_data/len/free+sa_time_buffer_data/len/free)共享interp fmt_buffers表,unknown data null len0 fmt/io free返0 time free返2,live跨族同读 free后全族dead(data null len0 time二free返2 fmt/io返0) write_to live wh1写内容 wh0/unknown/dead返2;旧ASM fmt/io trio无校验(unknown len SIGSEGV/data返h+16/free no-op dead仍读) time trio magic独占(fmt/str句柄拒)write_to读[h+8](time句柄len=magic巨量写),ASM统一描述符校验([h]=len [h+8]=cap>=len或magic heap偏移8mod16)free毒化[h]=-1/[h+8]=0 write_to len取[h] io read_line盖[h+8]=len,probe75形match38/fork37/静默20->match74/fork1/段内静默0,pin bf1 10名,suite1765/0;残差write_to wh3形(interp net句柄查无返2 ASM raw fd3写失败返6 p74)与wild heap描述符巧合形及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_modstate守卫已修(89426自选最弱面第二十三段):四名(sa_modstate_get_u64/sa_modstate_set_u64/sa_modstate_get/sa_modstate_set)全宽key/value(alias同表,0/负/2^62/bit63 key互异,miss返0,overwrite,miss/set返0);旧ASM 64条表第65 distinct key set返5静默丢弃(get返0)对interp/emit_c无帽返0读回,ASM表扩4096条(bss 1024->65536),probe58形match26/fork32/静默32->match57/fork1/段内静默0,pin ms1 10名,suite1755/0;残差ASM活表4096条帽(第4097 distinct key set返5,p58)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_sync守卫已修(89311自选最弱面第二十二段):十六名(sa_sync_mutex_new/lock/unlock/try_lock/waitgroup_new/add/done/wait/rwlock_new/rlock/runlock/lock/unlock/once_new/once_do/destroy)句柄基100000四kind顺序分配,unknown/0/负/2^62/bit63句柄i63归一mutex lock/unlock/try_lock与waitgroup add自创(waitgroup done/wait unknown无操作返0) rwlock四名/once_do unknown返3不调回调,destroy 0返1 unknown返3且清四kind,once_do已done返0不调 null entry先标done返2 unknown null entry返3,new替换unknown自创同kind状态,null out槽(new四名/try_lock)响亮error[Runtime]: store to non-pointer rc1;旧ASM 64槽别名(h-1)&63/句柄自1/unknown rwlock/once/destroy静默返0/once unknown调回调,emit_c null静默跳过与new保留自创状态,ASM null SIGSEGV,probe64形match19/fork45/静默36->match64/fork0/段内静默0,pin sy1 10名,suite1745/0;残差ASM活表4096 entry帽与跨族共享句柄计数(ASM sync自有计数)及once wild非null entry与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_chan守卫已修(89183自选最弱面第二十一段):八名(sa_chan_make/send/recv/len/cap/destroy/close/select)句柄基100000顺序分配 cap i63归一只记不执法 send无界FIFO双字,unknown/0/负/2^62/bit63句柄i63归一send/recv/select自创队列(len可读 cap仍3) len/cap/destroy/close unknown返3不写槽 destroy/close 0返1,destroy后send/recv自创 close后send panic109 recv排空 select send不查closed,select count i63归一(负/2^62走default/blocked) op0 recv其余send default out_index=-1且out_closed不动 blocked返1073741824两槽不动,null槽响亮error[Runtime]: store to non-pointer rc1 null value/cases/ops/slots响亮sa_chan_<名>: bad pointer argument(closed先panic109 len/cap unknown null槽仍返3),make替换unknown自创队列并清closed;旧ASM 64槽别名(h-1)&63/64消息环覆盖/句柄自1/unknown len返3/select count无符号扫,emit_c null静默跳过与make保留自创队列closed,ASM null SIGSEGV,probe67形match33/fork33/静默20->match67/fork0/段内静默0,pin ch1 10名,suite1735/0;连带修rsa_jwk负len有符号守卫(旧无符号扫描靠bss布局侥幸停,chan表扩大暴露x1 asm139);残差ASM活表4096 entry/65536消息池帽与跨族共享句柄计数(ASM chan自有计数)及select count超DATA_MAX/16 blocked形与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_growvec守卫已修(89059自选最弱面第二十段):九名(sa_growvec_new/len/reserved/capacity/is_empty/data_ptr/push/extend_from_slice/free)elem1 new正常(cap/rsv公式不变,负elem/max与真溢出仍panic1216,零elem/零max合法),null gv len/reserved/capacity/is_empty/push响亮error[Runtime]: sa_growvec_<名>: bad pointer argument rc1 data_ptr响亮load from non-pointer free空操作 extend空slice返null null slice响亮bad pointer argument,free后头毒化rsv=-1访问/push/data_ptr/二次free panic105 extend空slice仍返gv,push写界offset=len*elem须0<=offset且offset+写宽(1/2/4/其余8)<=rsv否则panic1215(满cap仍1215先判),extend非空/负长panic1216旧形保留;旧elem1 new在interp/emit_c被i63溢出判误杀panic1216而ASM正常/null gv与free后ASM/emit_c SIGSEGV或静默读旧头/push越reservation interp panic101对ASM SIGSEGV对emit_c静默写,probe64形match31/fork33/静默3->match63/fork1/段内静默0,pin gv1 10名,suite1725/0;残差new elem2^40 max1超帽形(p64 interp/emit_c calloc panic1217对ASM mmap懒分配ok)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_idmap/sa_idset守卫已修(88842自选最弱面第十九段):十七名(sa_idmap_new/free/set/set_u64/get/get_u64/has/remove/len/clear+sa_idset_new/free/add/has/remove/len/clear)句柄共享计数base100000 map/set同池,0返1 unknown/dead/跨表返3,set负vlen归一空 null负/0存空 null正len与vlen超DATA_MAX返1保旧(unknown先返3),value拷贝heap存储,get cap小/0/负返9 olen先写 cap负不拷贝 null out buf跳拷贝 miss olen写0返3 unknown olen不动返3,null out槽/olen写点响亮error[Runtime]: store to non-pointer rc1三端同文(unknown不写点返3);旧ASM句柄自1分表计数精确值静默/colls16与entries1024帽返5静默/value走64K glob arena无界溢出/get cap负无符号拷贝返0静默/null槽解引用SIGSEGV,interp null正len抛Runtime与超界panic101镜像emit_c sa_cx_st_in,emit_c null槽跳过改响亮,ASM colls扩4096 entries扩16384,probe64形match39/fork25/静默10->match62/fork2/段内静默0,pin id1 10名,suite1715/0;残差句柄bit63与vlen2^62 i63截断形(两端截断命中/作空,ASM全宽miss/超DATA_MAX返1)与ASM活表4096 colls/16384 entries帽及bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_env守卫已修(88739自选最弱面第十八段):七名(sa_env_get/sa_env_has/sa_env_set_var/sa_env_remove_var/sa_env_buffer_data/sa_env_buffer_len/sa_env_buffer_free)坏key(空/含NUL/含=/klen负归一空/null key正len/klen超DATA_MAX)get返0 has返1 set/remove返1不入表不删,value负len归一空 null负/0存空值 null正len与vlen超DATA_MAX set返1内容不变,set拷贝key/value get返descriptor(len+0/bytes+16)free恒0不朽,buffer unknown/null/huge句柄data null len0;旧ASM has坏key返3静默/null正len key与value解引用SIGSEGV/set负与null负vlen rep movsb SIGSEGV/buffer_data返h+16静默/buffer_len unknown解引用SIGSEGV/override表32槽超帽返5,interp null正len抛Runtime与超界panic101镜像emit_c sa_cx_env_in,ASM表扩4096槽,probe64形match37/fork27/静默11->match63/fork1/段内静默0,pin env1 10名,suite1705/0;残差ASM override活表4096帽(第4097 distinct key set返5)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_bytes_buffer守卫已修(88672自选最弱面第十七段):七名(sa_bytes_buffer_new/sa_bytes_buffer_append/sa_bytes_buffer_append_byte/sa_bytes_buffer_data/sa_bytes_buffer_len/sa_bytes_buffer_clear/sa_bytes_buffer_free)三端表语义,unknown/dead句柄append/append_byte/clear/free返2 len0 data null(句柄判定先于len/null),append负len归一空返0 null负/0返0 null正len与len超DATA_MAX返1内容不变,append拷贝入表data指向表内存储mutate跨append同步,存储增长无固定帽;旧ASM裸指针句柄unknown解引用SIGSEGV/free no-op死后全返0静默/固定cap65528超帽返5/负len无符号判返5或rep movsb SIGSEGV,interp data共享intern缓存别名mutate丢失,probe58形match29/fork29/静默19->match56/fork2/段内静默0,pin bb1 10名,suite1695/0;残差append len极大i63截断形(2^62 interp/emit_c截断负作空返0,ASM超DATA_MAX返1)与ASM活表4096帽(new返0)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_global守卫已修(88607自选最弱面第十六段):六名(sa_global_u64_add/sa_global_u64_set/sa_global_u64_set_once/sa_global_u64_get/sa_global_bytes_set/sa_global_bytes_get)负klen/vlen归一空串,null key/value正len与超DATA_MAX返1不入表(interp镜像emit_c sa_cx_st_in bad),null out slot/olen响亮error[Runtime]: store to non-pointer rc1三端同文,u64 key拷贝入arena(旧只存指针改buffer后hit/miss反转静默),bytes cap有符号判(cap负返9 olen先写不拷贝)与null out buf跳拷贝,旧负klen存unmatched len空get miss静默/null key存null返0或miss3/bytes null与负len解引用SIGSEGV/null slot SIGSEGV,probe59形match20/fork39/静默14->match57/fork2/段内静默0,pin gl1 10名,suite1685/0;残差klen/cap极大i63截断形(2^62 interp/emit_c截断负作空/9,ASM超DATA_MAX返1/cap原值)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;sa_fmt守卫已修(88536自选最弱面第十五段):十名(sa_fmt_i64/sa_fmt_u64/sa_fmt_bool/sa_fmt_bytes/sa_fmt_i64_into/sa_fmt_u64_into/sa_fmt_bool_into/sa_fmt_bytes_into/sa_fmt_f64_into/sa_fmt_f64_shortest_into)ASM base归一(base16 hex与i64产出base8 octal补码原位,其余base一律十进制)镜像interp/emit_c,into六名null out返0写slot与null slot返0写out守卫(interp null slot no-op镜像emit_c sa_fmt_into),bytes产出len<=0空串,f64 prec负取abs,旧任意base静默错值与base1栈砸SIGSEGV/负hex与负octal符号幅值/into null out与slot解引用SIGSEGV/f64 prec负timeout,probe57形match29/fork28/静默10->match55/fork2/段内静默0,pin fm1 10名,suite1675/0;残差bytes null正len(interp响亮rc1/ASM与emit_c SIGSEGV方向未锁)与bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;net地址守卫已修(88421自选最弱面第十四段):ASM八名(sa_net_ipv4_parse_ascii/sa_net_ipv6_parse_ascii/sa_net_socket_addr_v4_parse_ascii/sa_net_socket_addr_v6_parse_ascii/sa_net_ipv4_format_ascii/sa_net_ipv6_format_ascii/sa_net_socket_addr_v4_format_ascii/sa_net_socket_addr_v6_format_ascii)parse四入口tlen有符号守卫<0或>1073741824返0镜像emit_c sa_cx_net_*_parse DATA_MAX判与负len归一空串/interp bytes_of_ptr界,out先清零与null text/out返0 ASM既有守卫三端同,format cap负作无穷大全写返1与cap小截断返0 olen0与null addr/out/olen返0三端同,旧v4/s4负len与v4 len2^62放行解析返1写out静默错值3形/s4与s6 len2^62 SIGSEGV,probe60形match55/fork5/静默3->match60/fork0/段内静默0,pin na1 10名,suite1665/0;残差bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;DER/x509 cap守卫已修(88313自选最弱面第十三段):ASM十二名(sa_x509_spki/sa_x509_subject/sa_x509_subject_cn/sa_x509_public_key/sa_x509_validity/sa_ecdsa_signature_der_to_raw/sa_ecdsa_signature_raw_to_der/sa_rsa_jwk_to_spki/sa_rsa_spki_to_jwk/sa_ecdsa_p256_public_key_from_spki/sa_ed25519_public_key_from_spki/sa_ed25519_seed_from_pkcs8)cap有符号判镜像interp x509_write_out/emit_c sa_cx_der_write_out,.Lx_write_out/.Lrsa_j_trunc/.Lrsa_s_trunc三处ja改jg,负len返1与null槽返1 ASM既有守卫三端同,cap负返9 olen先写不写out,public_key algo先写,旧cap负无符号放行写out返0静默错值9形,probe78形match69/fork9/静默9->match78/fork0/段内静默0,pin x1 10名,suite1655/0;残差bcrypt/rsa sign-verify-oaep/ed25519-ecdsa sign-verify规格面与一般null-OOB维持登记;crypto余簇守卫已修(88205自选最弱面第十二段):ASM九名(sa_pbkdf2_hmac_sha256/sa_hkdf_sha256/sa_crypto_random_bytes/sa_crypto_timing_safe_equal/sa_pem_decode/sa_base64url_encode/sa_base64url_decode/sa_aes_gcm_encrypt/sa_aes_gcm_decrypt)负len归一空串与null负放行镜像interp bytes_of_ptr/emit_c sa_cx_cr_pbkdf2/hkdf/random/timing_equal/pem_decode与sa_cx_base64url_encode/decode、sa_cx_aes_gcm,pbkdf2 iter<1/out_len<0有符号返1先于null面且out_len=0仍查null正len,hkdf三len归一salt空走zeros32且out_len=0同查,random负len显式返6,timing双负等长判等1,pem去slot预写0(未找到写0)cap有符号判trunc,base64url dlen负返1 slot不动cap无符号不变(cap负放行),aes cap有符号判trunc klen<=0跳key null判(slot=olen先写)decrypt堆临时缓冲验tag后拷贝(tag不符不写),旧负len入hmac/查找/循环timeout或SIGSEGV与null负返1/pem slot预写与cap负放行/base64url负len写slot返9/aes cap负放行与klen负null slot不动与decrypt tag不符已写明文静默错值,probe62形match35/fork27/静默18->match61/fork1/段内静默0,pin cr1 10名,suite1645/0;残差len极大正数与i63截断形(p62 pbkdf2 pwlen2^62)interp截断负作空pw/emit_c超SA_CX_DATA_MAX返1/ASM入hmac timeout三形,len极大/i63待裁登记;crypto hash/hmac簇守卫已修(88144自选最弱面第十一段):ASM十名(sa_md5/sa_sha1/sa_sha256/sa_sha384/sa_sha512/sa_hmac_sha1/sa_hmac_sha256/sa_hmac_sha512/sa_hmac_sha1_hex/sa_hmac_sha256_hex)负len归一空串与null负len放行镜像interp bytes_of_ptr/emit_c sa_cx_cr_hash/hmac_entry/hmac_hex,hmac klen/mlen各自归一,hmac_hex cap改有符号判trunc(cap负返9不写,out_len先写need,cap判定先于null out),旧负len入digest越界SIGSEGV与null负返1/hex cap负无符号放行写hex静默错值,probe47形match22/fork25/静默10->match46/fork1/段内静默0,pin hw1 10名,suite1635/0;残差len极大正数与i63截断形(p47 sha256 len2^62)interp截断负作空串/emit_c超SA_CX_DATA_MAX返1/ASM越界SIGSEGV三形,len极大/i63待裁登记;sa_string产出型簇守卫已修(88086自选最弱面第十段):ASM sa_string十名(concat/from_bytes/from_char_code/from_code_point/to_lower_ascii/to_upper_ascii/repeat/pad_start/pad_end/replace)负len归一空串与null正len返0句柄镜像interp bytes_of_ptr/emit_c sa_cx_st_in,repeat count负作0且bad先于count判定,pad target有符号比较与plen归一0返s克隆,replace三len归一(nlen负空针逐字插入/rlen负空替换),from_code_point去movsxd edi截断改全宽有符号判(2^32+65返U+FFFD),旧负len/null解引用SIGSEGV与pad plen负/replace nlen负静默错值,probe56形match16/fork40/静默6->match55/fork1/段内静默0,pin sp1 10名,suite1625/0;残差len极大正数与i63截断形(p56 concat alen2^62)ASM alloc超帽返0对两端作空串返def,len极大/i63待裁登记;sa_string检索簇守卫已修(87921自选最弱面第九段):ASM sa_string九名(index_of/index_of_fold/index_rel/last_index_of/last_byte/index_byte/starts_with/ends_with/code_point_at)负len归一空串与null正len bad守卫值(index系-1/starts-ends0/code_point-1)镜像interp bytes_of_ptr/emit_c sa_cx_st_in,from有符号语义(空针返min(from,hlen归一)/rel与index_byte原始from>hlen预判/code_point失败全宽rax-1修eax零扩展),旧无符号比较越界静默错值/null解引用SIGSEGV,probe52形match15/fork37/静默25->match51/fork1/段内静默0,pin sg1 10名,suite1615/0;残差from极大正数与i63截断形(p52 index空针from2^62)ASM钳hlen返6对两端返-2^62,len/from极大/i63待裁登记;sa_str簇守卫已修(87825自选最弱面第八段):ASM sa_str十名(is_ascii/eq_ignore_ascii_case/utf8_validate/utf8_char_count/utf8_char_at/utf8_char_at_byte/utf8_lossy_next/utf8_char_range_at/trim_ascii_start_index/trim_ascii_end_len)负len有符号空串语义(is_ascii1/eq双空1一空0/validate0/count0/char_at3/char_at_byte3/lossy1/range3/trim0)与null正len bad守卫值镜像interp bytes_of_ptr/emit_c sa_cx_st_in,eq双负不等长归一相等,旧无符号循环越界静默错值/null解引用SIGSEGV,probe34形match12/fork22/静默11->match33/fork1/段内静默0,pin st1 10名,suite1605/0;残差len极大正数与i63截断形(p32 ascii len2^62)ASM越界扫返0对两端空串返1,len极大/i63待裁登记;mem_copy簇守卫已修(87691自选最弱面第七段):ASM sa_mem_copy/nonoverlapping负count有符号no-op/null dst-src no-op/重叠memmove方向(dst>src后向,旧前向涂抹静默),sa_mem_set负count/null no-op且补interp/emit_c镜像(旧仅ASM有名,两端响亮unknown/weak-stub),interp sa_mem_copy null src no-op同emit_c(旧抛Runtime),probe19形match5/fork14/静默1->match18/fork1/段内静默0,pin mc1 10名,suite1595/0;残差count极大正数与i63截断形(p16 copy count2^62)ASM越界SIGSEGV对两端no-op,len/cnt极大/i63待裁登记;peer compare helpers守卫已修(87527自选最弱面第六段):ASM sa_hexdec(+simd)/sa_esc_html负len有符号返0,sa_b64dec(+simd)负len/null in返0且null out只计数,sa_mfind_u8守卫序(null hay hlen>0返hlen先于nlen判定/nlen<=0与hlen<=0返0),sa_mfind_u32 cnt<=0/null返cnt,interp sa_b64dec null in返0同emit_c与同簇守卫,sa_b64dec单独声明.Lb64_val发射漏项补;probe25形match10/fork15/静默10->match24/fork1/段内静默0,pin mf1 10名,suite1585/0;残差len/cnt极大正数与i63截断形(p23 hex len2^62)ASM越界对两端守卫值,len极大/i63待裁登记;unicode len帽已修(87387自选最弱面第五段):ASM sa_unicode_normalize len<=0返0前置(form校验前)/200000硬帽改heap_cap预界+scratch系数80->32(最坏展开compat U+FDFA 18cp/3B=6cp/字节,scratch需<=24*len)/out_cap有符号比(cap负不写,旧无符号误写静默),probe17形match4/fork13/静默1->match16/fork1/静默0,pin uni1 8名,suite1575/0;残差len使cursor+32*len超heap_cap(40M形)ASM panic1402 OOM对interp/emit_c ok,arena累积帽登记类;malloc负守卫已修(87279自选最弱面第四段):ASM malloc/realloc/sa_mem_realloc负/i63截断负panic107/1704 exact三端(probe15形match4/fork11/静默1->match13/fork2/静默0,pin nbr1neg 7名,suite1567/0),旧登记shapes malloc负返null核正为返nz;残差超帽正数malloc(2^40) interp Fatal Out of memory rc2/ASM+emit_c null,realloc(2^40) interp Fatal rc2/ASM exit40/emit_c null,语义未裁登记明列;PQ8邻面已实施退役KF-ABT-01/KF-NBR-02(86547)"
  ]
}
```

### KF-NBR-04
```json
{
  "id": "KF-NBR-04",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "abort-fortify",
  "name": "fortify/glibc内部文",
  "shapes": {
    "interp": {
      "rc": 134,
      "wait": null,
      "stdout": "",
      "stderr": "fortify/glibc内部文"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "登记邻面",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 83929,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "segment2闭合(83929补号)",
  "gaps": [
    "邻面不构成归一资格"
  ]
}
```

### KF-NBR-05
```json
{
  "id": "KF-NBR-05",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "abort-panic134",
  "name": "panic(134)文",
  "shapes": {
    "interp": {
      "rc": 134,
      "wait": null,
      "stdout": "",
      "stderr": "panic文"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "登记邻面",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 83929,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "segment2闭合(83929补号)",
  "gaps": [
    "邻面不构成归一资格"
  ]
}
```

### KF-PAN-01
```json
{
  "id": "KF-PAN-01",
  "layer": "B",
  "class": "panic101",
  "key_type": "class-rule",
  "key": "panic101",
  "name": "panic101",
  "shapes": {
    "interp": {
      "rc": 229,
      "wait": null,
      "stdout": "",
      "stderr": "PANIC: code=101 memory access out of bounds+可选细节后缀",
      "stderr_suffix_pattern": " \\(block -?\\d+ @ -?\\d+ \\+ \\d+\\)\\n?"
    },
    "emit_c": {
      "rc": 229,
      "wait": null,
      "stdout": "",
      "stderr": "PANIC: code=101 memory access out of bounds"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "panic101",
    "allow_fields": [
      "stderr_prefix",
      "stderr_suffix"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "RESULT-ruili-c-panic-residual-closure-20261223.md",
      "PROBE-ruili-c-sq5-class-level-20261223.md"
    ],
    "class_level_coverage": true,
    "class_level_ruling_relay": 85892
  },
  "pin_lock": null,
  "applicability": "类级",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "panic-residual段",
  "last_seen": "SQ5类级覆盖段",
  "gaps": [
    "类级面只核interp/emit_c双端;ASM bounds守卫SIGSEGV面归KF-NBR-01邻面登记,不入本类归一",
    "interp后缀只许block形(固定宽度3处同形);后缀数值不核对真实block/off/width(等价类口径83211)",
    "stdout只核各在场端逐字同,不核内容;双端同错stdout不在本类判定面"
  ]
}
```

### KF-SIG-01
```json
{
  "id": "KF-SIG-01",
  "layer": "B",
  "class": "sigpipe",
  "key_type": "class-rule",
  "key": "sigpipe",
  "name": "SIGPIPE继承(write/send)",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "-1/EPIPE",
      "stderr": ""
    },
    "emit_c": {
      "rc": 141,
      "wait": "SIGPIPE",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "sigpipe",
    "allow_fields": [
      "rc",
      "wait"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83112,
    "ruling_relay": 83159,
    "files": [
      "DESIGN-ruili-c-writev-sendmsg-20261223.md",
      "RESULT-ruili-c-writev-sendmsg-design-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "segment2 T3",
  "gaps": [
    "继承write/send登记分叉不双计;MSG_NOSIGNAL/忽略处置双端同-1/EPIPE"
  ]
}
```

### KF-TLS-01
```json
{
  "id": "KF-TLS-01",
  "layer": "A",
  "class": "flaky-tls",
  "key_type": "pin",
  "key": "tls server asm 1302 mtls openssl",
  "name": "tls server asm 1302 mtls openssl",
  "shapes": {
    "asm": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "响亮FAIL间歇(F-conn/F-hs/F-io/F-srv)"
    }
  },
  "cause": "flaky 测试形",
  "normalize": {
    "equiv_class": "flaky-tls",
    "allow_fields": [
      "rc",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83436,
    "ruling_relay": 83467,
    "files": [
      "DESIGN-ruili-c-tls-flaky-attribution-20261223.md",
      "RESULT-ruili-c-tls-flaky-attribution-20261223.md",
      "RESULT-ruili-c-tls-fq-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": 2,
    "consecutive_red": 3
  },
  "first_seen": "tls-flaky段",
  "last_seen": "87028自选最弱面第三段 hello拷贝帧溢出+serial_hex修 probe11形静默0 pin5 suite1560/0",
  "gaps": [
    "G5已补观测pin tls server emit_c 1302 mtls weak-stub:emit_c tls_server族未镜像,weak-stub响亮+err+rc1 exact锁,不再无观测",
    "C根因已修+87028核正:negotiated_json无sni字段,SNI本体不存储(仅has_sni标志),旧登记SNI>768垃圾面不成立(OpenSSL客户端拒发>253 servername);真形为hello拷贝把record缓冲改指帧768区,mtls client flight>768溢出帧(RSA4096/3072/双链probe ASM SIGSEGV),已删hello拷贝只留ALPN栈拷贝(rbp+2048),probe11形before match4/fork7/静默3->after match8/fork3/静默0;同面peer_cert_chain_json serial_hex索引多inc取签名OID静默错值已修,pin tls01 5名(serial exact双端/双链flight/长ALPN negotiated);残差:RSA>2048客户端CertificateVerify验签ASM响亮拒(decrypt_error alert,interp通),既有面登记未修",
    "A/B已落地:driver就绪轮询(refused重连)/等Verification与回显/失败四分类F-conn/F-hs/F-io/F-srv+chk_cnt分段码,登记名仅F-conn retry-once且flaky-first/flaky-retry双计数,其余类不重试;首跑失败率待后续段观察,stale=2/consecutive_red=3不变,连绿销登记N未裁不退役"
  ]
}
```

### KF-TMO-01
```json
{
  "id": "KF-TMO-01",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "45cf214bd6",
  "name": "httpfetch",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "慢终止",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-02
```json
{
  "id": "KF-TMO-02",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "b379df7654",
  "name": "httpasync",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "慢终止",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-03
```json
{
  "id": "KF-TMO-03",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "e4bc24474d",
  "name": "rsakeygen",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "慢终止",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-04
```json
{
  "id": "KF-TMO-04",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "acfa451075",
  "name": "cpu_ns",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "pos=1 inc=1 acc=1 sleep_lt=1 wall_ge=1\n",
      "stderr": ""
    }
  },
  "cause": "慢终止",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "P-K6对账四法(84169)",
  "gaps": []
}
```

### KF-TMO-05
```json
{
  "id": "KF-TMO-05",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "ad9bab9cfa",
  "name": "asm_mirror",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "慢终止",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "P-K6对账四法(84169)",
  "gaps": []
}
```

### KF-TMO-06
```json
{
  "id": "KF-TMO-06",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "561a74df1f",
  "name": "server_src",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "不终止语料形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape",
      "stderr_prefix"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md",
      "PROBE-ruili-c-tmo-fifth-cluster-20261223.md",
      "known-fork-registry-tmo5-evidence-20261223.jsonl"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "96743 oh1 ssh server9名emit_c镜像后stderr前缀核正去weak-stub诊断行(timeout形不变,双端timeout/stdout空)",
  "gaps": [
    "G2已定位(第五簇):idx196 5809B/246行 const4(HOST/HK/OK/ERR_MSG) extern11(含supported/auth_deny,无channel_*) func chk/serve_pw/serve_pk done38纯auth(pw+pk两次accept);C端首行序supported/listen/accept/auth_accept/auth_deny/auth_next与登记前缀逐字合,判定归一-登记等价/timeout;ASM native rc235 PANIC107响亮终止(登记shapes无asm面,478口径外观测不翻);同名第四例d5811000a8 match_stub不继承登记(G2守门实证)"
  ]
}
```

### KF-TMO-07
```json
{
  "id": "KF-TMO-07",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "aa9be8cd9b",
  "name": "server_src",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "不终止语料形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape",
      "stderr_prefix"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md",
      "PROBE-ruili-c-tmo-fifth-cluster-20261223.md",
      "known-fork-registry-tmo5-evidence-20261223.jsonl"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "96743 oh1 ssh server9名emit_c镜像后stderr前缀核正去weak-stub诊断行(timeout形不变,双端timeout/stdout空)",
  "gaps": [
    "G2已定位(第五簇):idx192 6467B/259行 const6(+OUT/ERR) extern17(auth全+channel_accept/exec/write/read/send_exit/close) func chk/serve(bind,mode)x2 done55 auth+channel全面;C端首行序supported/listen/accept/auth_accept/channel_exec/auth_next与登记前缀逐字合,判定归一-登记等价/timeout;ASM native rc235 PANIC107响亮终止(登记shapes无asm面,478口径外观测不翻);同名第四例d5811000a8 match_stub不继承登记(G2守门实证)"
  ]
}
```

### KF-TMO-08
```json
{
  "id": "KF-TMO-08",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "ca81c6fbd7",
  "name": "server_src",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "不终止语料形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape",
      "stderr_prefix"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md",
      "PROBE-ruili-c-tmo-fifth-cluster-20261223.md",
      "known-fork-registry-tmo5-evidence-20261223.jsonl"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "96743 oh1 ssh server9名emit_c镜像后stderr前缀核正去weak-stub诊断行(timeout形不变,双端timeout/stdout空)",
  "gaps": [
    "G2已定位(第五簇):idx199 3973B/148行 const5(HOST/HK/OUT/OK/ERR_MSG) extern14(无supported/auth_deny/channel_read) func chk单程main内联 done15 auth+channel write/exit0;C端首行序listen/accept/auth_next/auth_accept登记前缀3行逐字合,判定归一-登记等价/timeout;ASM native rc235 PANIC107响亮终止(登记shapes无asm面,478口径外观测不翻);同名第四例d5811000a8 match_stub不继承登记(G2守门实证)"
  ]
}
```

### KF-TMO-09
```json
{
  "id": "KF-TMO-09",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "856b063763",
  "name": "m",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "不终止语料形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-10
```json
{
  "id": "KF-TMO-10",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "b035b476ae",
  "name": "thr_sig",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "R",
      "stderr": ""
    },
    "emit_c": {
      "rc": 8,
      "wait": null,
      "stdout": "R",
      "stderr": ""
    }
  },
  "cause": "等外部信号",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "登记等价",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "P-K6对账四法(84169)",
  "gaps": []
}
```

### KF-TMO-11
```json
{
  "id": "KF-TMO-11",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "29755ec96b",
  "name": "flaky边缘1",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "flaky 测试形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "flaky 边缘",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": 2,
    "consecutive_red": 3
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-12
```json
{
  "id": "KF-TMO-12",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "2f386f544b",
  "name": "flaky边缘2",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "flaky 测试形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "flaky 边缘",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": 2,
    "consecutive_red": 3
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-13
```json
{
  "id": "KF-TMO-13",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "9127ab8fd9",
  "name": "flaky边缘3",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "flaky 测试形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "flaky 边缘",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83402,
    "ruling_relay": 83436,
    "files": [
      "DESIGN-ruili-c-corpus-timeout-closure-20261223.md",
      "RESULT-ruili-c-corpus-timeout-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": 2,
    "consecutive_red": 3
  },
  "first_seen": "corpus-timeout段",
  "last_seen": "corpus-timeout段",
  "gaps": []
}
```

### KF-TMO-14
```json
{
  "id": "KF-TMO-14",
  "layer": "A",
  "class": "timeout",
  "key_type": "hash",
  "key": "9167d8f1f9",
  "name": "flaky边缘4",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "timeout",
      "stdout": "",
      "stderr": ""
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "flaky 测试形",
  "normalize": {
    "equiv_class": "timeout",
    "allow_fields": [
      "timeout_shape"
    ],
    "short_transfer_scope": null
  },
  "status": "flaky 边缘",
  "batch": null,
  "ruling": {
    "dispatch_relay": 84841,
    "ruling_relay": 84911,
    "files": [
      "RESULT-ruili-c-corpus478-recheck-20261223.md",
      "known-fork-registry-corpus478-evidence-20261223.jsonl.gz",
      "PROBE-ruili-c-tmo-fifth-cluster-20261223.md",
      "known-fork-registry-tmo5-evidence-20261223.jsonl"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": 2,
    "consecutive_red": 3
  },
  "first_seen": "corpus478全扫段",
  "last_seen": "第五簇TMO G2/例名纯证据(84911/85088)",
  "gaps": [
    "例名已定位(第五簇):语料idx28 name字面?(475例230例name=?,无专名,hash唯一键) 128B cmpxchg小例(alloc8/cmpxchg seq_cst acquire/return0),pin tmo5 cmpxchg 9167 three-end rc0锁原例三端rc0双空;478第一跑interp单端5s timeout/C端rc0双空,单例复跑0.01-0.02s rc0,第二跑match,第五簇三端0.016/0.002/0.001s rc0;登记形为实测单端timeout形,非KF-TMO-11..13双端timeout形"
  ]
}
```

## candidates

## tombstones

### KF-ABT-01
```json
{
  "id": "KF-ABT-01",
  "layer": "A",
  "class": "abort",
  "key_type": "hash",
  "key": "d49c0efa46",
  "name": "abort_src",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": "PANIC: code=134 abort\n"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": "PANIC: code=134 abort\n"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "abort",
    "allow_fields": [
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 86547,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "abort段",
  "last_seen": "PQ8 abort三端形实施(86547)",
  "gaps": [
    "AB2已实施(84518):ASM两名(abort/sa_std_process_abort)写PANIC整行后SIGABRT信号死,stderr与interp/emit_c逐字同;exit形134/-6登记等价留存",
    "PQ8已实施(muse86547派入段统一):interp两名Abort_exn run_module整行+flush+SIGABRT信号死,emit_c sa_std_process_abort改整行后真abort,ASM不动;三端wait-6+整行逐字同,probe17形match4->15(fork仅ASM fork stub99邻面)静默0,pin4名;旧分叉形(interp/proc名exited134)再现入未解释"
  ]
}
```

### KF-ABT-02
```json
{
  "id": "KF-ABT-02",
  "layer": "C",
  "class": "abort",
  "key_type": "class-rule",
  "key": "abort-ab1-ab2",
  "name": "abort AB1/AB2",
  "shapes": {
    "interp": {
      "rc": 134,
      "wait": null,
      "stdout": "before\n",
      "stderr": "abort文"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": "PANIC: code=134 abort\n"
    }
  },
  "cause": "待实施消除",
  "normalize": {
    "equiv_class": "abort",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": "AB1/AB2",
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 83929,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "对应批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T4形锁入表",
  "last_seen": "AB2 ASM abort补齐(84518)",
  "gaps": [
    "AB1已实施(mismatch9 84320);AB2已实施(84518):ASM写整行去stub99,批落地退役墓碑;旧分叉形(stub99/信号无文)再现入未解释"
  ]
}
```

### KF-ASM-01
```json
{
  "id": "KF-ASM-01",
  "layer": "C",
  "class": "asm-text",
  "key_type": "class-rule",
  "key": "panic-asm-text",
  "name": "panic ASM固定码无文本(B2)",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "panic101",
      "stdout": "",
      "stderr": "规范文前缀+细节"
    },
    "asm": {
      "rc": 191,
      "wait": null,
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "待实施消除",
  "normalize": {
    "equiv_class": "asm-text",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": "B0/B1/B2",
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "RESULT-ruili-c-panic-residual-closure-20261223.md",
      "PROBE-ruili-c-panic-third-cluster-20261223.md",
      "RESULT-ruili-c-panic-third-cluster-20261223.md"
    ],
    "closure_relay": 85088
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "对应批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T4形锁入表",
  "last_seen": "panic第三簇B2实施(84911/85088)",
  "gaps": [
    "B1动态文已落地(84911第二簇):.Lsa_panic_dyn条件发射helper,Panic/Panic_msg/assert_eq三端逐字节等,probe27match静默0,pin panb1 20名;码/len i63归一+PQ6守卫emit_c同归一;B0 rc三码现形已等(1215=191/1216=192/9001=169)",
    "B2固定码文已落地(84911/85088第三簇):100/107(heap+stack)/109/1215push/1216reservation/1402form-UTF8拆标签/9001经B1 helper rodata文三端逐字节等,ASM growvec extend镜像i63 quirk(非零add_len恒1216 extend overflow,1215 extend标签不可达镜像),probe22形20match+2登记形静默0,pin panb2 23名;旧无文形再现入未解释",
    "邻面登记不随本条退役消失:ASM heap 16MiB arena帽(alloc>16MiB且<=1GiB ASM panic107/interp+C ok)、unicode len>200000/arena帽1402 OOM文、growvec new OOM 1217无文、null/OOB SIGSEGV与malloc负守卫面(PQ7);heap alloc>1GiB/负数三端统一panic107(85088),借码4点exact oracle文同簇闭合(见KF-PAN-02墓碑gaps更新)",
    "PQ7 heap帽评估(85892):邻面heap帽/1217现形probe21形+pin10名锁,评估推荐见RESULT-ruili-c-pq7-heap-cap-20261223.md;本条墓碑不变,邻面仍登记于KF-NBR-01 gaps",
    "PQ7 heap帽实施(86022):1217补文+三端守卫/neg-max panic1216/扩帽1GiB+16MiB已落地,probe29形after match25/fork4静默0,pin17名;本条墓碑不变,邻面残差仍登记于KF-NBR-01 gaps"
  ]
}
```

### KF-CAP-01
```json
{
  "id": "KF-CAP-01",
  "layer": "A",
  "class": "cap-loud",
  "key_type": "hash",
  "key": "f043b8a771",
  "name": "send cap",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "n=8,8 e=42,42 b=65,72\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: send: length past buffer bound\n"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "cap-loud",
    "allow_fields": [
      "rc",
      "stderr_text",
      "short_transfer"
    ],
    "short_transfer_scope": "per-entry"
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83372,
    "ruling_relay": 83402,
    "files": [
      "DESIGN-ruili-c-cap-loud5-closure-20261223.md",
      "RESULT-ruili-c-cap-loud5-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "残项20/23 mismatch9",
  "last_seen": "cap5路线B B5实施84756",
  "gaps": [
    "B5五名同翻实施(muse84756):interp超界改响亮cap文双端逐字同,旧分叉形再现命中墓碑入未解释"
  ]
}
```

### KF-CAP-02
```json
{
  "id": "KF-CAP-02",
  "layer": "A",
  "class": "cap-loud",
  "key_type": "hash",
  "key": "0a2362ff5e",
  "name": "sendto cap",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "n=8,8 e=42,42 b=65,72\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: sendto: length past buffer bound\n"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "cap-loud",
    "allow_fields": [
      "rc",
      "stderr_text",
      "short_transfer"
    ],
    "short_transfer_scope": "per-entry"
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83372,
    "ruling_relay": 83402,
    "files": [
      "DESIGN-ruili-c-cap-loud5-closure-20261223.md",
      "RESULT-ruili-c-cap-loud5-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "残项20/23 mismatch9",
  "last_seen": "cap5路线B B5实施84756",
  "gaps": [
    "B5五名同翻实施(muse84756):interp超界改响亮cap文双端逐字同,旧分叉形再现命中墓碑入未解释"
  ]
}
```

### KF-CAP-03
```json
{
  "id": "KF-CAP-03",
  "layer": "A",
  "class": "cap-loud",
  "key_type": "hash",
  "key": "a33df6abe4",
  "name": "write short",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "abcdr=4 e=42\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: write: length past buffer bound\n"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "cap-loud",
    "allow_fields": [
      "rc",
      "stderr_text",
      "short_transfer"
    ],
    "short_transfer_scope": "per-entry"
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83372,
    "ruling_relay": 83402,
    "files": [
      "DESIGN-ruili-c-cap-loud5-closure-20261223.md",
      "RESULT-ruili-c-cap-loud5-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "残项20/23 mismatch9",
  "last_seen": "cap5路线B B5实施84756",
  "gaps": [
    "B5五名同翻实施(muse84756):interp超界改响亮cap文双端逐字同,旧分叉形再现命中墓碑入未解释"
  ]
}
```

### KF-CAP-04
```json
{
  "id": "KF-CAP-04",
  "layer": "A",
  "class": "cap-loud",
  "key_type": "hash",
  "key": "20b9cc63b3",
  "name": "loud_cap_src",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "sendgt=0 sendn=8 wr=4\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: send: length past buffer bound\n"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "cap-loud",
    "allow_fields": [
      "rc",
      "stderr_text",
      "short_transfer"
    ],
    "short_transfer_scope": "per-entry"
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83372,
    "ruling_relay": 83402,
    "files": [
      "DESIGN-ruili-c-cap-loud5-closure-20261223.md",
      "RESULT-ruili-c-cap-loud5-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "残项20/23 mismatch9",
  "last_seen": "cap5路线B B5实施84756",
  "gaps": [
    "B5五名同翻实施(muse84756):interp超界改响亮cap文双端逐字同,旧分叉形再现命中墓碑入未解释"
  ]
}
```

### KF-CAP-05
```json
{
  "id": "KF-CAP-05",
  "layer": "A",
  "class": "cap-loud",
  "key_type": "hash",
  "key": "9d8c7d5e5b",
  "name": "recv 负 len",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "fails=0 e=42,42,42,11,42,42,42,42,42,14,42,11,42,22,42,42,11,42,42,42,42,11,88,9,107,22\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: recv: length past buffer bound\n"
    }
  },
  "cause": "规格端响亮拒",
  "normalize": {
    "equiv_class": "cap-loud",
    "allow_fields": [
      "rc",
      "stderr_text",
      "short_transfer"
    ],
    "short_transfer_scope": "per-entry"
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83372,
    "ruling_relay": 84169,
    "files": [
      "DESIGN-ruili-c-cap-loud5-closure-20261223.md",
      "RESULT-ruili-c-cap-loud5-closure-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "残项20",
  "last_seen": "cap5路线B B5实施84756",
  "gaps": [
    "B5五名同翻实施(muse84756):interp超界改响亮cap文双端逐字同,旧分叉形再现命中墓碑入未解释"
  ]
}
```

### KF-DIR-01
```json
{
  "id": "KF-DIR-01",
  "layer": "A",
  "class": "dir",
  "key_type": "hash",
  "key": "0222a233a8",
  "name": "closedir stack buf",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: closedir: no DIR source in the interpreter yet (opendir unimplemented)\n"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": "munmap_chunk(): invalid pointer\n"
    }
  },
  "cause": "held 缺口",
  "normalize": {
    "equiv_class": "dir-held",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83256,
    "ruling_relay": 83278,
    "closure_relay": 83929,
    "files": [
      "DESIGN dir-held3-closure(ocaml-sci-dir-held3-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "dir-held3段",
  "last_seen": "mismatch9逐名归因修复(84320)",
  "gaps": [
    "D1窄守卫已实施(mismatch9 84320):双端响亮同形match,退役墓碑;旧分叉形再现入未解释"
  ]
}
```

### KF-DIR-02
```json
{
  "id": "KF-DIR-02",
  "layer": "A",
  "class": "dir",
  "key_type": "hash",
  "key": "ede20be5ee",
  "name": "readdir(0)",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: readdir: no DIR source in the interpreter yet (opendir unimplemented)\n"
    },
    "emit_c": {
      "rc": null,
      "wait": "-11",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "held 缺口",
  "normalize": {
    "equiv_class": "dir-held",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83256,
    "ruling_relay": 83278,
    "closure_relay": 83929,
    "files": [
      "DESIGN dir-held3-closure(ocaml-sci-dir-held3-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "dir-held3段",
  "last_seen": "mismatch9逐名归因修复(84320)",
  "gaps": [
    "D1窄守卫已实施(mismatch9 84320):双端响亮同形match,退役墓碑;旧分叉形再现入未解释"
  ]
}
```

### KF-DIR-03
```json
{
  "id": "KF-DIR-03",
  "layer": "A",
  "class": "dir",
  "key_type": "hash",
  "key": "aa9973f338",
  "name": "readdir stack buf",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "error[Runtime]: readdir: no DIR source in the interpreter yet (opendir unimplemented)\n"
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "held 缺口",
  "normalize": {
    "equiv_class": "dir-held",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83256,
    "ruling_relay": 83278,
    "closure_relay": 83929,
    "per_entry_ruling": true,
    "per_entry_note": "aa9973f338逐条明裁:DQ1-DQ7 relay83278+83929补号,登记非等价单列不入等价列(KQ5)",
    "files": [
      "DESIGN dir-held3-closure(ocaml-sci-dir-held3-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "dir-held3段",
  "last_seen": "mismatch9逐名归因修复(84320)",
  "gaps": [
    "D1窄守卫已实施(mismatch9 84320):双端响亮同形match,退役墓碑;旧分叉形再现入未解释"
  ]
}
```

### KF-DIR-04
```json
{
  "id": "KF-DIR-04",
  "layer": "C",
  "class": "dir",
  "key_type": "class-rule",
  "key": "dir-d1",
  "name": "DIR D1窄守卫",
  "shapes": {
    "interp": {
      "rc": 1,
      "wait": null,
      "stdout": "",
      "stderr": "响亮"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": ""
    }
  },
  "cause": "held 缺口",
  "normalize": {
    "equiv_class": "dir",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": "D1",
  "ruling": {
    "dispatch_relay": 83256,
    "ruling_relay": 83278,
    "closure_relay": 83929,
    "files": [
      "DESIGN dir-held3-closure(ocaml-sci-dir-held3-design)"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "对应批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T4形锁入表",
  "last_seen": "mismatch9逐名归因修复(84320)",
  "gaps": [
    "D1窄守卫已实施(mismatch9 84320):双端响亮同形match,退役墓碑;旧分叉形再现入未解释"
  ]
}
```

### KF-NBR-02
```json
{
  "id": "KF-NBR-02",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "panic-abort-shape",
  "name": "abort三端形(PQ8)",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": "PANIC: code=134 abort\n"
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": "PANIC: code=134 abort\n"
    },
    "asm": {
      "rc": null,
      "wait": "-6",
      "stdout": "",
      "stderr": "PANIC: code=134 abort\n"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "RESULT-ruili-c-panic-residual-closure-20261223.md",
      "PROBE-ruili-c-pq8-abort-three-end-20261223.md",
      "RESULT-ruili-c-pq8-abort-three-end-20261223.md"
    ],
    "closure_relay": 86547
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "PQ8 abort三端形实施(86547)",
  "gaps": [
    "PQ8已实施(muse86547):abort三端形统一信号死-6+PANIC整行,与KF-ABT-01同批退役不双计;旧陈旧形(emit_c stderr空/无asm形/interp exited134)再现入未解释"
  ]
}
```

### KF-NBR-03
```json
{
  "id": "KF-NBR-03",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "panic-try-op",
  "name": "Try_op非fallible三端形(PQ9)",
  "shapes": {
    "interp": {
      "rc": 3,
      "wait": null,
      "stdout": "",
      "stderr": "非fallible包裹status3返status无文(实测try4/pq9);fallible包裹同3"
    },
    "emit_c": {
      "rc": 3,
      "wait": null,
      "stdout": "",
      "stderr": "非fallible包裹status3返status无文(PQ9实施后实测pq9 probe21形);fallible包裹同3"
    },
    "asm": {
      "rc": 3,
      "wait": null,
      "stdout": "",
      "stderr": "非fallible包裹status3返status无文(实测try4/pq9);fallible包裹同3"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "RESULT-ruili-c-panic-residual-closure-20261223.md",
      "PROBE-ruili-c-tryop-fourth-cluster-20261223.md",
      "RESULT-ruili-c-tryop-fourth-cluster-20261223.md",
      "PROBE-ruili-c-pq9-try-early-return-20261223.md",
      "RESULT-ruili-c-pq9-try-early-return-20261223.md"
    ],
    "closure_relay": 85701
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "pq9实施 probe21形+pin21名(85701)",
  "gaps": [
    "PQ9已实施(muse85701裁决emit_c对齐interp/ASM返status):emit_c Try_op/Try_bare非fallible sa_panic(status)改frame_pop后return status,interp非fallible包裹返plain VInt status消VFallible泄漏(t13算术41->44三端同),probe21形fail-before match15/fork6/静默0->after21/21match静默0,pin try4/pq9 21名锁;旧fork形(emit_c rc131 PANIC code=3)再现入未解释",
    "early_return已启用(muse85701一并定):flattener classify_direct trim后匹配(early_return <arg>仍拒),fallible status1/非fallible plain返1三端同(emit_c return1,interp VInt1,ASM rax=1/rdx=0),probe e1..e8+pin锁;旧死形三端同拒ForbiddenSyntax再现入未解释"
  ]
}
```

### KF-NBR-06
```json
{
  "id": "KF-NBR-06",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "abort-kill-sigabrt",
  "name": "kill自发SIGABRT(ASM proc族)",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": ""
    },
    "asm": {
      "rc": null,
      "wait": "-6",
      "stdout": "before\n",
      "stderr": ""
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 86688,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)",
      "PROBE-ruili-c-nbr8-asm-proc-20261223.md",
      "RESULT-ruili-c-nbr8-asm-proc-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "KF-NBR-08/06 ASM proc族实施(86688)",
  "gaps": [
    "86688同批已实施:ASM kill62/getpid39真syscall,kill(自,SIGABRT)三端-6无文逐字同,kill(自,SIGTERM)-15/kill(自,0)=0/kill(不存在,0)=-1/kill(自,999)=-1 probe同证;旧ASM stub99形再现入未解释"
  ]
}
```

### KF-NBR-07
```json
{
  "id": "KF-NBR-07",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "abort-signal-no-handler",
  "name": "signal()真实现",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "H\nok\n",
      "stderr": ""
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "H\nok\n",
      "stderr": ""
    },
    "asm": {
      "rc": 0,
      "wait": null,
      "stdout": "H\nok\n",
      "stderr": ""
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 86837,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)",
      "PROBE-ruili-c-nbr7-signal-20261223.md",
      "RESULT-ruili-c-nbr7-signal-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "KF-NBR-07 signal实施(86837)",
  "gaps": [
    "86837自选最弱面第二段已实施:interp处置表+宿主Sys装处置/ASM rt_sigaction13真syscall(SA_RESTORER|SA_RESTART,32/33/handler-1显式拒,失败-1+errno槽)/emit_c声明形统一消signal+sa_last_errno编译冲突,abort补glibc步(IGN/自定义handler后仍-6),probe16形before match3/fork13/静默1->after match16静默0,pin6名;旧canned返signum形再现入未解释",
    "残差:interp初始处置全DFL(继承IGN/宿主残留处置不镜像),VFn handler身份eq同但old!=0不成立(fn-ptr模型),非VFn自定义handler投递响亮占位(C端跳地址),sa_signal_pending与signal()处置互覆未探,Windows无signal"
  ]
}
```

### KF-NBR-08
```json
{
  "id": "KF-NBR-08",
  "layer": "B",
  "class": "neighbor",
  "key_type": "class-rule",
  "key": "abort-fork-wait",
  "name": "fork子wait形(ASM proc族)",
  "shapes": {
    "interp": {
      "rc": 0,
      "wait": null,
      "stdout": "before\nok\n",
      "stderr": "PANIC: code=134 abort\n"
    },
    "emit_c": {
      "rc": 0,
      "wait": null,
      "stdout": "before\nok\n",
      "stderr": "PANIC: code=134 abort\n"
    },
    "asm": {
      "rc": 0,
      "wait": null,
      "stdout": "before\nok\n",
      "stderr": "PANIC: code=134 abort\n"
    }
  },
  "cause": "等价形分叉",
  "normalize": {
    "equiv_class": "neighbor",
    "allow_fields": [],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": null,
  "ruling": {
    "dispatch_relay": 83211,
    "ruling_relay": 83243,
    "closure_relay": 86688,
    "files": [
      "DESIGN abort-signal-text(ocaml-sci-abort-design)",
      "PROBE-ruili-c-nbr8-asm-proc-20261223.md",
      "RESULT-ruili-c-nbr8-asm-proc-20261223.md"
    ]
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "实施批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T3入表评估",
  "last_seen": "KF-NBR-08/06 ASM proc族实施(86688)",
  "gaps": [
    "86688自选最弱面已实施:ASM fork57/wait4 61/kill62/getpid39真syscall(失败-errno归一-1+sa_thr_errno_slot,i32截断符号扩展),probe17形before match3/fork14(ASM stub99)->after match17/17静默0,pin5名;旧stub99形再现入未解释",
    "__errno_location ASM仍stub99(其它名不写errno槽,扩之静默陈旧);printf/exit ASM stub99邻面未动"
  ]
}
```

### KF-PAN-02
```json
{
  "id": "KF-PAN-02",
  "layer": "C",
  "class": "second-text",
  "key_type": "class-rule",
  "key": "panic-second-text",
  "name": "panic第二文本(P-B)",
  "shapes": {
    "interp": {
      "rc": null,
      "wait": "panic101",
      "stdout": "",
      "stderr": "规范文前缀+真实细节文"
    },
    "emit_c": {
      "rc": null,
      "wait": "panic101",
      "stdout": "",
      "stderr": "规范文前缀+借码文(定点传文14点未落地)"
    }
  },
  "cause": "待实施消除",
  "normalize": {
    "equiv_class": "second-text",
    "allow_fields": [
      "rc",
      "wait",
      "stderr_text"
    ],
    "short_transfer_scope": null
  },
  "status": "已消除",
  "batch": "P-B",
  "ruling": {
    "dispatch_relay": 83159,
    "ruling_relay": 83211,
    "files": [
      "DESIGN-ruili-c-panic-residual-closure-20261223.md",
      "PROBE-ruili-c-panic-second-text-20261223.md",
      "RESULT-ruili-c-panic-second-text-20261223.md"
    ],
    "closure_relay": 84911
  },
  "pin_lock": null,
  "applicability": "仅检索",
  "review": {
    "shape_change_alarm": "形变即新缺陷冻结待裁",
    "retest": "定向复测",
    "retire": "对应批落地退役墓碑",
    "stale": null,
    "consecutive_red": null
  },
  "first_seen": "segment2 T4形锁入表",
  "last_seen": "panic第二文本P-A实施(84911)",
  "gaps": [
    "P-A定点传文14点已实施(84911自选,PQ2 83211):sa_panic_msg逐字传interp第二文(malloc107/gv extend1215+1216/unicode UTF-8x11),probe17形16match+1登记静默0,pin pan2 16名双端锁;1215 extend点因i63 extend恒1216 quirk双端不可达,字面已改;旧分叉形再现入未解释",
    "借码文4点已闭合(85088第三簇):unicode null对齐interp oracle rc1 expected pointer原文、OOMx2传sa_unicode_normalize: out of memory、yaml throw传yaml: throw without handler,pin panb2锁",
    "邻面heap alloc已闭合(85088第三簇):alloc>1GiB/负数interp/C/ASM统一panic107 allocation size out of range,pin panb2锁;ASM 16MiB arena帽面差登记见KF-ASM-01墓碑gaps"
  ]
}
```

## change_log

```json
{
  "entry_id": "KF-CAP-01..04/KF-TMO-01..13/KF-TLS-01/KF-PAN-01",
  "note": "段一入表entries19(SQ4分支乙,cap例5定位不到入候选),candidates5",
  "ruling_relay": 83785,
  "segment": "segment1",
  "type": "增"
}
```

```json
{
  "entry_id": "-",
  "note": "YQ1-YQ8按荐登记;视图摘要sha256(UQ6);落点SQ2/SQ3定版",
  "ruling_relay": 83785,
  "segment": "segment1",
  "type": "定版"
}
```

```json
{
  "entry_id": "-",
  "note": "VQ4 neighbor登记邻面枚举+schema_version升2(T3前定版,YQ4);VQ5 loud-name/sigpipe key_type=class-rule",
  "ruling_relay": 83664,
  "segment": "segment2",
  "type": "定版"
}
```

```json
{
  "entry_id": "KF-NBR-01..03/KF-LDN-01..02/KF-SIG-01",
  "note": "段二T3 B层入表entries+6(邻面3+响亮名2带batch乙VQ3+SIGPIPE1);abort邻面5缺AQ号入candidates报差(TG1)",
  "ruling_relay": 83843,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-PAN-02/KF-ASM-01",
  "note": "段二T4 C形锁entries+2(P-B/B0-B2批级VQ2);AB1-AB2/D1/D2缺AQ/DQ号入candidates报差;writev乙同记录-1(VQ3);panic101 applicability仅检索定版只验收(VQ6)",
  "ruling_relay": 83843,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-ABT-01",
  "from_key": "d49c0efa46",
  "note": "段二闭合T2转正:candidates移entries,补AQ1-AQ8裁定号+83929补号口径,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "转正"
}
```

```json
{
  "entry_id": "KF-ABT-02",
  "note": "段二闭合C层形锁(AB1/AB2):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-DIR-01",
  "from_key": "0222a233a8",
  "note": "段二闭合T2转正:candidates移entries,补DQ1-DQ7裁定号+83929补号口径,id/key/shapes/status不变",
  "ruling_relay": 83278,
  "segment": "segment2",
  "type": "转正"
}
```

```json
{
  "entry_id": "KF-DIR-02",
  "from_key": "ede20be5ee",
  "note": "段二闭合T2转正:candidates移entries,补DQ1-DQ7裁定号+83929补号口径,id/key/shapes/status不变",
  "ruling_relay": 83278,
  "segment": "segment2",
  "type": "转正"
}
```

```json
{
  "entry_id": "KF-DIR-03",
  "from_key": "aa9973f338",
  "note": "段二闭合T2转正:candidates移entries,补DQ1-DQ7裁定号+83929补号口径,id/key/shapes/status不变;aa997逐条明裁登记非等价(KQ5)",
  "ruling_relay": 83278,
  "segment": "segment2",
  "type": "转正"
}
```

```json
{
  "entry_id": "KF-DIR-04",
  "note": "段二闭合C层形锁(D1窄守卫):缺号候选补DQ1-DQ7裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83278,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-DIR-05",
  "note": "段二闭合C层形锁(D2随166 held):缺号候选补DQ1-DQ7裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83278,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-NBR-04",
  "note": "段二闭合abort邻面(B层登记邻面,仅检索不归一):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-NBR-05",
  "note": "段二闭合abort邻面(B层登记邻面,仅检索不归一):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-NBR-06",
  "note": "段二闭合abort邻面(B层登记邻面,仅检索不归一):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-NBR-07",
  "note": "段二闭合abort邻面(B层登记邻面,仅检索不归一):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-NBR-08",
  "note": "段二闭合abort邻面(B层登记邻面,仅检索不归一):缺号候选补AQ1-AQ8裁定号+83929补号口径入entries,id/key/shapes/status不变",
  "ruling_relay": 83243,
  "segment": "segment2",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-TLS-01/KF-TMO-11..13",
  "note": "VQ7定版:review.stale=2段/consecutive_red=3(flaky边缘3+tls1),NG3缺口去除",
  "ruling_relay": 83929,
  "segment": "segment2",
  "type": "定版"
}
```

```json
{
  "entry_id": "-",
  "note": "段三消费切换定版:XQ1-XQ8按荐83743+83996段三实施派单;U2影子判定先行U3正式切换(XQ2),扩corpus_runner采emit_c端(XQ3),wait双记信号号为准(XQ4),连红=3承VQ7(XQ5),形锁/邻面分列子列held并非等价+held(XQ6),回退开关保留至P-K6对账(XQ8);条数Δ0 entries39/candidates1/tombstones0,cap例5留候选",
  "ruling_relay": 83996,
  "segment": "segment3",
  "type": "定版"
}
```

```json
{
  "entry_id": "N-D6",
  "note": "PQ10 stderr面纳入:D6期望由未纳入期V-NONORM转为纳入后按条内stderr白名单判定(落白名单归一/超白名单V-NONORM+V-FREEZE),双面预注册;裁定锚83996段三实施+83743 XQ1按荐(NQ4);P-B形锁KF-PAN-02仍待实施批未退役",
  "ruling_relay": 83996,
  "segment": "segment3",
  "type": "期望放宽"
}
```

```json
{
  "entry_id": "KF-ABT-01/KF-CAP-01..04/KF-DIR-01..03/KF-TMO-06..08",
  "note": "法一登记形实测文化:P-K6实测(471b0fe证据)11例抽象登记文回填实测全文(abort文/截余界短传输/cap文形/响亮),server三例emit_c stderr为时序相关重复文全文不可登记,按既有C3-3前缀形登记实测确定性前缀+stderr_prefix;不改期望不放宽判定,形变仍冻结",
  "ruling_relay": 84169,
  "segment": "pk6-reconcile",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-TMO-04/KF-TMO-05/KF-TMO-10",
  "note": "法二单端timeout补登记:P-K6实测interp单端timeout/emit_c正常返回(rc0/0/8)修订既有条目登记形(同hash主键唯一不另增条,条数不变);旧双端timeout形再现按形变冻结未解释,不双形放行",
  "ruling_relay": 84169,
  "segment": "pk6-reconcile",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-CAP-05",
  "from_key": "9d8c7d5e5b",
  "note": "法三候选转正:candidates1->0 entries39->40,登记形同步回填P-K6实测全文(interp stdout原文/emit_c stderr含尾换行),去ruling_gap与G1出处缺口(语料副本出处仍未定位,转正依据84169裁定+P-K6实测形逐字合)",
  "ruling_relay": 84169,
  "segment": "pk6-reconcile",
  "type": "转正"
}
```

```json
{
  "entry_id": "known-fork-registry(回退开关)",
  "note": "回退开关移除(YQ7双签):对账证据四法头7781702未解释15->0+muse确认84256;tools/corpus_runner.py删--known-fork-mode off/shadow分支、tools/known_fork_consumer.py删mode=off/shadow判定路径,正式判定为唯一路径(适用面interp+emit_c双端形齐备且双端分叉或任一端timeout才判定,无双端形/match例不判定不入计数,原status双记保留);entries/candidates/tombstones条数与条目区不变40/0/0",
  "ruling_relay": 84256,
  "segment": "switch-removal",
  "type": "定版"
}
```

```json
{
  "entry_id": "KF-ABT-01/KF-ABT-02",
  "note": "AB1实施(muse84320派单,AQ裁定83243):emit_c abort先写PANIC整行再真abort,登记形emit_c stderr空->PANIC: code=134 abort\\n实测全文;exit形134/-6登记等价不变,AB2 ASM仍待实施批",
  "ruling_relay": 84320,
  "segment": "mismatch9",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-DIR-01/KF-DIR-02/KF-DIR-03/KF-DIR-04",
  "note": "D1窄守卫实施(muse84320派单,DQ裁定83278):closedir/readdir可证非DIR形(readdir NULL+registry inbound缓冲)emit_c响亮同文rc1,语料三例转match;DIR-01..03与D1形锁DIR-04退役墓碑entries40->36/tombstones0->4,D2随166(KF-DIR-05)不变;旧分叉形再现按墓碑入未解释",
  "ruling_relay": 84320,
  "segment": "mismatch9",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-ABT-02",
  "note": "AB2实施(muse84518派单,AQ裁定83243):ASM abort去stub99+sa_std_process_abort补PANIC整行,双名stderr逐字同后SIGABRT信号死(-6);AB1/AB2批落地KF-ABT-02退役墓碑entries36->35/tombstones4->5,KF-ABT-01 exit形134/-6登记等价留存gaps更新",
  "ruling_relay": 84518,
  "segment": "ab2-capb",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-CAP-01..05",
  "note": "cap5路线B B5五名同翻(muse84756裁定,推翻路线A登记等价):interp send/sendto/write/read/recv超界改Runtime_error cap文rc1与emit_c逐字同,probe43形双端全match静默0;KF-CAP-01..05退役墓碑entries35->30/tombstones5->10,旧分叉形再现入未解释",
  "ruling_relay": 84756,
  "segment": "cap5-route-b",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-TMO-14",
  "note": "478全扫第一跑9167d8f1f9 interp单端timeout/C端rc0未解释,单例复跑rc0第二跑match,muse84911裁决登记flaky边缘;entries30->31/tombstones10不变,flaky边缘3->4;证据412MB jsonl改.gz入仓(推送write timeout根源)",
  "ruling_relay": 84911,
  "segment": "corpus478-flaky",
  "type": "增"
}
```

```json
{
  "entry_id": "KF-PAN-02",
  "note": "panic第二文本P-A定点传文14点实施(muse84911自选派单,PQ2裁定83211):sa_panic_msg逐字第二文,probe16match+1登记静默0,pin pan2 16名;KF-PAN-02退役墓碑entries31->30/tombstones10->11,借码文4点+heap alloc邻面待裁留gaps,KF-ASM-01 gaps rc修正(B0三码现形已等)",
  "ruling_relay": 84911,
  "segment": "panic-second-text",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-ASM-01",
  "note": "panic ASM动态文B1实施(muse84911自选第二簇,PQ4/PQ6裁定83211):.Lsa_panic_dyn条件发射helper三端逐字节等,probe27match静默0,pin panb1 20名;KF-ASM-01不退役,残差收窄为B2固定码文,batch批号B0/B1/B2不变(B1已落地/B2剩余见gaps),entries30/0/11不变,change_log30->31",
  "ruling_relay": 84911,
  "segment": "panic-asm-b1",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-ASM-01",
  "note": "panic第三簇实施(muse84911续派+85088裁决):ASM B2固定码文+extend i63 quirk镜像、heap alloc[0,1GiB]外三端panic107、借码4点exact oracle文,probe20match+2登记形静默0,pin panb2 23名;KF-ASM-01退役墓碑entries30->29/tombstones11->12,change_log31->32,KF-PAN-02墓碑借码/heap gaps闭合更新",
  "ruling_relay": 85088,
  "segment": "panic-third-cluster",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-NBR-03",
  "note": "第四簇KF-NBR-03现形锁(muse84911自选+85088续下一簇,PQ9先探针锁现形):12形三端probe match5/fork5/拒2静默0,fork仅非fallible包裹status<>0(interp/ASM rc=status无文,emit_c sa_panic(status)),pin try4 12名suite1513/0;shapes实测化,gaps更新现形已锁+early_return死形登记,entries29/0/12不变,change_log32->33",
  "ruling_relay": 85088,
  "segment": "tryop-fourth-cluster",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-TMO-06/KF-TMO-07/KF-TMO-08/KF-TMO-14",
  "note": "第五簇TMO G2/例名纯证据(muse84911自选+85088续下一簇,第四簇RESULT§4第5项):server三例源码差异逐名定位(06纯auth serve_pw/pk、07 auth+channel serve x2、08单程无supported)+同名第四例d5811000a8 match_stub守门实证+TMO-14例名定位(idx28 name=? cmpxchg原例pin tmo5三端rc0);三例判定归一-登记等价/timeout静默0,ASM native rc235 PANIC107观测登记shapes外不翻;entries29/0/12不变,change_log33->34",
  "ruling_relay": 85088,
  "segment": "tmo-fifth-cluster",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-03",
  "note": "PQ9实施(muse85701裁决emit_c对齐interp/ASM返status,early_return一并定):emit_c非fallible Try返status+early_return返1,interp plain值消泄漏,ASM rax1/rdx0,flattener trim启用early_return(arg仍拒);probe21形fail-before match15/fork6/静默0->after21/21match静默0,pin21名;KF-NBR-03退役墓碑entries29->28/tombstones12->13,change_log34->35,旧fork/死形再现入未解释",
  "ruling_relay": 85701,
  "segment": "pq9-try-early-return",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-NBR-01/KF-ASM-01",
  "note": "PQ7 heap帽评估先行(muse85892):probe21形match9/fork12精修静默3形4端(1217/负数邻面),pin pq7 10名,lib零改;KF-NBR-01 gaps细化+KF-ASM-01墓碑gaps追加,entries/candidates/tombstones 28/0/13不变,change_log35->36;扩容/1217补文推荐待muse裁,TLS FQ/SQ5排后,PQ8维持登记",
  "ruling_relay": 85892,
  "segment": "pq7-heap-cap-assessment",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-TLS-01",
  "note": "TLS FQ按序收口(muse83467 FQ1-FQ6按荐A到B到C+85892 TLS FQ按序):C ASM ALPN/SNI提前栈拷贝消negotiated_json alpn垃圾静默/bl72 flaky根因,probe mtls json alpn=h2 6/6 exact;B driver就绪轮询/等Verification与回显/四分类/chk_cnt分段码,A登记名F-conn retry-once双计数;G5 emit_c weak-stub观测pin新增1名(suite两跑rc124裸连接python缩进根因修正后绿);suite1533+1=1534/0 rc0 mtls首跑绿无flaky行,静默0;entries/candidates/tombstones 28/0/13不变,change_log36->37,SNI>768借缓冲面登记gaps",
  "ruling_relay": 85892,
  "segment": "tls-fq-closure",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01/KF-ASM-01",
  "note": "PQ7 heap帽实施(muse86022裁1217文案growvec out of memory/neg-max panic1216/扩帽1GiB+16MiB):三端OOM守卫+neg/i63 panic1216+heap_cap1090519040常量化40处,probe29形before match9/fork20->after match25/fork4静默0,pin pq7 10->17名;entries/candidates/tombstones 28/0/13不变,change_log37->38;累积超帽fork107/NORESERVE fork/RLIMIT_AS代价登记gaps,动态扩容后续,SQ5/PQ8未动",
  "ruling_relay": 86022,
  "segment": "pq7-heap-cap-impl",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-PAN-01",
  "note": "SQ5类级覆盖(muse85892裁SQ5类级覆盖;83211等价类覆盖核对):KF-PAN-01 applicability仅检索->类级+ruling.class_level_coverage=true/class_level_ruling_relay85892,shapes占位文改真实形rc229/PANIC code101规范前缀+interp block后缀形正则,lookup类级查形门修class-shape盲吞+consumer hash真实形自动类识别,probe17形before正形5全V-NONORM/N11盲吞归一->after正形5归一负形12不归一静默0;entries/candidates/tombstones 28/0/13不变,change_log38->39,PQ8维持登记",
  "ruling_relay": 85892,
  "segment": "sq5-class-level",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-ABT-01/KF-NBR-02",
  "note": "PQ8 abort三端形(muse86547派入段统一,取代83243 exit形登记等价留存):interp两名Abort_exn整行+flush+SIGABRT死,emit_c proc名整行后真abort(旧sa_panic134 exited异形一并修),ASM不动;probe17形before match4/fork13->after match15/fork2(ASM fork stub99邻面)静默0,pin4名;KF-ABT-01/KF-NBR-02退役墓碑entries/candidates/tombstones 28/0/13->26/0/15,change_log39->40,KF-NBR-08 gaps记fork子st=6",
  "ruling_relay": 86547,
  "segment": "pq8-abort-three-end",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-NBR-08/KF-NBR-06",
  "note": "自选最弱面(muse86688):ASM fork/waitpid/kill/getpid stub99改真syscall57/61/62/39(失败-errno归一-1+errno槽,i32截断符号扩展,用户自定同名不覆盖),probe17形before match3/fork14->after match17静默0,pin5名;KF-NBR-08/KF-NBR-06退役墓碑entries/candidates/tombstones 26/0/15->24/0/17,change_log40->41;signal canned静默面无裁定不硬翻留残差,__errno_location/printf/exit ASM stub99邻面未动",
  "ruling_relay": 86688,
  "segment": "nbr8-asm-proc",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-NBR-07",
  "note": "自选最弱面第二段(muse86837):signal() interp/ASM canned返signum不装处置改真实现(interp处置表+宿主装处置,ASM rt_sigaction13,旧值身份/无效-1+errno22/IGN/自定义handler投递/abort glibc步,emit_c signal+sa_last_errno声明冲突修),probe16形before match3/fork13/静默1->after match16静默0,pin6名;KF-NBR-07退役墓碑entries/candidates/tombstones 24/0/17->23/0/18,change_log41->42",
  "ruling_relay": 86837,
  "segment": "nbr7-signal",
  "type": "退役"
}
```

```json
{
  "entry_id": "KF-TLS-01",
  "note": "自选最弱面第三段(muse87028):KF-TLS-01 gaps核正(SNI不存储/negotiated无sni字段,旧SNI>768描述不成立),删ASM hello拷贝改指针(帧768区被mtls client flight溢出SIGSEGV)+peer serial_hex索引去inc(签名OID静默错值),probe11形before match4/fork7/静默3->after match8/fork3/静默0,pin5名suite1560/0;entries/candidates/tombstones 23/0/18不变(不退役,flaky登记面仍在stale2/连红3不动),change_log42->43;残差RSA>2048客户端CV验签ASM响亮拒登记",
  "ruling_relay": 87028,
  "segment": "tls01-hello-copy-serial",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四段(muse87279):KF-NBR-01 gaps malloc负守卫真修复,ASM malloc/realloc/sa_mem_realloc加i63归一负守卫panic107/1704 exact镜像interp/emit_c(旧ASM回绕返nz静默类,shapes旧记返null核正),probe15形before match4/fork11/静默1->after match13/fork2/静默0,pin nbr1neg 7名suite1567/0;entries/candidates/tombstones 23/0/18不变(邻面其余点unicode len帽/null-OOB/累积帽仍在,不退役),change_log43->44;残差超帽正数interp Fatal OOM/ASM realloc exit40登记待裁",
  "ruling_relay": 87279,
  "segment": "nbr1-malloc-neg",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五段(muse87387):KF-NBR-01 gaps unicode len帽真修复,ASM sa_unicode_normalize去200000硬帽改heap_cap预界+scratch80->32(最坏展开6cp/字节证明),len<=0返0前置镜像interp/emit_c,out_cap有符号比修cap负误写静默,probe17形before match4/fork13/静默1->after match16/fork1/静默0,pin uni1 8名suite1575/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log44->45;残差40M arena超帽ASM panic1402 OOM登记",
  "ruling_relay": 87387,
  "segment": "uni1-len-cap",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六段(muse87527):KF-NBR-01 gaps peer compare helpers(hexdec/esc_html/b64dec/mfind_u8/mfind_u32)负len/cnt与null守卫真修复,ASM无符号循环越界静默/SIGSEGV改有符号守卫镜像interp/emit_c,interp b64dec null in返0,sa_b64dec单独声明.Lb64_val发射漏项补,probe25形before match10/fork15/静默10->after match24/fork1/段内静默0,pin mf1 10名suite1585/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log45->46;残差len极大/i63形ASM越界登记待裁",
  "ruling_relay": 87527,
  "segment": "mf1-peer-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七段(muse87691):KF-NBR-01 gaps mem_copy簇(sa_mem_copy/sa_mem_copy_nonoverlapping/sa_mem_set)负count与null守卫真修复,ASM无符号rep movsb/stosb越界与null解引用改有符号守卫镜像interp/emit_c,重叠dst>src改memmove后向修静默涂抹,interp null src no-op,sa_mem_set补interp/emit_c镜像(旧仅ASM有名),probe19形before match5/fork14/静默1->after match18/fork1/段内静默0,pin mc1 10名suite1595/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log46->47;残差count极大/i63形ASM越界登记待裁",
  "ruling_relay": 87691,
  "segment": "mc1-mem-copy-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第八段(muse87825):KF-NBR-01 gaps sa_str簇十名(is_ascii/eq_ignore_ascii_case/utf8_validate/utf8_char_count/utf8_char_at/utf8_char_at_byte/utf8_lossy_next/utf8_char_range_at/trim_ascii_start_index/trim_ascii_end_len)负len与null守卫真修复,ASM无符号循环越界静默错值与null解引用SIGSEGV改有符号空串/bad守卫镜像interp/emit_c,eq双负不等长归一相等,probe34形before match12/fork22/静默11->after match33/fork1/段内静默0,pin st1 10名suite1605/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log47->48;残差len极大/i63形ASM越界登记待裁",
  "ruling_relay": 87825,
  "segment": "st1-str-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第九段(muse87921):KF-NBR-01 gaps sa_string检索簇九名(index_of/index_of_fold/index_rel/last_index_of/last_byte/index_byte/starts_with/ends_with/code_point_at)负len/from与null守卫真修复,ASM无符号比较越界静默错值与null解引用SIGSEGV改负len归一空串/bad守卫镜像interp/emit_c,from有符号语义与code_point全宽-1,probe52形before match15/fork37/静默25->after match51/fork1/段内静默0,pin sg1 10名suite1615/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log48->49;残差len/from极大/i63形ASM钳位登记待裁",
  "ruling_relay": 87921,
  "segment": "sg1-string-search-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十段(muse88086):KF-NBR-01 gaps sa_string产出型簇十名(concat/from_bytes/from_char_code/from_code_point/to_lower_ascii/to_upper_ascii/repeat/pad_start/pad_end/replace)负len/null/count/target/code守卫真修复,ASM负len/null SIGSEGV与pad plen负/replace nlen负/fcp edi截断静默错值改负len归一空串/0句柄镜像interp/emit_c,probe56形before match16/fork40/静默6->after match55/fork1/段内静默0,pin sp1 10名suite1625/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log49->50;残差len极大/i63形ASM alloc超帽返0登记待裁",
  "ruling_relay": 88086,
  "segment": "sp1-string-producing-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十一段(muse88144):KF-NBR-01 gaps crypto hash/hmac簇十名(sa_md5/sa_sha1/sa_sha256/sa_sha384/sa_sha512/sa_hmac_sha1/sa_hmac_sha256/sa_hmac_sha512/sa_hmac_sha1_hex/sa_hmac_sha256_hex)负len/null/cap守卫真修复,ASM负len SIGSEGV与null负返1/hex cap负放行静默错值改负len归一空串/cap有符号trunc镜像interp/emit_c,probe47形before match22/fork25/静默10->after match46/fork1/段内静默0,pin hw1 10名suite1635/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log50->51;残差len极大/i63形三端三形登记待裁",
  "ruling_relay": 88144,
  "segment": "hw1-crypto-hash-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十二段(muse88205):KF-NBR-01 gaps crypto余簇九名(sa_pbkdf2_hmac_sha256/sa_hkdf_sha256/sa_crypto_random_bytes/sa_crypto_timing_safe_equal/sa_pem_decode/sa_base64url_encode/sa_base64url_decode/sa_aes_gcm_encrypt/sa_aes_gcm_decrypt)负len/null/cap守卫真修复,ASM负len timeout/SIGSEGV与null负返1/pem slot预写cap负放行/base64url负len写slot/aes cap负放行klen负null slot不动decrypt tag不符写明文静默错值改负len归一空串/有符号判/临时缓冲验tag镜像interp/emit_c,probe62形before match35/fork27/静默18->after match61/fork1/段内静默0,pin cr1 10名suite1645/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log51->52;残差len极大/i63形三端三形登记待裁",
  "ruling_relay": 88205,
  "segment": "cr1-crypto-rest-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十三段(muse88313):KF-NBR-01 gaps DER/x509十二名(sa_x509_spki/subject/subject_cn/public_key/validity/ecdsa_signature_der_to_raw/raw_to_der/rsa_jwk_to_spki/rsa_spki_to_jwk/ecdsa_p256_public_key_from_spki/ed25519_public_key_from_spki/ed25519_seed_from_pkcs8)cap守卫真修复,ASM cap负无符号放行写out返0静默错值改三处ja->jg有符号判镜像interp/emit_c,probe78形before match69/fork9/静默9->after match78/fork0/段内静默0,pin x1 10名suite1655/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log52->53;残差bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88313,
  "segment": "x1-der-cap-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十四段(muse88421):KF-NBR-01 gaps net地址八名(sa_net_ipv4/ipv6/socket_addr_v4/socket_addr_v6 parse+format ascii)守卫真修复,ASM parse四入口加tlen有符号守卫<0或>1073741824返0镜像emit_c DATA_MAX/负len归一,旧v4/s4负len与v4 len2^62静默返1写out/s4与s6 len2^62 SIGSEGV,probe60形before match55/fork5/静默3->after match60/fork0/段内静默0,pin na1 10名suite1665/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log53->54;残差bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88421,
  "segment": "na1-net-addr-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十五段(muse88536):KF-NBR-01 gaps sa_fmt十名(i64/u64/bool/bytes产出+六into)守卫真修复,ASM base归一16hex/8octal补码其余十进制镜像interp/emit_c,into六名null out/slot守卫+interp null slot no-op+bytes产出len<=0空+f64 prec负abs,旧任意base与负hex/octal符号幅值静默错值10形/base1栈砸/null解引用SIGSEGV,probe57形before match29/fork28/静默10->after match55/fork2/段内静默0,pin fm1 10名suite1675/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log54->55;残差bytes null正len方向未锁与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88536,
  "segment": "fm1-fmt-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十六段(muse88607):KF-NBR-01 gaps sa_global六名(u64 add/set/set_once/get+bytes set/get)守卫真修复,负len归一空/null正len返1(interp镜像emit_c)/null slot响亮同文/u64 key拷贝/bytes cap有符号null buf跳拷贝,旧负klen与key指针静默错值/null存入与解引用SIGSEGV,probe59形before match20/fork39/静默14->after match57/fork2/段内静默0,pin gl1 10名suite1685/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log55->56;残差klen/cap i63截断形与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88607,
  "segment": "gl1-global-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十七段(muse88672):KF-NBR-01 gaps sa_bytes_buffer七名(new/append/append_byte/data/len/clear/free)守卫真修复,ASM表化4096槽unknown/dead返2/负len归一空null正len与超DATA_MAX返1/增长分配memmove方向,interp data自有块同步mutate,旧unknown SIGSEGV/free no-op与cap65528静默错值,probe58形before match29/fork29/静默19->after match56/fork2/段内静默0,pin bb1 10名suite1695/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log56->57;残差len i63截断形与ASM活表4096帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88672,
  "segment": "bb1-bytes-buffer-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十八段(muse88739):KF-NBR-01 gaps sa_env七名(get/has/set_var/remove_var/buffer_data/buffer_len/buffer_free)守卫真修复,ASM坏key has1/get0/set-remove1/null正len与超DATA_MAX守卫/value负归一空/buffer句柄校验/表32扩4096槽,interp镜像emit_c env_in,旧has坏key返3与buffer_data h+16静默错值,probe64形before match37/fork27/静默11->after match63/fork1/段内静默0,pin env1 10名suite1705/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log57->58;残差ASM override活表4096帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88739,
  "segment": "env1-env-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第十九段(muse88842):KF-NBR-01 gaps sa_idmap/sa_idset十七名守卫真修复,ASM共享句柄计数base100000/colls16扩4096/entries1024扩16384/set切片守卫+heap value替代64K arena无界写/get cap有符号+null out跳拷贝/null槽响亮,interp set守卫镜像emit_c st_in,emit_c null槽跳过改响亮,旧句柄自1与表帽与cap负静默错值,probe64形before match39/fork25/静默10->after match62/fork2/段内静默0,pin id1 10名suite1715/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log58->59;残差i63句柄/vlen截断形与ASM活表帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 88842,
  "segment": "id1-idmap-idset-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十段(muse89059):KF-NBR-01 gaps sa_growvec九名守卫真修复,elem1 new i63误杀修/null gv响亮bad pointer/free头毒化rsv=-1后panic105/push写界panic1215,旧elem1误杀与null/free后SIGSEGV或静默读旧头与push越界静默写,probe64形before match31/fork33/静默3->after match63/fork1/段内静默0,pin gv1 10名suite1725/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log59->60;残差超帽new elem2^40 max1形(p64)及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89059,
  "segment": "gv1-growvec-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十一段(muse89183):KF-NBR-01 gaps sa_chan八名守卫真修复,ASM 64槽别名/64环覆盖改4096 entry真表+65536消息池/句柄基100000,emit_c null响亮+make清自创队列,旧句柄精确值/别名覆盖/unknown自创/select count静默错值与null SIGSEGV/静默跳过,probe67形before match33/fork33/静默20->after match67/fork0/段内静默0,pin ch1 10名suite1735/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log60->61;连带修rsa_jwk负len守卫;残差ASM活表/消息池帽与跨族句柄计数及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89183,
  "segment": "ch1-chan-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十二段(muse89311):KF-NBR-01 gaps sa_sync十六名守卫真修复,ASM 64槽别名改4096 entry真表(kind mask)/句柄基100000,emit_c null响亮+new清自创状态,旧句柄精确值/别名覆盖/unknown返3/null静默错值与SIGSEGV,probe64形before match19/fork45/静默36->after match64/fork0/段内静默0,pin sy1 10名suite1745/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log61->62;残差ASM活表帽与跨族句柄计数及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89311,
  "segment": "sy1-sync-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十三段(muse89426):KF-NBR-01 gaps sa_modstate四名守卫真修复,ASM 64条表扩4096条,旧第65 distinct key set返5静默丢弃错值,probe58形before match26/fork32/静默32->after match57/fork1(4097帽残差)/段内静默0,pin ms1 10名suite1755/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log62->63;残差ASM活表4096帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89426,
  "segment": "ms1-modstate-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十四段(muse89550):KF-NBR-01 gaps buffer句柄十名守卫真修复,ASM fmt/io/time三trio+write_to统一描述符校验free毒化跨族共享,probe75形before match38/fork37/静默20->after match74/fork1(wh3残差)/段内静默0,pin bf1 10名suite1765/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log63->64;残差write_to wh3及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89550,
  "segment": "bf1-buffer-handle-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十五段(muse89639):KF-NBR-01 gaps sa_io十名守卫真修复,ASM read syscall45->0/write_all与read_exact坏码6->2/h1 fd映射/read_line界修正,三端i63+null响亮+超帽守卫,probe83形before match43/fork40/静默29->after match81/fork2(panic101明细残差)/段内静默0,pin io1 10名suite1775/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log64->65;残差panic101明细/read_line 16MiB界及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89639,
  "segment": "io1-io-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十六段(muse89755):KF-NBR-01 gaps sa_deno atob/btoa守卫真修复,ASM len i63归一/负len空句柄/null响亮/超帽panic101/atob宽容pad,emit_c null响亮先于超帽,probe52形before match33/fork19/静默9->after match50/fork2(panic101明细残差)/段内静默0,pin dn1 10名suite1785/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log65->66;残差panic101明细及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89755,
  "segment": "dn1-deno-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十七段(muse89858):KF-NBR-01 gaps sa_regex全22名守卫真修复,ASM len/idx i63归一/负len空/超DATA_MAX返0/free毒化magic/split limit有符号,emit_c len/idx i63归一,probe86形before match64/fork22/静默20->after match86/fork0/段内静默0,pin rx1 10名suite1795/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log66->67;残差live句柄bit63/replace buffer cap及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89858,
  "segment": "rx1-regex-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十八段(muse89951):KF-NBR-01 gaps sa_toml全29名守卫真修复,ASM plen/vlen i63归一钳0超DATA_MAX返1 parse len i63负err超帽返0,emit_c len/plen/vlen i63归一 snapshot超帽哨兵返1,probe93形before match72/fork21/静默8->after match93/fork0/段内静默0,pin to1 10名suite1805/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log67->68;残差live句柄bit63/sub-cap over-read及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 89951,
  "segment": "to1-toml-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第二十九段(muse90036):KF-NBR-01 gaps sa_yaml全31名守卫真修复,ASM len/plen/vlen/index i63归一负返1/err超DATA_MAX返1/0 doc判定先于plen free(0)不命中空槽 stringify浮点r10修,emit_c len/plen/vlen/index i63归一 snapshot超帽哨兵返1 parse超帽返0err空,probe127形before match85/fork42/静默24->after match127/fork0/段内静默0,pin ya1 10名suite1815/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log68->69;残差live句柄bit63/sub-cap over-read/ASM活表64 doc帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90036,
  "segment": "ya1-yaml-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十段(muse90161):KF-NBR-01 gaps sa_json核心33名守卫真修复,ASM len/klen/vlen/index i63归一负klen/vlen空key/value klen0/超DATA_MAX/null正len返家族码 unwrap/free/buffer堆区守卫,emit_c核心入口i63归一,interp get_bool/i64/f64空key未捕获Not_found修返3,probe140形before match91/fork49/静默24->after match140/fork0/段内静默0,pin js1 10名suite1825/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log69->70;残差writer/scanner/stream子簇/live句柄bit63/sub-cap over-read及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90161,
  "segment": "js1-json-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十一段(muse90250):KF-NBR-01 gaps sa_json writer/scanner/stream 31名守卫真修复,ASM ws/klen/vlen/len i63归一负空串超DATA_MAX/null正len返1 unwrap/finish/free堆区守卫 field预验node/f64与rollback恢复pending/count stream/scanner free毒化magic,emit_c ws/klen/dlen/len i63归一,probe111形before match68/fork43/静默16->after match111/fork0/段内静默0,pin jw1 10名suite1835/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log70->71;残差live句柄bit63/sub-cap over-read/ASM scanner feed累积帽/writer depth帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90250,
  "segment": "jw1-json-writer-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十二段(muse90380):KF-NBR-01 gaps sa_cookie值层29名守卫真修复,ASM parse/new/domain_match/path_match/pair_count/pair_at len i63归一负钳空超DATA_MAX返家族码 set_flag on全宽判,emit_c ck_bytes i63归一 parse超帽err文归invalid,probe89形before match62/fork27/静默21->after match89/fork0/段内静默0,pin ck1 10名suite1845/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log71->72;残差jar14名子簇/live句柄bit63/sub-cap over-read及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90380,
  "segment": "ck1-cookie-value-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十三段(muse90469):KF-NBR-01 gaps sa_std_multipart全18名守卫真修复,ASM parse/header/add len i63归一负钳空超DATA_MAX panic101 null正len响亮expected pointer out/olen槽null响亮store write_out cap i63+null out跳过 idx i63 count/free/builder零句柄拒 buffer描述符校验+free毒化,emit_c input_len/cap/idx i63归一 dup null响亮 槽null响亮,probe101形before match40/fork61/静默15->after match95/fork6/段内静默0(fork6仅panic101明细文),pin mp1 10名suite1855/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log72->73;残差live句柄bit63/sub-cap over-read/panic101明细文及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90469,
  "segment": "mp1-multipart-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十四段(muse90667):KF-NBR-01 gaps sa_std_compress全6名守卫真修复,ASM fmt/len i63归一 data先于fmt校验 null正len响亮expected pointer 超DATA_MAX panic101 out槽null响亮store gzip n>=18/FEXTRA/名注界检 zlib n>=2 块载荷界检 buffer描述符校验+free毒化,emit_c fmt/len i63归一 data先行 槽响亮,probe101形before match56/fork45/静默11->after match96/fork5/段内静默0(fork5仅panic101明细文),pin cp1 10名suite1865/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log73->74;残差live句柄bit63/sub-cap over-read/panic101明细文及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90667,
  "segment": "cp1-compress-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十五段(muse90790):KF-NBR-01 gaps sa_std_url_parse单名12参守卫真修复,ASM ulen i63归一非正/超DATA_MAX返1 dest与输入重叠时heap快照输入,probe99形before match90/fork9/静默9->after match99/fork0/段内静默0,pin ur1 10名suite1875/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log74->75;残差sub-cap over-read/wild指针/heap累积帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90790,
  "segment": "ur1-url-parse-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十六段(muse90878):KF-NBR-01 gaps sa_std_ws帧面5名守卫真修复,emit_c accept_key/frame_build真实现(原弱stub)ASM parse fin/op槽交换修复,probe108形before match25/fork83/静默75->after match108/fork0/段内静默0,pin ws1 10名suite1885/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log75->76;残差sub-cap over-read/wild指针/heap累积帽及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 90878,
  "segment": "ws1-ws-frame-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十七段(muse91054):KF-NBR-01 gaps sa_std_net纯助手9名守卫真修复,digest三名len/cap i63+null olen响亮,error_code code i63(原ASM edi截i32),name cap负返9(interp崩修),probe119形before match71/fork48/静默31->after match119/fork0/段内静默0,pin ne1 10名suite1895/0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log76->77;残差sub-cap over-read/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91054,
  "segment": "ne1-net-pure-helper-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十八段(muse91272):KF-NBR-01 gaps sa_time全23名守卫真修复,parse_iso len i63归一+超DATA_MAX三端panic101,utc_now byte23不写,probe108形before match100/fork8/静默4->after match106/fork2仅panic101明细文/段内静默0,pin ti1 10名suite1905/0分段定版(full四跑超时尾部FAIL0);entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log77->78;残差sub-cap over-read/wild指针及panic101明细文及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91272,
  "segment": "ti1-time-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第三十九段(muse91448):KF-NBR-01 gaps sa_std_tui全15名守卫真修复,ASM句柄i63归一/write代理cp跳过/CSI参数严判/poll timeout全宽钳位,emit_c参数int64防溢,probe129形before match115/fork14/静默14->after match129/fork0/段内静默0,pin tu1 10名suite1915/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log78->79;残差wild指针/活终端面及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91448,
  "segment": "tu1-tui-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十段(muse91544):KF-NBR-01 gaps sa_term全7名守卫真修复,ASM epoll改纯表+poll镜像interp/emit_c select,句柄/flags/op/events/max/timeout i63归一,ctl原始target身份,epoll句柄非fd,零句柄不命中空槽,64槽/条目帽,probe133形before match101/fork32/静默32->after match133/fork0/段内静默0,pin te1 10名suite1925/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log79->80;残差emit_c residual6 sentinel/live fs句柄/多ready序/活tty面及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91544,
  "segment": "te1-term-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十一段(muse91659):KF-NBR-01 gaps sa_pty全10名守卫真修复,ASM句柄/len/cap i63归一/entry返1/NUL子进程127/read cap钳65536/write超DATA_MAX返6,ASM/emit_c winsize rows>=32768返6/kill负sig OCaml编码映射/try_wait信号子集128,emit_c entry返1,probe140形before match106/fork34/静默34->after match140/fork0/段内静默0,pin pt1 10名suite1935/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log80->81;残差spawn帽/write panic101明细/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91659,
  "segment": "pt1-pty-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十二段(muse91743):KF-NBR-01 gaps sa_thread/sa_thr全13名守卫真修复,thr null静态替身/null out槽响亮/supported-22符号扩展/local_slot4096槽/ASM raw_join i63 unknown返2 live真等待报result,probe77形before match48/fork29/静默10->after match77/fork0/段内静默0,pin th1 10名suite1945/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log81->82;残差mutex自重锁/cond_wait真等待语义/current_id tid与wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91743,
  "segment": "th1-thread-thr-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十三段(muse91839):KF-NBR-01 gaps sa_task全13名守卫真修复,ASM 4096条真表+i63句柄/interest+null out槽响亮,emit_c null out响亮,probe88形before match73/fork15/静默7->after match88/fork0/段内静默0,pin ta1 10名suite1955/0分段定版(A段时序边缘三跑定版1516/0);entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log82->83;残差ASM4096条帽/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91839,
  "segment": "ta1-task-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十四段(muse91936):KF-NBR-01 gaps sa_fs_metadata全40名守卫真修复,ASM4096条句柄表+i63句柄/plen+free失效+null/NUL path守卫,std变体同表,probe61形before match25/fork36/静默12->after match61/fork0/段内静默0,pin md1 10名suite1965/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log83->84;残差ASM4096条帽/句柄编号交错/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 91936,
  "segment": "md1-fs-metadata-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十五段(muse92003):KF-NBR-01 gaps sa_fs_dir全16名守卫真修复,ASM4096条句柄表+i63句柄/plen/maxe/idx+free失效+null/NUL path守卫+dir_buffer validator+null out响亮,std变体同表,emit_c bulk cap全宽/null out响亮,interp bulk截断负不崩,probe106形before match37/fork69/静默28->after match106/fork0/段内静默0,pin dr1 10名suite1975/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log84->85;残差ASM4096条帽/句柄编号交错/json句柄值形/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92003,
  "segment": "dr1-fs-dir-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十六段(muse92079):KF-NBR-01 gaps sa_fs整文件全9名守卫真修复,ASM路径守卫+maxb/blen i63+data开前校验+read_buffer validator/free毒化+b64 pad修正+null out响亮,std变体同守卫,emit_c null out响亮/超DATA_MAX开前返6/write_b64判定序,probe104形before match43/fork61/静默33->after match104/fork0/段内静默0,pin rf1 10名suite1985/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log85->86;残差ASM read_all 16MiB alloc帽/句柄值形/空buffer_data/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92079,
  "segment": "rf1-fs-wholefile-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十七段(muse92142):KF-NBR-01 gaps sa_fs路径变更全18名守卫真修复,ASM全名路径守卫+双路径判定序+copy目录源/同文件+lchown跟随+mkfifo mknod+set_times float/零零now,std_fs_remove与metadata ms观测连带,emit_c双路径判定序/set_times全宽,interp mkdir_p NUL预检,probe165形before match84/fork81/静默61->after match165/fork0/段内静默0,pin mv1 10名suite1995/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log86->87;残差copy 256MiB帽/metadata json ms/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92142,
  "segment": "mv1-fs-mutate-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十八段(muse92248):KF-NBR-01 gaps sa_fs_file全12名句柄守卫真修复,ASM open/create路径守卫+1024条句柄表存路径truncate+编码fcntl回退+cap/len/size/whence i63+read_exact scratch+write/sync错误归6,emit_c null buf读消费返0镜像interp,probe124形before match76/fork48/静默46->after match124/fork0/段内静默0,pin ff1 10名suite2005/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log87->88;残差1024条表帽/伪造编码活fd/fd复用身份/std句柄truncate回退/句柄值形/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92248,
  "segment": "ff1-fs-file-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第四十九段(muse92301):KF-NBR-01 gaps sa_std_fs剩余17名守卫真修复,ASM路径守卫+ff1句柄表注册+cap/len/off/whence i63+null buf/out判定序+custom掩码+read_link4096+canonicalize回显,std_close连带,emit_c loud/超帽/exact_at null buf/write len0/from_raw超INT_MAX,probe200形before match94/fork106/静默82->after match200/fork0/段内静默0,pin sf1 10名suite2015/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log88->89;残差1024条表帽/伪造编码活fd/fd复用/句柄值形/canonicalize与read_link帽/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92301,
  "segment": "sf1-std-fs-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十段(muse92426):KF-NBR-01 gaps sa_std_fd 7名+sa_std_pidfd 6名守卫真修复,ASM ff1句柄表注册/into墓碑/i63/null out响亮/pidfd-proc blk堆界校验/miss槽不动/wait-try null归6/ESRCH归6/负信号-1..-19映射,emit_c null out响亮/wait-try null归6/负信号映射,probe158形before match49/fork109/静默80->after match157/fork1/段内静默0,pin fd1 10名suite2025/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log89->90;残差close-stdout print形/负信号-20以下/proc blk启发式/1024表帽/伪造编码活fd/句柄值形/wild指针及bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92426,
  "segment": "fd1-std-fd-pidfd-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十一段(muse92642):KF-NBR-01 gaps sa_std_process句柄/状态23名守卫真修复,ASM proc blk堆界magic校验/i63/miss槽判定序/null loud与归6/pgid默认-1/close墓碑/负信号-1..-19映射/status continued i63,emit_c child/pidfd null loud/read null归6,probe140形before match40/fork100/静默23->after match140/fork0/段内静默0,pin pr1 10名suite2035/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log90->91;残差proc blk启发式/句柄值形/pidfd_open失败/null buf超64KiB/wild指针及spawn/run/exec/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92642,
  "segment": "pr1-std-process-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十二段(muse92760):KF-NBR-01 gaps sa_std_process创建10名守卫真修复,ASM spawn_common i63/帽/null/NUL堆缓冲+xerr errno回读+bidi stdin方向,emit_c判定序/null loud,interp bidi in_w保留,capture_cwd cfg槽冲突/空prog ENOENT/empty槽清零,probe110形before match14/fork96/静默40->after match110/fork0/段内静默0,pin pr2 10名suite2045/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log91->92;残差command_ext/exec_command_ext/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 92760,
  "segment": "pr2-std-process-spawn-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十三段(muse93038):KF-NBR-01 gaps sa_std_process command_ext16名守卫真修复,ASM exec_command_ext改spawn+wait返退出码(旧execve原地替换)、非零pgid只记录、groups负数钳0、chroot haschr门,interp argv/arg0 NUL ENOENT,probe236形before match197/fork39/静默24->after match236/fork0/段内静默0,pin pr3 10名suite2055/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log92->93;残差abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 93038,
  "segment": "pr3-std-process-command-ext-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十四段(muse93133):KF-NBR-01 gaps sa_std_net tcp_listener14名守卫真修复,ASM sock blk magic/kind校验+opt侧表(未知句柄id存ttl/only_v6)+null out响亮+listen port u16/hlen i63,emit_c null out响亮判定序/listen解析返6,probe131形before match49/fork82/静默48->after match131/fork0/段内静默0,pin nl1 10名suite2065/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log93->94;残差tcp_stream/udp/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 93133,
  "segment": "nl1-std-net-tcp-listener-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十五段(muse93253):KF-NBR-01 gaps sa_std_net tcp_stream opt22名守卫真修复,ASM opt侧表扩15键i63键(未知句柄id存全宽)+live blk镜像/setsockopt+linger/kap侧表+take_error null loud,probe112形before match20/fork92/静默2->after match112/fork0/段内静默0,pin ns1 10名suite2075/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log94->95;残差tcp_stream其余句柄面/udp/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 93253,
  "segment": "ns1-std-net-tcp-stream-opt-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十六段(muse93437):KF-NBR-01 gaps sa_std_net tcp_stream句柄11名守卫真修复,ASM kind0 blk校验+cap/len/count/blen i63+null形+send_file文件校验,emit_c peer/vectored/nullout/send_file核正,probe149形before match60/fork89/静默53->after match149/fork0/段内静默0,pin nt1 10名suite2085/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log95->96;残差tcp connect三名/udp/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 93437,
  "segment": "nt1-std-net-tcp-stream-handle-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十七段(muse93578):KF-NBR-01 gaps sa_std_net tcp_connect族4名守卫真修复,nullout响亮+port i63/wrap+空host ::1+host失败6+tmo0/上限3+addr blk校验,emit_c同口径核正,probe115形before match55/fork60/静默27->after match115/fork0/段内静默0,pin nc1 10名suite2095/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log96->97;残差udp/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 93578,
  "segment": "nc1-std-net-tcp-connect-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十八段(muse94200):KF-NBR-01 gaps sa_std_net udp数据面12名守卫真修复,kind2 blk+addr blk校验+host/port/len/cap i63+null形+io归6,emit_c bind/nullout/staging核正,probe before110形match36/fork74/静默42->after111形match111/fork0/段内静默0,pin nu1 10名suite2105/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log97->98;残差udp opt/vectored面/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 94200,
  "segment": "nu1-std-net-udp-dataplane-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第五十九段(muse94342):KF-NBR-01 gaps sa_std_net udp opt31名守卫真修复,侧表扩22键+setter/getter/mif4/mif6/take_error kind2,emit_c mif6 nullout响亮,probe before116形match21/fork95/静默13->after116形match116/fork0/段内静默0,pin nu2 10名suite2115/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log98->99;残差udp vectored/recv_msg面/unix句柄面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 94342,
  "segment": "nu2-std-net-udp-opt-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十段(muse94474):KF-NBR-01 gaps sa_std_net udp余面8名守卫真修复,kind2/vectored/recv_msg/recv_multi/clone/raw/nonblock,emit_c count0响亮/negcount/null-out核正,probe before133形match49/fork84/静默48->after133形match133/fork0/段内静默0,pin nu3 10名suite2125/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log99->100;残差unix句柄面/plain udp面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 94474,
  "segment": "nu3-std-net-udp-remainder-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十一段(muse94632):KF-NBR-01 gaps plain sa_net_udp opt/join/close11名守卫真修复,ASM join/leave kind2校验miss2,close kind2+墓碑+忽略close错,setter核正零改,probe before132形match86/fork46/静默46->after132形match132/fork0/段内静默0,pin nu4 10名suite2135/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log100->101;残差unix句柄面/plain udp数据面/plain tcp opt面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 94632,
  "segment": "nu4-plain-net-udp-opt-join-close-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十二段(muse94777):KF-NBR-01 gaps plain sa_net_udp数据面9名守卫真修复,ASM connect/send/recv/peek/send_to/recv_from/peek_from/local_addr kind2校验miss-2/2,len/cap/hlen i63,io-6/6,recv_from out不动,bind核正零改,emit_c/interp零改,probe before128形match62/fork66/静默52->after128形match128/fork0/段内静默0,pin nu5 10名suite2145/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log101->102;残差unix句柄面/plain tcp opt面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 94777,
  "segment": "nu5-plain-net-udp-data-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十三段(muse95030):KF-NBR-01 gaps plain sa_net_tcp opt/timeout/close/shutdown/flush11名守卫真修复,ASM setter kind0校验miss2+侧表共享键全宽,getter侧表null响亮且interp/emit_c补臂,shutdown/nb kind0 io6,close kind0/1墓碑忽略close错,flush核正恒0,probe before125形match46/fork79/静默51->after125形match125/fork0/段内静默0,pin np1 10名suite2155/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log102->103;残差unix句柄面/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95030,
  "segment": "np1-plain-net-tcp-opt-close-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十四段(muse95211):KF-NBR-01 gaps plain sa_net_unix_addr7名守卫真修复,ASM addr blk magic校验.Lnua_blk miss形同interp/emit_c,free墓碑double free status2,pathname len0 unnamed kind0,blk4096 bytes帽4000,interp/emit_c核正零改,probe before101形match38/fork63/静默24->after101形match101/fork0/段内静默0,pin nx1 10名suite2165/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log103->104;残差unix stream/listener/datagram句柄面/from_*生产面len形/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95211,
  "segment": "nx1-plain-net-unix-addr-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十五段(muse95307):KF-NBR-01 gaps sa_std_net unix listener/stream18名守卫真修复,ASM sock blk kind盖章校验.Lnl1_lst/.Lnt1_str miss2,plen/fd i63,addr经.Lnua_blk,null out响亮,passcred/mark侧表sa_ny1_opts,peer_cred进程ids,emit_c null out响亮,interp核正零改,probe before217形match79/fork138/静默87->after217形match217/fork0/段内静默0,pin ny1 10名suite2175/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log104->105;残差unix datagram句柄面/from_*生产面len形/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95307,
  "segment": "ny1-std-net-unix-listener-stream-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十六段(muse95432):KF-NBR-01 gaps sa_std_net unix datagram19名守卫真修复,ASM kind2 blk校验.Lnu1_udp miss2,plen/len/cap/how/fd i63,addr经.Lnua_blk,null out响亮/send-recv null形,passcred/mark侧表sa_ny1_opts,peer_cred进程ids,emit_c null out/send/recv形,interp核正零改,probe before273形match91/fork182/静默131->after273形match273/fork0/段内静默0,pin nz1 10名suite2185/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log105->106;残差from_*生产面len形/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95432,
  "segment": "nz1-std-net-unix-datagram-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十七段(muse95552,面界收缩stream4名probe50形全match已守卫):KF-NBR-01 gaps sa_std_net unix addr生产2名+sockaddr abstract kind守卫真修复,ASM plen i63/null ptr返6/null out响亮/1MiB帽/变长addr blk+.Lnua_blk变长magic,emit_c null out响亮/1MiB帽/stage/空abstract kind1,interp核正零改,probe before139形match94/fork45/静默18->after139形match139/fork0/段内静默0,pin oa1 10名suite2195/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log106->107;残差addr len>1MiB帽/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95552,
  "segment": "oa1-std-net-unix-addr-production-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十八段(muse95757,面界22名,收缩error_code6名+iface probe25形全match已守卫):KF-NBR-01 gaps sa_std_net顶层杂面15名守卫真修复,fmt/rev/hostname cap i63+reverse hosts真反查+hostname uname栈512,to_*响亮/i63/空host ::,addr_list validator,sockopt ASM侧表+1MiB帽(interp加帽),poll validator+mask成员,raw i63+响亮,probe before265形match120/fork145/静默87->after265形match265/fork0/段内静默0,pin ob1 10名suite2205/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log107->108;残差reverse DNS PTR/poll timeout钳制/sockopt表帽/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95757,
  "segment": "ob1-std-net-misc-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第六十九段(muse95964,面界sa_std_tls守卫面18名,收缩status2+buffer6共8名probe44形全match已守卫):KF-NBR-01 gaps config7+supported3共10名守卫真修复,interp handle i63全比+len1MiB帽,ASM config_free清magic+len帽unsigned,emit_c镜像config7+supported3含PEM校验移植,probe before144形match44/fork100/静默91->after144形match144/fork0/段内静默0,pin oc1 10名suite2215/0分段定版;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log108->109;残差shaped buffer3/peer_cert/connect/read/write/close/server ctx/accept/shaped hello活路形、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 95964,
  "segment": "oc1-std-tls-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十段(muse96235,面界sa_std_tls server ctx10名,无收缩):KF-NBR-01 gaps server ctx10名守卫真修复,interp句柄/len/fd/bounds i63全比+len帽,ASM vb全64+accept fd全64上限,emit_c镜像10名含PEM/DER/key-match,probe before172形match0/fork172/静默169->after172形match172/fork0/段内静默0,pin od1 10名suite2225/0分段定版,478 match329/mismatch0/timeout10未解释0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log109->110;残差活session握手/read/write/close/shaped活路形、emit_c P-384、abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 96235,
  "segment": "od1-std-tls-server-ctx-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十一段(muse96344,面界sa_std_tls client/server session IO10名,无收缩):KF-NBR-01 gaps session IO10名守卫真修复,interp host len255帽+cfg/port/fd/handle i63全比,ASM start_tls fd全64域+getsockopt校验-22,emit_c镜像10名守卫形,probe before158形match0/fork158/静默158->after158形match158/fork0/段内静默0,pin oe1 10名+asm text净增11 suite2236/0分段定版,478 match329/mismatch0/timeout10未解释0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log110->111;残差活握手/session真路形/shaped面/emit_c P-384/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 96344,
  "segment": "oe1-std-tls-session-io-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十二段(muse96457,面界sa_std_tls shaped15名,buffer三名+supported收缩已一致):KF-NBR-01 gaps shaped11名守卫真修复,interp host len255帽/profile len1MiB帽/port/fd全64域+句柄i63全比,emit_c镜像11名守卫形,probe before204形match31/fork173/静默173->after204形match204/fork0/段内静默0,pin of1 10名+asm text净增11 suite2247/0分段定版,478 match330/mismatch0/timeout10未解释0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log111->112;残差活握手/session真路形/emit_c profile深层描述符故障/emit_c P-384/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 96457,
  "segment": "of1-std-tls-shaped-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十三段(muse96597,面界sa_std_ssh client/session/channel/sftp/buffer17名,buffer三名收缩已一致):KF-NBR-01 gaps ssh14名守卫真修复,ASM句柄heap-range守卫修野句柄segfault113形,interp host len255帽/port u32截断/句柄i63,emit_c镜像14名守卫形weak stub168->154,probe before203形match27/fork176/静默63->after203形match203/fork0/段内静默0,pin og1 10名+asm text净增11 suite2258/0分段定版,478 match341/mismatch0/timeout10静默0未解释0(KF-TMO-06/07 stderr前缀同步核正);entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log112->113;残差活拨号/握手/auth/exec/sftp/channel真路形/ssh server10名面/host DNS解析差/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 96597,
  "segment": "og1-std-ssh-client-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十四段(muse96743,面界sa_std_ssh server9名,段73称10名计数误核正):KF-NBR-01 gaps ssh server9名守卫真修复,ASM accept/bind_close heap-range守卫修野句柄segfault15形,interp listen port u32截断+server句柄i63全比,emit_c镜像9名守卫形weak stub154->145,probe before116形match0/fork116/静默101->after116形match116/fork0/段内静默0,pin oh1 10名+asm text净增11 suite2269/0分段定版,478 match343/mismatch0/timeout10静默0未解释0(KF-TMO-06/07/08 stderr前缀同步核正);entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log113->114;残差活server路形/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 96743,
  "segment": "oh1-std-ssh-server-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "KF-NBR-01",
  "note": "自选最弱面第七十五段(muse97341,面界sa_std_ws client8名+sa_std_tls_client_add_ca_file共9名):KF-NBR-01 gaps ws client/tls add_ca守卫真修复,ASM活ws-slot检修未知句柄send/recv-5 close0形,connect len65536帽+https拒,tls add_ca PEM扫描修非PEM返0,interp len全i64帽修plus32 PANIC OOB+句柄i63+send len16MiB帽,emit_c镜像9名守卫形weak stub145->136,probe before107形match0/fork107/静默105->after107形match107/fork0/段内静默0,pin oi1 10名+asm text净增11 suite2280/0分段定版,478 match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(邻面其余点null-OOB/累积帽仍在,不退役),change_log114->115;残差活ws路形/tls add_ca ASM PEM首8192字节界/abort面与bcrypt/rsa/ed25519/ecdsa sign-verify规格面登记",
  "ruling_relay": 97341,
  "segment": "oi1-std-ws-client-guard",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c产物级shrink段(muse97687+用户2026-12-26令moonbit结论落地):probe导出根闭包未达占比hello39.61%/std37.68%/pure51.16%/vtable29.96%,opt-in shrink默认关(默认路径字节等价pin,build-c --shrink开)只剪未达static函数/全局/原型,根含main/SA_WEAK/SA_CORE_LINK/构造子/@export/无main全定义,hello58323->35049 std68127->42281 pure7062->3449,478语料C总量32383311->17623955(-45.58%,363例无一变大)且默认/shrink两扫类别逐项同match345/mismatch0/timeout10静默0未解释0,冷编cc中位hello170.5->160.8ms/std274.6->273.7/pure19.6->19.6噪声内中性偏小降不冒充收益,二进制基本同(cc本就DCE),pin shrink76 10名净增10 suite2290/0分段定版;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log115->116;下一刀常量池去重(用户令序),再后need_out/registry细粒度门控登记",
  "ruling_relay": 97687,
  "segment": "shrink76-emit-c-shrink",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c shrink默认开+常量池去重段(muse97813):刀一shrink默认开,逃生SA_EMIT_C_SHRINK=0/--shrink=0/--no-shrink,修##粘贴宏impl误剪与无分号wrapper块合并误剪及static定义生成宏wrapper块可剪(detach56177->17270);probe常量池重复占比小(语料宏池净省估3178/17623449=0.018%)判定正收益才入池;刀二常量池宏池去重默认开,逃生SA_EMIT_C_CONSTPOOL=0/--constpool=0/--no-constpool,与shrink逃生独立,预处理行/注释/前缀不替换,SA_CPOOL_碰撞整池跳过;两逃生同开十一形逐字节回段76默认关基线(语料C总量逃生32383311与段76默认总量同),默认开语料C总量17615524(-45.60%对逃生,363例无一变大),常量池实测净省3178(34例改善0例变差,单独pool_only净省4562),478默认开扫首扫match343/timeout12,差异2例29755ec96b/e1c00fe092串行复跑3次均match定版match345/mismatch0/timeout10静默0未解释0,二进制三边cc -O2:shrink使hello21608->21512/std26984->26896/detach16504->16232,常量池二进制增量0(cc本就合并字面量),冷编噪声内中性,RSS噪声内无差;pin shrink77 21名净增21 suite2311/0分段定版(A1872+B426+尾13,非full);entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log116->117;残差登记:预处理行字面量不池化,@const数组不去重(地址身份/registry基址语义存疑),数字字面量无池化形态",
  "ruling_relay": 97813,
  "segment": "shrink77-shrink-default-constpool",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c块清单刀一+刀二合并段(muse98037,段78probe刀序):刀一清单类型block_entry(块名/定义名/依赖/可剪性/root/span/kind/coarse)+约10分段入口shadow登记(header/runtime_prelude粗段,per-extern core/weak粗段,defined原型/const/const_fill/registry_init/user函数/main细段),只登记不参与判定;刀二双跑对拍blocklist_dual(细段清单判定+粗段文本切分委托+未登记Untagged根+extra_roots显式登记)env SA_EMIT_C_BLOCKLIST_REPORT门控只读报告,shrink_c拆shrink_analyze复用;零行为变化:十一形四模式(默认双开/双逃生/shrink_only/pool_only)逐字节同基线392c995,478语料363例四模式总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524与段77逐字节合;双跑十一形+语料363例非空白diff text_only0/list_only0全零(ws差异语料393/22系chunk尾换行归属),gap0,straddle363(1/例边界chunk按首非空白归属,判定不受影响),name_mismatch语料1例29755ec96b(const_fill constructor chunk文本名__attribute__ vs登记sa_const_ctor,文本提取伪影,登记名正确),drop_mismatch0,ambig语料403块/10694B(口径与段78probe774/13537不同:不含尾残片与注释块);pin blocklist79 8名净增8 suite2319/0/0分段定版(A1880=450x3+530,B426,尾13,非full;A1-A3/B/尾日志md5与段77同,A4含新pin);478默认扫首扫match344/timeout11,29755ec96b串行复跑3次match定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log117->118;不做刀三shrink切清单/constpool走清单/删文本解析,残差:emit_core大字面量内部细粒度登记未做(粗段委托),同名局部撞名保留量未测",
  "ruling_relay": 98037,
  "segment": "blocklist79-shadow-dual",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c块清单刀三段(muse98175,段78刀序③):shrink判定默认切清单法(blocklist_analyze共享双跑判定,细段按block_entry登记名/可剪/root,粗段header/runtime_prelude/per-extern core/weak 94606/97681 chunk继续委托文本chunk切分,未登记gap作Untagged根,extra_roots显式登记保留);空白归属定版:清单判定按整chunk span输出(chunk带上一chunk尾换行),复刻文本法尾换行归属,输出空白差归零(双跑报告ws字段393/22仍为span归属度量,非输出差);逃生SA_EMIT_C_BLOCKLIST=0回纯文本判定一版,SA_EMIT_C_BLOCKLIST_REPORT双跑报告保留(text/list diff仍报);等价证据:改前基线7dc0ea5现读复核十一形默认427630/语料默认17615524/shrink_only17618702/逃生32383311/pool_only32378749,改后十一形四模式44份与478语料363例四模式1452份md5逐份同基线,逃生env十一形+语料md5亦同,双跑非空白text_only0/list_only0/gap0/drop_mismatch0,name_mismatch1例29755ec96b文本提取伪影延续;pin blocklist80 6名净增6 suite2325/0/0分段定版(A1886=450x3+536,B426,尾13,非full;A1-A3/B/尾日志md5与段79同,A4含新pin;过程:A4首跑外层timeout杀后孤儿进程与复跑交错写日志536/0与535/1并存,干净复跑536/0定版);478默认扫首扫match345/mismatch0/timeout10静默0未解释0(无抖动复跑);entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log118->119;不做刀四constpool走清单/刀五删文本解析/emit_core细粒度登记,残差:粗段委托94606 chunk仍文本判定,同名局部撞名保留量未测",
  "ruling_relay": 98175,
  "segment": "blocklist80-knife3",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c块清单刀四段(muse98274,段80入账2f575731后裁定):constpool候选识别/作用域/保留判定改走块清单(constpool_gen共享词法扫描:注释/char/预处理行/前缀字面量排除不变;归属由shrink_c_blocklist_map保留chunk映射回全文本再查block_entry登记,细段按登记,粗段header/runtime_prelude/per-extern core/weak委托文本法同刀三口径,未登记gap/Untagged及跨chunk/块边界与pp块出现保守保留不计数不替换,extra_roots显式登记不变,入池正收益门槛段77精确核算不变);先shadow双跑(constpool_dual+REPORT cp字段,只读)对拍候选集/入池集/替换点/保留集,十一形+478语料363例差全零才切默认(语料候选10456=细1573+粗委托8883+gap0,入池53字面量/替换267,保留10189);逃生独立:SA_EMIT_C_BLOCKLIST=0回文本shrink+文本constpool,SA_EMIT_C_CONSTPOOL=0只关池清单shrink保留,SA_EMIT_C_SHRINK=0池归属走全文本登记块;等价证据:改前基线2f57573现读复核十一形默认427630/语料逃生32383311/shrink_only17618702/pool_only32378749/默认17615524合段80定版,改后十一形四模式44份与语料363例四模式1452份md5逐份同基线,BLOCKLIST=0逃生十一形+语料md5亦同,REPORT双跑保留不影响字节;pin blocklist81 7名净增7 suite2332/0/0分段定版(A1893=450x3+543,B426,尾13,非full;A1-A3/B/尾日志md5与段80同,A4含新pin;过程:A2首跑core_http_client FAIL 449/1、A3/A4因/tmp tmpfs被历次suite临时目录填满No space left,清自有临时目录并确认孤儿进程清理后A2/A3/A4干净复跑450/450/543定版);478默认扫首扫match345/mismatch0/timeout10静默0未解释0(无抖动复跑);entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log119->120;不做刀五删文本解析(muse明示待粗段障碍解)/emit_core细粒度登记,残差:粗段委托94606/97681 chunk与constpool粗候选8883/10456仍文本判定,同名局部撞名保留量未测,ambig不作体积宣称,constpool净省0.018%量级不宣称收益",
  "ruling_relay": 98274,
  "segment": "blocklist81-knife4",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c粗段细登记+同名撞名测量段(muse98370,段81入账f49dc7ed suite2332后派段82):粗段(header/runtime_prelude/per-extern core/weak)内部多块做细粒度块清单登记(blocklist_analyze物化bla_fine_entries:每粗chunk一条,块名/定义名/依赖bdeps/可剪性/root/kind/span,来源分账fine_anchored=pp chunk+per-extern登记主名定义chunk源锚定,fine_derived=其余元数据仍文本chunk分类器派生如实披露不冒认源登记);先shadow双跑(REPORT fine/coll字段只读,默认判定不动)十一形+478语料363例差全零才切默认:shrink判定unit读细登记条目(coarse_delegated_shrink 94606->0语料口径),constpool归属先查细登记(constpool_c_blocklist_fine,pp细条目保守Gap,无覆盖细条目的粗段才残差Coarse;cp_coarse 8883->0,cp_fine 1573->10456,候选/入池53/替换267不变);同名撞名测量(collision_measure反事实闭包,只读不切判定):字段访问/字段定义撞helper名与同名局部/参数声明遮蔽两口径,十一形+语料363例coll_field_occ/shadow_occ/retained chunks/bytes全0,合成形pin证测量器非空转(field/local各保留1 chunk,声明前真实引用不误报);保留量为零故不做字段引用收紧切默认(收益零,避免默认路径加扫描与风险,挂账);逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本shrink+文本constpool,SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记;等价证据:改前基线f49dc7ed现读复核十一形默认427630合段81 final,改后十一形四模式44份与语料363例四模式1452份md5逐份同基线,BLOCKLIST=0逃生亦同,REPORT只读不影响字节;语料细登记94606条(droppable58619/root35987,anchored28065/derived66541,kind func42289/pp27416/decl18937/untagged3382/type2582);pin blocklist82 7名净增7 suite2339/0/0分段定版(A1900=450x3+550,B426,尾13,非full;A1-A3/B/尾日志md5与段81同,A4含新pin;过程:A4首跑collision_field_synthetic FAIL 549/1(struct字段定义出现未计field类,修口径后A4单段干净复跑550/0;外层timeout截断seg脚本,孤儿test进程自行跑完后确认清理);478默认扫首扫match344/timeout11,抖动例29755ec96b串行复跑match定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log120->121;不做刀五删文本解析/不全量重构C AST,残差:细登记derived 66541/94606条元数据仍分类器派生+chunk切分仍文本法,这是刀五实际障碍(下一步源侧逐定义拆大字面量或逐族登记清单),ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98370,
  "segment": "blocklist82-fine-collision",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c逐族登记span对齐校验段(muse98472裁②,段82入账549b797 suite2339后派段83;①源侧逐定义拆大字面量不做,刀五删文本解析不做):need_*六族(registry/frame/stage/out/checked/fast)源侧声明定义名集合与可剪性/根属性(family_decl:132个droppable名registry77/frame7/stage6/out21/checked17/fast4,root名空集,无名条目struct/pp/注释碎片声明为根;条件变体_Thread_local/__thread/普通三形同名只声明一次),族发射span在emit时记录(emit_family,字节不变),段82细条目按首非空白字节归族做span对齐校验(family_align:条目落入哪族/声明名与条目名对齐/未覆盖/重叠/错位/跨界/声明缺失各计数,REPORT fam_*只读字段);先checkpoint shadow双跑(默认判定不动)十一形+478语料363例:族条目38095/94606全部对齐(named32255/unnamed5840,字节15301352/30400111),name/verdict mismatch、straddle、declared_missing、overlap entries/names/span全0,未覆盖56511为仍派生残差,差全零才切默认;切后族对齐条目判定unit读族声明(声明名/声明droppable-root类,fam_verdict_from_family=38095语料口径),constpool归属在族span内须经对齐覆盖条目(未对齐保守Gap,无族时段82行为精确不变,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变);锚定口径同段82对照:fine_anchored改为段82锚定类与族对齐并集,28065(29.7%)->62955(66.5%)/94606,fam_new_anchored34890,fine_derived66541->31651;族锚定的是定义名集与可剪/root判定,chunk span与引用表仍文本分类器派生如实披露不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本shrink+文本constpool,SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐;等价证据:改前基线549b797现读复核十一形默认427630合段82 final,改后十一形四模式44份与语料363例四模式1452份md5逐份同基线,BLOCKLIST=0逃生亦同,REPORT只读不影响字节;pin blocklist83 7名净增7 suite2346/0/0分段定版(A1907=450x3+557,B426,尾13,非full;A1-A3/B/尾日志md5与段82同,A4含新pin;过程:外层timeout570截断seg脚本于A4,孤儿test进程自行跑完557/0后确认退出,test文件还原pin版);478默认扫首扫match344/timeout11,抖动例29755ec96b串行复跑interp/build-c/cc/C四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log121->122;残差:未覆盖56511条细条目(族外prelude helper块/per-extern/header等)元数据仍分类器派生+chunk切分与引用表仍文本法,刀五障碍缩小未消失(下一刀可逐族扩到*_present helper族或源侧逐定义拆);ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98472,
  "segment": "blocklist83-family-align",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c引用表源侧化段(muse98591裁②,段83入账5cbdf7e suite2346后派段84;①逐族扩*_present helper族不做,刀五删文本解析不做):need_*六族源侧声明引用表(family_decl.fam_refs:132个droppable名逐名声明其定义引用的sa_*/SA_*标识符,条件变体同名取并集,共674边;fam_unnamed_refs无名条目并集8边registry struct类型5+fast packed类型3;表著于发射字面量旁源码非运行时分类器反推,探针先行复刻分类器切分/取名核132名全有chunk/stray0/多名chunk0/声明无chunk0);对账口径:按(族,定义名)组与族无名组比分类器sa_*/SA_*边并集对声明表(group missing/extra/mismatch),另计closure_missing(分类器引用中命名verdict unit而表缺,任意标识符形,危险方向)、closure_extra_entry(表边命名unit而该条目分类器无,变体并集效应)、decl_missing、fallback,REPORT ref_*只读字段;非sa_*/SA_*标识符(关键字/局部/libc名)不入表:生成文本unit名仅sa_*/main/sys_argc/_getpid,closure_missing计数守此口径;先checkpoint shadow双跑(默认判定不动)十一形+478语料363例:ref_covered38095/94606(named32255/unnamed5840=族对齐全集),ref_edges_source180568(逐条目变体并集口径)/ref_edges_text_sa158650,group missing/extra/mismatch、closure missing/extra、decl_missing全0,字节与基线逐份同,零差才切默认;切后族对齐条目verdict unit引用表读声明表(ref_from_family38095语料口径,fallback0),带逐条目守卫:分类器引用中可命名unit者(sa_*/SA_*或main/sys_argc/_getpid)不在表内则该条目回退分类器引用并计数,表过期只多留或回退不静默错剪(pin合成stale形证);锚定分账不冒认:fine_anchored62955(66.5%)/fine_derived31651不变(段83口径),引用表源侧覆盖另计ref_covered38095(40.3%细条目),未覆盖56511条引用仍分类器派生,chunk span切分仍文本法,刀五障碍缩小未消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本shrink+文本constpool,SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:改前基线5cbdf7e现读复核十一形四模式合段83 final(默认427630),shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线,BLOCKLIST=0逃生亦同,REPORT只读不影响字节;pin blocklist84 7名净增7 suite2353/0/0分段定版(A1914=450x3+564,B426,尾13,非full;A1-A3/B/尾日志md5与段83同,A4含新pin;过程:A2首跑core_http_client FAIL 449/1串行复跑450/0定抖动,B首跑/tmp tmpfs 512M被测试scratch填满No space left致wss bad101 FAIL+尾构建失败,清自有/tmp测试scratch后B426/0尾13/0复跑定版,首跑日志保留披露);478默认扫首扫match343/timeout12,抖动例29755ec96b+9167d8f1f9串行5s口径复跑interp/build-c/cc/C四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log122->123;残差:未覆盖56511条(族外prelude *_present helper/per-extern/header)定义名/判定/引用仍分类器派生+全域chunk span切分仍文本法,下一刀可①逐族扩*_present helper族(声明+对齐+引用表同法)或源侧逐定义拆大字面量直攻span;族引用表维护纪律:need_*字面量增删引用须同步fam_refs,否则group_missing/closure_missing先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98591,
  "segment": "blocklist84-family-refs",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c源侧逐定义拆大字面量段(muse98703裁②逐定义拆span,段84入账d9b28b5 suite2353后派段85;①*_present helper族扩登记不做,刀五删文本解析不做):probe先行:全域91个大字面量1498232B(46个>=2000B计1470206B,最大unicode235554B/shared190818B/yaml98647B等*_present族),一刀全域diff过大,做bounded第一增量need_*六族全覆盖;六族字面量68139B按逐定义拆成180片(registry100/frame17/stage16/out21/checked17/fast9,命名片152含条件变体,无名片28 pp/类型/注释,尾空白并入末片),每片独立字面量著于源码,emit_family_pieces发射时登记每片span(fp_start/fp_stop/fp_core_stop)+族前空白前缀fs_ws_prefix,拼接与原字面量逐字节同;源侧span口径:首片以fs_ws_prefix向前延(空白归属随首片),末片以core_stop截尾空白(归下一chunk),pp片尾换行属本片;对账span_covered/exact/ws_diff/mismatch/missing+from_family/fallback,REPORT span_*只读字段;先checkpoint shadow双跑(默认span不动,标unproven,probe证据与期望入提交信息)十一形span_covered/exact1274/1274+语料38095/38095(=族对齐全集,占细条目94606的40.3%),ws_diff/mismatch/missing全0,字节与基线逐份同,零差才切默认;切后族对齐条目verdict unit span/细条目span/发射段读源侧片登记(span_from_family38095语料口径,fallback0),带逐条目守卫:源侧span与文本chunk span不逐字节等(ws_diff/mismatch/无片)则该条目回退chunk span并计数,不静默错剪(pin合成missing/ws-diff形证fallback,exact形证from_family);分账不冒认:fine_anchored62955(66.5%)/fine_derived31651不变,span源侧覆盖另计38095(40.3%);族外56511条细条目元数据+引用+span仍分类器派生,全域其余大字面量(*_present helper族等约143万B)span切分仍文本法,刀五障碍缩小未消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本shrink+文本constpool(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:改前基线d9b28b5现读复核十一形四模式合段84 final(默认427630)+语料1452份md5合段84 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线,REPORT只读不影响字节;pin blocklist85 7名净增7 suite2360/0/0分段定版(A1921=450x3+571,B426,尾13,非full;A1-A3/B/尾日志md5与段84同,A4含新pin全ok;过程:A2首跑core_http_client_ws FAIL449/1串行复跑450/0定抖动,首跑日志保留披露,运行环境重启致A3首跑中断后串行补跑定版);478默认扫首扫match344/timeout11,抖动例29755ec96b串行5s口径复跑interp/build-c/cc/C四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log123->124;残差与下一刀二选一待muse裁:①逐族扩*_present helper族(声明+对齐+引用表+逐定义拆片同法,覆盖56511条未覆盖细条目)或②续拆其余大字面量span(unicode/shared/yaml等单字面量逐定义拆,直攻span派生面字节数);片维护纪律:need_*片增删定义须同步族声明/引用表/片切分,否则span_mismatch/missing与对齐计数先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98703,
  "segment": "blocklist85-family-span",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c续拆其余大字面量span段(muse98753裁②续拆大字面量span,段85入账472c88f suite2360后派段86;①*_present helper族扩登记不做,刀五删文本解析不做):probe先行(.tmp/blocklist86/probe86.py):段85后余42个>=2000B大字面量计1407428B,按大小/族排序unicode235554B/15片occ1,shared190818B/539片occ32,yaml98647B occ0,http_client87209B occ10,toml59044B/cookie56736B/json50522B/regex45491B occ0等;一刀全域diff过大,选bounded增量core6594B/25片occ101+probe27654B/45片occ21+string38513B/104片occ14=72761B/174片(段85的68139B量级略大),三者语料均有出现shadow非空转,pp片仅1/174,预期语料piece条目约4926,残差大字面量1334667B仍派生;沿段85同法逐定义拆片(命名/无名片皆登记,尾空白并入末片,拼接逐字节同),新增独立piece_group登记(pg_name/pg_start/pg_stop/pg_pieces/pg_ws_prefix,emit_pieces发射时登记片span,与emit_family_pieces共享记录逻辑),不扩family登记:piece-group条目定义名/判定/引用仍分类器派生,只span源侧化;shadow对账沿段85字段并新增span_piece_covered/span_from_source/span_piece_from_source:先checkpoint shadow双跑(默认span不动piece_cut=false,标unproven,probe证据/选择理由/预期/残差入提交信息)十一形span_covered/exact1374/1374(piece100=core25片x4形)+语料43021/43021(piece4926与probe预期逐条合),ws_diff/mismatch/missing/fallback全0,字节与基线逐份同,零差才切默认;切后piece-group条目verdict unit span/细条目span/发射段读源侧片登记(span_from_source43021=span_covered语料口径,span_piece_from_source4926,span_from_family38095不变,fallback0),带逐条目exact守卫:源侧span与文本chunk span不逐字节等(ws_diff/mismatch/无片)则回退chunk span并计数,不静默错剪(pin合成missing/ws-diff形证fallback,exact形证piece_from_source);覆盖率分账:span_covered38095/94606(40.3%)->43021/94606(45.5%),未覆盖51585条;fine_anchored62955(66.5%)/fine_derived31651不变(锚定口径不含span),fam_aligned38095/fam_uncovered56511/ref_*读数全不变,piece-group条目名/判定/引用仍派生不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线472c88f现读复核十一形四模式合段85 final(默认427630)+语料1452份md5合段85 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist86 7名净增7 suite2367/0/0分段定版(A1928=450x3+578,B426,尾13,非full;A1-A3/B/尾日志md5与段85同,A4含新pin全ok;过程:外层timeout杀A4首跑并留门控变体在树,还原pin版串行补跑A4 578/0,tail构建首跑ocamlopt I/O error /tmp tmpfs满,TMPDIR改.tmp/blocklist86/tmpdir后串行复跑13/0日志md5合段85);478默认扫首扫match344/timeout11,抖动例29755ec96b串行5s口径复跑interp/build-c/cc/C四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log124->125;残差与下一刀二选一待muse裁:①逐族扩*_present helper族登记(声明+对齐+引用表,覆盖fam_uncovered56511条名/判定/引用)或②续拆其余大字面量span(余1334667B,shared190818B/539片occ32预期约17248条为最大单增量,unicode235554B仅15片occ1性价比低,yaml/toml/cookie/json/regex语料occ0 shadow空转须配pin程序);片维护纪律:core/probe/string片增删定义须同步片切分,否则span_mismatch/missing计数先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98753,
  "segment": "blocklist86-piece-span",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c续拆shared大字面量span段(muse98838裁②续拆shared大增量bounded放宽一刀,段86入账ef6a71b suite2367后派段87;①*_present helper族扩登记不做,刀五删文本解析不做):probe现读(.tmp/blocklist87/probe87.py,基线ef6a71b):shared(fs/proc/net/http_server/http_client/term共用)字面量190818B/539片(命名290/无名250/pp204)语料occ32十一形occ0预期语料piece条目约17248为最大单增量,段86后残差大字面量1334667B,unicode235554B/15片occ1与yaml/toml/cookie/json/regex occ0仍派生;沿段85/86同法逐定义拆片(命名/无名/pp片皆登记,尾空白并入末片,拼接逐字节同),piece_group登记扩shared组(emit_pieces shared发射时登记片span),不扩family登记:shared条目定义名/判定/引用仍分类器派生,只span源侧化;shadow对账:先checkpoint shadow双跑(shared per-home piece_cut=false默认span不动,段85/86切保持,标unproven,probe证据/选择理由/预期/残差入提交信息)十一形span_covered/exact1374/1374(piece100,shared形occ0)+语料60269/60269(piece22174=4926+17248与probe预期逐条合,pp204片全exact),ws_diff/mismatch/missing/fallback全0,span_from_source仍43021,字节与基线逐份同,零差才切默认;切后shared条目verdict unit span/细条目span/发射段读源侧片登记(span_from_source60269=span_covered语料口径,span_piece_from_source22174,span_from_family38095不变,fallback0),带逐条目exact守卫:源侧span与文本chunk span不逐字节等(ws_diff/mismatch/无片)则回退chunk span并计数,不静默错剪(pin合成missing/ws-diff形证fallback,exact形证piece_from_source,shared+core触发pin piece564=539+25);覆盖率分账:span_covered43021/94606(45.5%)->60269/94606(63.7%),未覆盖34337条;fine_anchored62955(66.5%)/fine_derived31651不变(锚定口径不含span),fam_aligned38095/fam_uncovered56511/ref_*读数全不变,piece-group条目名/判定/引用仍派生不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线,切后与final各一轮),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线ef6a71b现读复核十一形四模式合段86 final(默认427630)+语料1452份md5合段86 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist87 7名净增7 suite2374/0/0分段定版(A1935=450x3+585,B426,尾13,非full;A1-A3/B/尾日志md5与段86同,A4含新pin全ok;过程:A2首跑447/3 emit_c core_http_client/_ws/_sse code=1 err,生成C与基线逐字节同非字节变更,干净串行复跑450/0日志md5合段86,首跑日志保留);478默认扫首扫match332/cc_fail13/stub_surface2/timeout11(cc_err全/tmp No space left,tmpfs512M满),TMPDIR改.tmp/blocklist87/tmpdir干净复跑定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log125->126;残差与下一刀待muse裁:余大字面量1143849B(unicode235554B/15片occ1性价比低,http_client87209B/126片occ10预期1260,http_server49970B occ5,task32612B occ3+形3等中型组合,yaml/toml/cookie/json/regex/term occ0 shadow空转须配pin程序),未覆盖span34337条,fam_uncovered56511条名/判定/引用仍派生(①*_present helper族登记仍为另一选项);片维护纪律:shared片增删定义须同步片切分,否则span_mismatch/missing计数先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98838,
  "segment": "blocklist87-shared-span",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c逐族扩*_present helper族登记段(muse98926裁①逐族扩present helper,段87入账485d11c suite2374覆盖63.7%后派段88;②中型组合http_client+http_server续拆不做,刀五删文本解析不做):probe现读(.tmp/blocklist88/probe88.py,基线485d11c):*_present变量35个,need_*六族已登记132名/fam条目38095/fam_uncovered56511;piece组core/probe/string/shared语料条目est合计22174与span_piece_covered逐条合(core25片/25名/101边occ101 est2525,probe45/43/152 occ21 est945,string104/98/512 occ14 est1456,shared539/287/1645 occ32 est17248),全named droppable/root名0/multi0/paste宏片0/unnamed root合规/与need六族及组间名重叠0;余大字面量>=2000B共55个1189794B est约7003条(http_client87209B est1270,shared-JSON11642B est589,task/der/io_time/http_server/proc est300-492,yaml/toml/cookie/json/regex/term等occ0);bounded第一增量选core+probe+string三族(段86已拆174片span源侧,166 droppable名+765引用边+unnamed8边,est4926条,语料occ101/21/14且pin86程序三族全触发shadow非空转;shared单族287名/1645边/est17248/pp204/变体2名留下一刀);实施沿段83/84 family registry形状不新发明:三族family_decl源侧声明定义名/可剪性(unnamed root)/引用表,emit_family_pieces发射登记,新增fs_cut shadow标记:checkpoint未切(fs_cut=false)对齐与ref-group计数计三族,判定/引用/锚定/constpool保持登记前语义,span仍计piece组,pin86/87记账机械同步shadow语义;shadow双跑全零差才切:十一形aligned+100(core25x4),语料aligned38095->43021(+4926与probe预期逐条合,named+4800/unnamed+126/族实例953->1089),fam name/verdict/straddle/declared_missing/overlap与ref group/closure/decl全0,shadow期verdict/ref_from_family/anchored/span记账不变,十一形44份+语料1452份md5合基线;切后三族条目verdict unit名/判定与引用表读源侧声明(段83/84逐条目守卫:错位或引用表过期回退分类器并计数,pin合成uncut/cut形证shadow与切语义),span计family span,constpool三族span内归属须经对齐条目;读数分账:语料fam_aligned38095->43021/94606,fam_uncovered56511->51585,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family43021(fallback0),span_covered60269/94606(63.7%)不变(span_piece22174->17248仅shared),fine_anchored62955(66.5%)->67881(71.8%),fine_derived31651->26725;十一形aligned1274->1374,anchored+100;名/判定/引用三者本段对三族4926条真正源侧化,span段86已源侧化本段只改记账归属,shared17248条与未覆盖51585条名/判定/引用仍派生不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线,切后与final各一轮),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线485d11c现读复核十一形四模式合段87 final(默认427630)+语料1452份md5合段87 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist88 7名净增7 suite2381/0/0分段定版(A1942=450x3+592,B426,尾13,非full;A1-A3/B/尾日志md5与段87同,A4含新pin7名全ok;过程:外层timeout570截断seg脚本时A3 test成孤儿自行跑完450/0,确认退出后test文件以git checkout+pin脚本重建pin版,未重复派发,A4单独复跑592/0);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b串行复跑四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log126->127;残差与下一刀待muse裁:①shared族登记(287名/1645边/est17248,fam_uncovered51585->34337,pp204 unnamed/变体sa_cx_fs_intern与sa_cx_fs_loud_store引用并集);②其余大字面量span续拆中型组合(http_client87209B/127chunk occ10 est1270+http_server49970B occ5 est375,或der/task/io_time/proc等)或未登记present族逐族登记(http_client115名/der36名等,须先拆片);未覆盖span34337条与大字面量1143849B仍派生,刀五障碍未消失;族声明维护纪律:三族字面量增删定义名须同步decl,否则name_mismatch/declared_missing/ref_group计数先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98926,
  "segment": "blocklist88-present-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c shared族登记段(muse98998裁①shared族登记,段88入账0b147088 suite2381后派段89;②中型组合http_client+http_server续拆不做,刀五删文本解析不做):probe现读(.tmp/blocklist89/probe89.py,基线0b147088):shared为最后standalone piece组539片/190818B,287 droppable名/1645条sa_*/SA_*引用边+18条unnamed并集边,语料occ32 est17248条,十一形occ0,全named droppable/root名0/multi0/paste宏片0/unnamed root合规(含pp204片),与已登记九族298名重叠0;变体sa_cx_fs_intern x2(引用取并集,一变体多4边)与sa_cx_fs_loud_store x3(引用同);余大字面量>=2000B共55个1189794B est约7003条(http_client87209B est1270,shared-JSON11642B est589,task/der/io_time/http_server/proc est300-492);实施沿段83/84/88 family registry形状不新发明:shared_decl源侧声明定义名/可剪性(unnamed root)/引用表,emit_family_pieces发射登记,fs_cut shadow:checkpoint未切对齐与ref-group计数计shared,判定/引用/锚定/constpool保持登记前语义,span仍计piece组,pin87记账机械同步shadow语义;无standalone piece组剩余,emit_pieces登记器删除(piece组分析路径保留合成守卫/未来拆片);shadow双跑全零差才切:语料aligned43021->60269(+17248=named290x32+unnamed249x32),fam name/verdict/straddle/declared_missing/overlap与ref group/closure_missing/decl全0,ref_closure_extra_entry96=3条verdict-unit边x32(sa_cx_fs_intern变体并集预期方向),shadow期verdict/ref_from_family/anchored/span记账不变,十一形44份+语料1452份md5合基线;切后shared条目verdict unit名/判定与引用表读源侧声明(段83/84逐条目守卫:错位或引用表过期回退分类器并计数,pin合成uncut/cut形证shadow与切语义),span计family span,constpool shared span内归属须经对齐条目;首切定位ref_fallback32根因:sa_cx_net_unix_peer_cred引用plain unit名_getpid不在sa_*/SA_*声明行内,守卫正确回退且字节不变,声明行补_getpid(边1645->1646)且ref-group对账声明侧同口径过滤sa边不计group-extra,复跑fallback0/group全0;读数分账:语料fam_aligned43021->60269/94606,fam_uncovered51585->34337,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family60269(fallback0),span_covered60269/94606(63.7%)不变(span_piece17248->0),fine_anchored67881(71.8%)->78857(83.4%,shared17248条中10976条新锚定,余6272条段82已锚定),fine_derived26725->15749;名/判定/引用三者本段对shared17248条真正源侧化,span段87已源侧化本段只改记账归属,未覆盖34337条名/判定/引用仍派生不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线0b147088现读复核十一形四模式合段88 final(默认427630)+语料1452份md5合段88 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist89 7名净增7 suite2388/0/0分段定版(A1949=450x3+599,B426,尾13,非full;A1-A3/B/尾日志md5与段88同,A4含新pin7名全ok);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b串行复跑四步rc0输出等定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log127->128;残差与下一刀待muse裁:②其余大字面量span续拆中型组合(http_client87209B/127chunk occ10 est1270+http_server49970B occ5 est375,或der/task/io_time/proc等,拆片后逐族登记)或未登记present族先拆片后登记;未覆盖span34337条与大字面量1143849B仍派生,刀五障碍未消失;族声明维护纪律:shared字面量增删定义名须同步decl,否则name_mismatch/declared_missing/ref_group计数先报且守卫回退;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 98998,
  "segment": "blocklist89-shared-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c中型组合续拆大字面量span段(muse99112裁②中型组合续拆,段89入账81312cf suite2388后派段90;未登记present族先拆后登不做,刀五删文本解析不做):probe现读(.tmp/blocklist90/probe90.py,基线81312cf,段89语料escape文本):单字面量emit点>=2000B共28个1106249B est5016条,http_client87209B/126片occ10 est1260,shared_json(probe||json||http_client)11642B/18片occ31 est558,task32612B/164片est492,der23556B/38片est456,io_time/http_server/proc est296-370;bounded增量选http中型组合http_client+http_server(49970B/74片occ5 est370)+shared_json=148821B/218片est2188,低于段87 shared界190818B/539片,三组multi名片0/paste宏0/未终止0/pp0,task/der/io_time/proc留后续刀;实施沿段85-87 piece_group机制扩组:逐定义拆片+发射时登记片span,emit_pieces登记器恢复(段89 shared升族后曾删除),名/判定/引用仍分类器派生不做族登记,checkpoint shadow(piece_cut=false)span覆盖/精确计数但判定unit/细条目/发射span仍分类器chunk span;shadow双跑全零差才切:语料span_covered60269->62457(+2188=shared_json18x21+json+client144x10+server74x5,与probe est逐条合),span_exact=span_covered62457,ws_diff/mismatch/missing/fallback全0,span_piece_covered0->2188,shadow期span_piece_from_source0/fam_aligned60269/fam_uncovered34337/fine_anchored78857不变,十一形44份+语料1452份md5合基线;切后三组条目verdict unit/细条目/发射span读源侧片登记,逐条目exact守卫回退(ws-diff/mismatch/缺片回退分类器并计数,pin合成守卫形证),span_piece_from_source2188,span_from_family60269不变;pin86/88记账机械同步(probe触发shared_json18片);读数分账:语料span_covered60269->62457/94606(63.7%->66.0%),未覆盖span34337->32149,fam_aligned60269/fam_uncovered34337/fine_anchored78857(83.4%)/fine_derived15749不变;本段只攻span,三组2188条名/判定/引用仍派生不冒认族登记;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线81312cf现读复核十一形四模式合段89 final(默认427630)+语料1452份md5合段89 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist90 7名净增7 suite2395/0/0分段定版(A1956=450x3+606,B426,尾13,非full;A1-A3/B/尾日志md5与段89同,A4含新pin7名全ok;A2首跑core_http_client_ws抖动1例+/tmp tmpfs满No space致复跑中断,清自有/tmp/ocaml_sci_*缓存并TMPDIR落.tmp后A2/A3复跑450/0日志md5合段89,如实披露);478默认扫首扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0定版未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log128->129;残差与下一刀待muse裁:①三组逐族登记(http_client115名/http_server68名/shared_json14名,名/判定/引用源侧化)或②续拆task/der/io_time/proc等中型字面量span(est492/456/370/296);未覆盖34337条名/判定/引用+span32149条+大字面量995028B仍派生,刀五障碍未消失;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99112,
  "segment": "blocklist90-http-combo-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c三组逐族登记段(muse99306裁①三组逐族登记,段90入账b4306ba suite2395 span66.0%后派段91;②续拆task/der/io_time/proc不做,刀五删文本解析不做):probe现读(.tmp/blocklist91/probe91.py,基线b4306ba,段90语料escape文本):shared_json11642B/18片occ31声明14名/63边/3 unnamed并集,http_server49970B/74片occ5声明68名/355边/6 unnamed,http_client87209B/126片occ10声明115名/605边/11 unnamed,合计197名/1023边est2188条(558+370+1260),全named droppable/root名0/multi名0/paste宏0/pp0/unnamed root/plain unit边0,与十族585名及三组间重叠0,变体sa_cx_jparse_value x2引用取并集(首变体多5条verdict-unit边);基线fam_aligned60269/fam_uncovered34337/fine_anchored78857(83.4%)/fine_derived15749/span_covered62457(66.0%)/span_piece2188/ref_fallback0/ref_closure_extra96;实施沿段83/84/88/89 family形状:源侧声明著于发射字面量旁,三组emit_family_pieces,片与span登记段90原样,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored/constpool保持登记前语义span仍计piece-group,无standalone piece group剩余emit_pieces登记器删除(分析路径保留合成守卫/未来拆片),pin86/88/90记账机械同步shadow语义;shadow双跑全零差才切:语料aligned60269->62457(+2188与probe est逐条合),uncovered34337->32149,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra96->251(+155=5边x31实例变体并集预期方向),判定/ref_from/anchored/span记账基线值,十一形44份+语料1452份md5合基线;切后三组条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool三组span内归属须经对齐覆盖;pin86/88/90记账机械同步(span_piece pin90程序218->0/probe触发shared_json处18->0);读数分账:语料fam_aligned60269->62457/94606(66.0%),fam_uncovered34337->32149,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family=62457,span_covered62457不变span_piece_covered2188->0,fine_anchored78857(83.4%)->81045(85.7%),fine_derived15749->13561;三组2188条名/判定/引用本段真正源侧化,span段90已源侧化本段只改记账归属(piece->family),未覆盖32149条名/判定/引用/span仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线b4306ba现读复核十一形四模式合段90 final(默认427630)+语料1452份md5合段90 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist91 7名净增7 suite2402/0/0分段定版(A1963=450x3+613,B426,尾13,非full;pin先经A4单独跑613/0含新pin7名全ok);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b(段83/88/89/91同例)串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log129->130;残差与下一刀待muse裁:②续拆task/der/io_time/proc等中型字面量span(est492/456/370/296,task带paste宏+未终止片1,io_time/proc pp片多拆前须probe复核)或未登记present族先拆片后登记;未覆盖32149条名/判定/引用/span+大字面量995028B仍派生,刀五障碍未消失;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99306,
  "segment": "blocklist91-http-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c task/der/io_time/proc中型字面量续拆span段(muse99421裁②续拆task/der/io_time/proc先大后小,段91入账4bd0b547 suite2402后派段92;逐族登记不做,刀五删文本解析不做):probe现读(.tmp/blocklist92/probe92.py,基线4bd0b547,段91语料escape文本):单字面量emit点>=2000B共25个957428B est2828;task32612B/164片occ语料3/十一形3 est492(named87/unnamed77,pp62,multi0,paste宏3片,未终止末片1=SA_CX_TK_WRAP调用尾),der23556B/38片occ12 est456(named36/unnamed2,pp0),io_time11619B/74片occ5 est370(named17/unnamed57,pp54),proc21496B/74片occ4 est296(named24/unnamed50,pp32),合计89283B/350片est1614;基线span_covered62457/94606(66.0%)/span_piece0/fam_aligned62457/fam_uncovered32149/fine_anchored81045(85.7%)/fine_derived13561/ref_fallback0,大字面量残差995028B;实施沿段85-87/90 piece_group机制:四组逐定义拆片+emit_pieces登记器恢复(段91三组升族后曾删除),名/判定/引用仍分类器派生不做族登记,checkpoint shadow(piece_cut=false)span覆盖/精确计数但判定/细条目/发射span仍分类器chunk span;首轮shadow字节零差但span mismatch75语料/25每task形(span_covered64134/span_piece1677非probe est1614/exact64059/ws_diff/missing/fallback0)根因查明:真分类器shrink_analyze段77把paste宏调用SA_CX_TK_WRAP1/2/3逐调用切chunk(止于右括号),probe复刻gen_refs缺此规则把调用串与后随定义合并(164片vs185 chunk/occ,der/io_time/proc已exact);checkpoint修正task尾四片按调用边界再拆164->185片(join断言字节等价,末调用片带尾换行fp_core_stop切),重跑shadow全零差才切:语料span_covered62457->64134(+1677=task185x3+der38x12+io_time74x5+proc74x4),span_piece_covered0->1677,exact=covered,ws_diff/mismatch/missing/fallback全0,十一形task三形piece185 exact,字节十一形44份+语料1452份md5合基线;切后四组条目verdict unit/细条目/发射span读源侧片登记,逐条目exact守卫回退(ws-diff/mismatch/缺片回退分类器计数不静默错剪),span_piece_from_source1677,span_from_family62457不变;读数分账:语料span_covered62457(66.0%)->64134/94606(67.8%),未覆盖span32149->30472,fam_aligned62457/fam_uncovered32149/fine_anchored81045(85.7%)/fine_derived13561/ref_fallback0不变;本段只攻span,四组1677条名/判定/引用仍派生不冒认族登记或刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线4bd0b547现读复核十一形四模式合段91 final(默认427630)+语料1452份md5合段91 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist92 7名净增7 suite2409/0/0分段定版(A1970=450x3+620,B426,尾13,非full;pin先经A4单独跑620/0含新pin7名全ok,四组全触发piece371);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b(段83/88/89/91/92同例)串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log130->131;残差与下一刀待muse裁:四组逐族登记(task/der/io_time/proc名/判定/引用源侧化,沿段83/84/88/89/91 family形状,task paste宏调用名合成须probe)或续拆crypto/env等中型字面量span(est256/256)或未登记present族先拆片后登记;未覆盖32149条名/判定/引用+未覆盖span30472条+大字面量995028-89283=905745B仍派生,刀五障碍未消失;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99421,
  "segment": "blocklist92-task-der-io-time-proc-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c四组逐族登记段(muse99506段92入账6ebd7a64 span67.8%后裁四组逐族登记;续拆crypto/env不做,刀五删文本解析不做):probe现读(.tmp/blocklist93/probe93.py,基线6ebd7a6,完整复刻shrink_analyze分类器含段77 paste宏,段92语料escape文本):der23556B/38片occ12声明36名/178边/2 unnamed并集,io_time11619B/74片occ5声明17名/82边/1 unnamed,task32612B/185片occ3(十一形3)声明81名/453边/13 unnamed,proc21496B/74片occ4声明24名/135边/1 unnamed,合计158名/848边est1677条(456+370+555+296,named940/unnamed737),全named droppable/root名0/unnamed root,与十三族782名及四组间重叠0,plain unit边proc sa_cx_proc_id_field->_getpid与task unnamed并集_getpid均已声明,无其他非sa_/SA_边;task paste宏先probe再登记(段92披露):22个SA_CX_TK_WRAP1/2/3调用片各定义合成对sa_cx_tk_<name>+sa_cx_tk_<name>_impl且droppable(段77规则,any_fallback假),两合成名均可源侧如实声明droppable,调用引用(合成对/宏名/参数类型)并入两行,_impl另有显式定义片/wrapper另有原型片,49个变体名(sa_cx_tk_tls x3余x2)引用取并集,无组需部分登记;基线fam_aligned62457/fam_uncovered32149/fine_anchored81045(85.7%)/fine_derived13561/span_covered64134(67.8%)/span_piece1677/ref_fallback0/ref_closure_extra251;实施沿段83/84/88/89/91 family形状:源侧声明著于发射字面量旁,四组emit_family_pieces,片与span登记段92原样,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored/constpool保持登记前语义span仍计piece-group,无standalone piece group剩余emit_pieces登记器删除(分析路径保留合成守卫/未来拆片),pin92记账机械同步shadow语义;shadow双跑全零差才切:语料aligned62457->64134(+1677与probe est逐条合,named+940/unnamed+737),uncovered32149->30472,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra251->1031(+780=260/task实例x3,task变体/unnamed并集预期方向,probe估181仅已知unit集低估全文本unit集),判定/ref_from/anchored/span记账基线值,十一形44份+语料1452份md5合基线;切后四组条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool四组span内归属须经对齐覆盖;pin92记账机械同步(span_piece pin92程序371->0);读数分账:语料fam_aligned62457->64134/94606(67.8%),fam_uncovered32149->30472,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family=64134,span_covered64134不变span_piece_covered1677->0,fine_anchored81045(85.7%)->82160(86.8%),fine_derived13561->12446;四组1677条名/判定/引用本段真正源侧化,span段92已源侧化本段只改记账归属(piece->family),未覆盖30472条名/判定/引用/span仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线6ebd7a6现读复核十一形四模式合段92 final(默认427630)+语料1452份md5合段92 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),REPORT只读不影响字节;pin blocklist93 7名净增7 suite2416/0/0分段定版(A1977=450x3+627,B426,尾13,非full;pin先经A4单独跑627/0含新pin7名全ok;A2首跑emit_c core_http_client抖动449/1干净复跑450/0日志与段92逐字节同,A1/A3/B/尾日志亦与段92逐字节同);478默认扫首扫match344/mismatch1/emit_reject115/match_stub5/stub_surface3/timeout10静默1,抖动例f69b45d083 clock_gettime(fails=1计时敏感)串行复跑interp/build-c/cc/C三轮rc0输出等fails=0,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log131->132;残差与下一刀待muse裁:续拆crypto/env等中型字面量span(段92 probe est256/256,拆前须probe复核)后逐族登记,或未登记present族先拆片后登记;未覆盖30472条名/判定/引用/span+大字面量905745B仍派生,刀五障碍未消失;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99506,
  "segment": "blocklist93-task-der-io-time-proc-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "接口段emit_c识别capability-contract metadata(muse99621 seg93入账后按99565裁定插接口段pin3f4637f严格校验畸形响亮拒;其后手写C int64/fptosi溢出探针与block-list链本段不做):pin形状现读(origin/bear-ocaml-asm=3f4637f05389c8d94f85518df447669f945196ef只fetch读形状未合并未rebase未改pin):contract <id> cap_fs|cap_net|fails line <n>注册行,handle fails=<kinds> from contract:<id>:<n>|entry_policy释放行,<dst> = assume_cap cap_fs|cap_net from contract:<id>:<n>根授权(无entry_policy形裸行非法),函数头-> T fails <kinds>后缀(T单token可带!或cap_fs(i64) nominal),kinds为none单独或io/net/oom/parse/arith/unknown逗号表(pin允许重复,none,io/空表/尾逗号非法);pin语义flattener严格校验后contract/handle/头后缀no-op,assume_cap绑字面量0,畸形trap ForbiddenSyntax,语义执法(持有证据链/线性)留SLA前端与BEAR checker;fail-before(基线c6345f1,.tmp/cap94/probe.py):合法组合样本rc=1 unrecognized contract行,fallible头-> i64! fails arith rc=1 UnsupportedType,去metadata等价样本rc=0生成C md5 46e00aba9865320b869a327c8f9b9f62,畸形23例(contract5/handle7/assume6/头5)基线全rc=1但为通用消息无metadata专用口径,十一形44份基线md5合段93 final(默认427630);实施点选flattener(SA文本入口emit_c/interp/asm共用)逐字镜像pin校验器与拦截位置(contract在classify_direct,handle在classify_line折叠前,assume_cap在classify_assignment,头后缀在parse_header fallible剥离前),不新发明形状不放宽不收紧,只在emit_c预扫会使build-c与check/interp口径分叉且与pin不合故不选;语料兼容修正(披露与pin的偏差):首版handle拦截过宽,语料cee37e521d httpsse_src寄存器名handle(handle = load hslot+0)被误判畸形handle metadata,with-C 363->362,收窄为handle仅第二token为fails=...时拦截,assume_cap仅多token rhs拦截,畸形metadata仍响亮trap,其余handle行按既有口径拒,cee37e521d默认C md5回段93值07ce52bd;pin flattener拦截更宽,语料字节等价/无回归要求优先,偏差如实登记;另pin样本keyword_register_compat首形x = assume_cap移动寄存器致!assume_cap双释放UseAfterMove(A4 634/1唯一FAIL),样本修正为语料handle=load形经x单释放,CLI check OK后提交,修正后A4全量复跑635/0;等价证据:合法样本rc=0生成C md5 46e00aba与去metadata等价样本逐字节同(默认与escape两模式,escape md5 ad2ddc8d两样本同),interp run42,畸形23例全rc=1 ForbiddenSyntax带metadata专用消息(裸assume_cap为unrecognized line响亮拒);十一形四模式44份md5与段93基线逐份同(默认427630,final与收尾verify重跑两轮同,SA_EMIT_C_BLOCKLIST=0逃生十一形四模式md5亦同基线),语料363例四模式1452份md5与段93 final逐份同(final与verify两轮,总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),metadata no-op不改变生成C,零差;双跑汇总blocks4083/units97677/chunks97681/coarse94606/gap0/text_only0/list_only0/ws393/22/name_mismatch1例29755ec96b(const_fill constructor文本名__attribute__伪影段79登记延续)/drop_mismatch0/ambig403chunk/10694字节,fam_aligned64134/fam_uncovered30472/span_covered64134(67.8%)/fine_anchored82160(86.8%)全不变;pin cap94 8名(legal_byte_eq_stripped/legal_run42/malformed_contract/malformed_handle/malformed_assume_cap/malformed_header_fails/kinds_grammar_legal/keyword_register_compat)净增8 suite2424/0/0分段定版(A1985=450x3+635,B426,尾13,非full;A1-A3日志631行md5 9d453a81/1ffaca1d/234c347d与段93逐字节同,A4 816行md5 ac1b36a7含cap94 8名全ok,B 428行md5 c6cf2b7d与段93同,尾15行md5 e8e34230与段93同);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时(C rc0,段93该例match)串行复跑interp/build-c/cc/C三轮rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log132->133;残差与下一刀待muse派:语义执法(contract id与注册行对应/kinds子集/token线性)pin flattener亦不查本段同不查属BEAR checker面,多token返回类型带fails后缀pin判畸形本段同判,handle/assume_cap拦截收窄与pin的偏差如上登记;下一刀手写C int64/fptosi溢出探针再block-list链待muse派,刀五删文本解析未做fam_uncovered30472条仍派生;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99621,
  "segment": "cap94-capability-contract-metadata",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "测量/清单段extern差集逐名带签名+hello墙钟(komodo99634 C/WASM协调单请报emit_c现状/hello量级SA->C编译时间产物大小运行结果/共享契约缺口extern差集逐名带签名真实墙钟不用估算,muse99770裁段94后插extern差集+hello墙钟再int64探针;int64/fptosi探针与块清单链本段不做):口径(PROBE-ruili-c-extern95-hello-wallclock-20261227.md checkpoint71c159e unproven先落盘):宇宙U=语料363例(478中build-c成功363含examples三例)+十一形SA的@extern声明名并集(distinct TU371=360+11重叠披露),集A同批TU escape模式(--shrink=0 --constpool=0未剪枝)生成C逐名提取slot-ABI签名块/SA_CORE_LINK定义头/SA_WEAK弱桩头/static builtin头/plain extern原型,集B=A中有定义者+lib/emit_c.ml源侧四名单(core/libc/builtin/math_direct保序配对,家族子名单为core子集),集C差集三类(引用未定义/定义未引用/签名不一致),集D=BEAR pin 3f4637f05389c8d94f85518df447669f945196ef docs/SAI_SIGNATURES.tsv对账(只读git show未合并未改pin);读数(tools/extern95_probe.py入仓可复跑,清单extern95-diff-20261227.jsonl 1583行md5 0282822e逐名一行含SA签名/C签名/pin签名/分类/差集标记):U=561,集A core_weak336/weak_stub67/builtin_static2(sa_print_bytes+_getpid static forwarder)/no_def156,混合类0,同名多C签名0,slot签名块与core定义头逐名等,plain extern原型83名;源侧core1214/libc172/builtin8/math_direct20并集1414四集互斥;U按源侧core336/libc157/builtin1/名单外67(=weak_stub全集,声明后只有弱桩无真实现);差集:引用未定义156全在libc名单内(头文件声明+链接期libc解析,预期),名单外真缺口0;定义未引用(源侧可提供语料未声明)920=core878/math_direct20/libc15/builtin7(其C签名声明时按SA声明生成,清单注明无C签名);签名不一致:同名多SA签名25名(多为libc宽窄声明变体如memcmp/strlen/printf),C侧0;pin对账:pin表1415行,U中397名在pin/164不在(多libc名pin表未收+thr/modstate8+missing/test假名3),pin不在源侧166名(weak-stub-only面:mysql/pg/quic/http3/ts/keyring/unix/signal等,外部runtime须强符号覆盖否则弱桩响亮报unimplemented),源侧不在pin165名(libc157+core8 thr/modstate),U交pin签名:pin表no-sai8名(free/malloc/memcmp/strlen/sa_fd_write/sa_last_errno/sa_signal_pending/sa_time_cpu_ns),文本差但类型同51名(参数名/cap标记差),类型差47名(handle u64对ptr/返回u64对ptr/窄整对i64槽/Fd(i32) nominal对i32/fallible!对无,slot ABI下多为同宽,清单逐名列);hello墙钟(examples/hello.sa 254B,预热1轮丢弃+11轮x两组,AMD EPYC 9D25 4核VM,cc13.3.0,loadavg约0.1/0.3/0.7):build-c中位23.8/20.9ms(全距20.2-32.2/19.8-33.0),cc -std=c99 -O1中位137.9/134.6ms(129.3-185.7/130.4-204.5),cc -O2中位183.4/182.9ms,运行中位0.78/0.86ms(进程启动含),生成C 35049B md5 c522e7de,二进制-O1 21728B/-O2 21512B,输出hello, saasm rc0;ococ量级未测(ococ用户暂停且hello pipeline held,不冒认);等价证据(零emit语义变更):十一形四模式44份md5与段94 final逐份同(默认427630,双跑report与段94逐项等),语料363例四模式1452份md5与段94逐份同(总量逃生32383311/shrink_only17618702/pool_only32378749/默认17615524),双跑汇总blocks4083/units97677/chunks97681/fam_aligned64134/fam_uncovered30472/span_covered64134(67.8%)/fine_anchored82160(86.8%)/name_mismatch1例29755ec96b全不变;suite2424/0/0分段定版(A1985=450x3+635,B426,尾13,非full;A1-A4/B/尾日志与段94逐字节同md5 9d453a81/1ffaca1d/234c347d/ac1b36a7/c6cf2b7d/e8e34230;外层timeout540中途杀A3一次test文件还原后SEG_ONLY分段补跑,A4首跑被runtime重启打断还原重跑,均披露);478首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑三轮rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log133->134;残差与下一刀待muse派:weak-stub-only 166名(pin面)与语料已声明67名是共享契约真缺口,补真实现或外部runtime覆盖待裁,不自派;pin类型差47名(handle/返回u64对ptr等)与BEAR对齐口径待沟通,不顺手改声明;下一刀int64/fptosi溢出探针再block-list链待muse派,刀五删文本解析未做fam_uncovered30472条仍派生;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 99770,
  "segment": "extern95-extern-diff-hello-wallclock",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "手写C int64/fptosi溢出探针+两守卫(muse99881段95入账fde48358段96继续47类型差待BEAR;序链99621 metadata后手写C int64/fptosi溢出探针再block-list链,本段只做探针,47类型差待BEAR不做,块清单链不做):口径(PROBE-ruili-c-overflow96-int64-fptosi-20261227.md checkpoint35325e4 unproven先落盘):已钉语义不重开(uint64 slot模2^64显式wrap不靠-fwrapv全仓grep=0,移位&63,INT64_MIN/-1守卫,除零panic100,BEAR已确认SA模wrap与解释器一致);攻手写面三类emit_c内嵌手写core runtime C的int64_t局部运算溢出UB/double->int64 fptosi超范围NaN cast UB/负数算术右移与超范围cast implementation-defined面;探针(tools/overflow96_probe.py入仓可复跑,清单overflow96-points-20261227.jsonl 4347行逐点行号/分类/摘录,分母=lib/emit_c.ml引号串手写core C 1556块41488 C行候选4347行+生成模板10,排除OCaml代码/名单/注释/串字面量/非命名emit一行串/test源,变量类型按chunk内声明追踪,模式分类非语义证明,同函数前置有界检查不识别除fptosi回看8行):bare-int64-arith562(其中bounded-hint270)/compound68/incdec189/lshift64 1/guarded10/fptosi-guarded3/fptosi-unguarded19/impl-defined cast u64->i64 239/rshift64 23/uint64-slot-arith1376/decl-mention1847/gen模板10;实证:生成Op_fptosi裸(int64_t)double cast为真UB点(修前UBSan float-cast-overflow触发1e30/nan outside range of long,生成C -O2 NaN得0与解释器Int64.of_float/ASM cvttsd2si的INT64_MIN分叉);手写sa_cx_fs_floor_d裸cast同形(floor_d(1e30)得-9.22337e18/floor_d(nan)得0);slot面实跑守卫在位(INT64_MIN/-1 sdiv得INT64_MIN/srem得0,add/mul wrap,shl64得1/ashr65得-8,除零PANIC code100 rc228);负数>>与(int64)umax得-4/-1为gcc/clang impl-defined登记不改;修复克制两点(12d9ae2):Op_fptosi内联范围守卫(x>=-9223372036854775808.0且x<9223372036854775808.0才cast否则INT64_MIN,fa为纯sa_f64(reg)三次求值无副作用,不加preamble helper;fptosi非模wrap语义,守卫复刻cvttsd2si/Int64.of_float的INT64_MIN,与钉语义不冲突)+sa_cx_fs_floor_d同形守卫(超范围/NaN/inf时floor为恒等直接返x,调用方传stat times);pin 3项overflow96 fptosi_guard_emit/fptosi_run_int64min/slot_wrap_run;修后生成fptosi/slot样例UBSan(undefined+float-cast-overflow)与-O2均rc0,div0 panic100 rc228;字节面:十一形四模式44份md5与段95逐份同(默认427630,双跑report逐项等,形状无fptosi/fs_floor保留点);语料363例四模式1452份对段95差异仅fs_floor_d守卫+217B/份(escape/pool_only各32例,default/shrink_only各6例open/link/mkdir/mkfifo/chown/fchown,逐份diff核只有守卫文本;语料无fptosi站点),总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826;双跑汇总blocks4083/units97677/chunks97681/fam_aligned64134/fam_uncovered30472/span_covered64134/fine_anchored82160/name_mismatch1例29755ec96b全不变;验证:suite分段定版2427/0/0非full如实披露(A1988=450x3+638含pin3,B426,尾13;a1/a2/b/tail日志md5与段95同,a3首跑被中断8行残留变体还原后补跑450/0/0,a4含pin3 ok;判红看失败名无FAIL);478全扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑三轮rc0输出等,定版match345/mismatch0/timeout10静默0未解释0与段95合;entries/candidates/tombstones 23/0/18不变(守卫面无登记条目退役),change_log134->135;残差登记不自派:bare-int64类819行(arith562+compound68+incdec189)多为有界量(日期/长度/计数/循环下标)模式分类未逐点语义证明,跨行类型追踪与逐点有界证明不在本段;fptosi-unguarded余18行(timeval timeout/wait秒数double->long cast 11行,fs_floor_d结果cast 7行守卫后仍超大stat time理论UB但实际有界)待裁是否同形守卫;impl-defined面239+23行登记(gcc/clang二补wrap/算术右移,C23已定义cast)不全量改;47类型差待BEAR,块清单链待派,刀五删文本解析未做,held/SAB未动,suite full未跑分段定版如上",
  "ruling_relay": 99881,
  "segment": "overflow96-int64-fptosi-probe",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c crypto/env中型字面量续拆span段(muse100056段96入账96f98b92段97继续回块清单链,47类型差待BEAR不做;段93残差下一刀①续拆crypto/env span,逐族登记不做,刀五删文本解析不做):probe现读(.tmp/blocklist97/probe97.py,基线96f98b92,段96语料escape文本):单字面量emit点>=2000B共21个868145B est1214;crypto50909B/64片occ语料4/十一形0 est256(named63/unnamed1,pp0,multi0,paste无,未终止0),env23473B/64片occ4 est256(named46/unnamed18,pp8,multi0,paste无,未终止0),合计74382B/128片est512,低于段92四组89283B/371与段90 http组合148821B/218一刀bounded;基线span_covered64134/94606(67.8%)/span_piece0/fam_aligned64134/fam_uncovered30472/fine_anchored82160(86.8%)/fine_derived12446/ref_fallback0,大字面量残差868145B;实施沿段85-87/90/92 piece_group机制:两组逐定义拆片+emit_pieces登记器恢复(段93四组升族后曾删除),名/判定/引用仍分类器派生不做族登记,checkpoint shadow(piece_cut=false)span覆盖/精确计数但判定/细条目/发射span仍分类器chunk span;shadow双跑首轮全零差才切:语料span_covered64134->64646(+512=crypto64x4+env64x4与probe est逐条合),span_piece_covered0->512,exact=covered64646,ws_diff/mismatch/missing/fallback全0,十一形occ0 span不变,字节十一形44份+语料1452份md5合基线;切后两组条目verdict unit/细条目/发射span读源侧片登记,逐条目exact守卫回退(ws-diff/mismatch/缺片回退分类器计数不静默错剪),span_piece_from_source512,span_from_family64134不变;读数分账:语料span_covered64134(67.8%)->64646/94606(68.3%),未覆盖span30472->29960,fam_aligned64134/fam_uncovered30472/fine_anchored82160(86.8%)/fine_derived12446/ref_fallback0不变;本段只攻span,两组512条名/判定/引用仍派生不冒认族登记或刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线96f98b92现读复核十一形四模式合段96 final(默认427630)+语料1452份md5合段96 final总量,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist97 7名净增7 suite2434/0/0分段定版(A1995=450x3+645,B426,尾13,非full;pin先经A4单独跑645/0含新pin7名全ok,两组全触发piece128=64+64;过程披露A1-A3合跑外层570s超时截断A3且test变体残留,git还原pin版后A3单独复跑450/0定版);478默认扫首扫即match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0未解释0,无抖动复跑;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log135->136;残差与下一刀待muse裁:crypto/env逐族登记(名/判定/引用源侧化,沿段83/84/88/89/91/93 family形状)或续拆ecdsa/ed/od1/mem等中型字面量span(est140/116/105/104,拆前probe复核)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖30472条名/判定/引用+未覆盖span29960条+大字面量868145-74382=793763B仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100056,
  "segment": "blocklist97-crypto-env-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c ecdsa/ed/od1/mem中型字面量续拆span段(muse100171段97入账99d27b1e段98续拆span;段97残差下一刀②续拆ecdsa/ed/od1/mem span,①crypto/env逐族登记本段不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist98/probe98.py,基线99d27b1e,现抓语料escape文本):单字面量emit点>=2000B共19个793763B est702;ecdsa18554B/28片occ语料5/十一形0 est140(named26/unnamed2,pp0,multi0,paste无,未终止0),ed15762B/29片occ4 est116(named27/unnamed2,pp0,multi0,paste无,未终止0),od1 23409B/35片occ3 est105(named33/unnamed2,pp0,multi0,paste无,未终止0),mem10384B/26片occ4 est104(named25/unnamed1,pp0,multi0,paste无,未终止0),合计68109B/118片est465,量级同段97 74382B/128片est512一刀bounded先大后小;基线span_covered64646/94606(68.3%)/span_piece512/fam_aligned64134/fam_uncovered30472/fine_anchored82160(86.8%)/fine_derived12446/ref_fallback0,大字面量残差793763B;实施沿段85-87/90/92/97 piece_group机制:四组逐定义拆片+emit_pieces登记,名/判定/引用仍分类器派生不做族登记,checkpoint shadow(piece_cut=false)span覆盖/精确计数但判定/细条目/发射span仍分类器chunk span;shadow双跑首轮全零差才切:语料span_covered64646->65111(+465=ecdsa28x5+ed29x4+od1 35x3+mem26x4与probe est逐条合),span_piece_covered512->977,exact=covered65111,ws_diff/mismatch/missing/fallback全0,十一形occ0 span不变,字节十一形44份+语料1452份md5合基线;切后四组条目verdict unit/细条目/发射span读源侧片登记,逐条目exact守卫回退(ws-diff/mismatch/缺片回退分类器计数不静默错剪),span_piece_from_source977,span_from_family64134不变;读数分账:语料span_covered64646(68.3%)->65111/94606(68.8%),未覆盖span29960->29495,fam_aligned64134/fam_uncovered30472/fine_anchored82160(86.8%)/fine_derived12446/ref_fallback0不变;本段只攻span,四组465条名/判定/引用仍派生不冒认族登记或刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线99d27b1e现读复核十一形四模式合段97 final(默认427630)+语料1452份md5合段97 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist98 7名净增7 suite2441/0/0分段定版(A2002=450x3+652,B426,尾13,非full;pin先经A4单独跑652/0含新pin7名全ok,四组全触发piece118=28+29+35+26 covered415;A1-A3/B/尾日志与段97逐字节同;过程披露A2首跑447/3 http_client三名code1 err抖动,单独复跑450/0定版且日志与段97逐字节同);478默认扫首扫即match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0未解释0,无抖动复跑;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log136->137;残差与下一刀待muse裁:crypto/env逐族登记(名/判定/引用源侧化,沿段83/84/88/89/91/93 family形状)或续拆rsa/core2/fe等中型字面量span(est78/61/60,拆前probe复核)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖30472条名/判定/引用+未覆盖span29495条+大字面量793763-68109=725654B仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100171,
  "segment": "blocklist98-ecdsa-ed-od1-mem-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c crypto/env逐族登记段(muse100259段98入账,下一刀①crypto/env登记段99继续;②续拆rsa/core2/fe span不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist99/probe99.py,基线6bd6194,完整复刻shrink_analyze分类器,段98语料escape文本):crypto50909B/64片occ语料4/十一形0声明63名/280边/1 unnamed并集(named63/unnamed1,pp0,multi0,paste无,未终止0,变体0),env23473B/64片occ4/0声明46名/211边/5 unnamed(named46/unnamed18,pp8普通chunk,multi0,paste无,未终止0,变体0),合计109名/491边est512条(256+256,named436/unnamed76),全named droppable/root名0/unnamed root,plain unit边(main/sys_argc/_getpid)与非sa_/SA_边皆0,与十七族940名及两组间重叠0,closure_extra估0,无合成名/重叠意外两组全可如实声明;基线fam_aligned64134/fam_uncovered30472/fine_anchored82160(86.8%)/fine_derived12446/span_covered65111/94606(68.8%)/span_piece977/ref_fallback0/ref_closure_extra1031;实施沿段83/84/88/89/91/93 family形状:源侧声明著于发射字面量旁,两组emit_family_pieces,片与span登记段97原样,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored/constpool保持登记前语义span仍计piece-group,ecdsa/ed/od1/mem piece组仍standalone emit_pieces登记器保留,pin97记账机械同步shadow语义;shadow双跑全零差才切:语料aligned64134->64646(+512=crypto64x4+env64x4与probe est逐条合,named+436/unnamed+76),uncovered30472->29960,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra1031不变(probe估0),判定/ref_from/anchored/span记账基线值,十一形44份+语料1452份md5合基线;切后两组条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool两组span内归属须经对齐覆盖;pin97记账机械同步(span_piece pin97程序128->0);读数分账:语料fam_aligned64134->64646/94606(68.3%),fam_uncovered30472->29960,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family=64646,span_covered65111/94606(68.8%)不变span_piece_covered977->465(ecdsa/ed/od1/mem余),fine_anchored82160(86.8%)->82644(87.4%),fine_derived12446->11962;两组512条名/判定/引用本段真正源侧化,span段97已源侧化本段只改记账归属(piece->family),未覆盖29960条名/判定/引用/span仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线6bd6194现读复核十一形四模式合段98 final(默认427630)+语料1452份md5合段98 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist99 7名净增7 suite2448/0/0分段定版(A2009=450x3+659,B426,尾13,非full;pin先经A4单独跑659/0含新pin7名全ok,pin程序两组全触发aligned=entries=328 closure_extra0;A1-A3/B/尾日志与段98逐字节同,无抖动);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log137->138;残差与下一刀待muse裁:ecdsa/ed/od1/mem逐族登记(四组named26/27/33/25,unnamed2/2/2/1,est465,沿本段形状)或续拆rsa/core2/fe等中型字面量span(段98 probe est78/61/60,拆前probe复核)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖29960条名/判定/引用+未覆盖span29495条+大字面量725654B仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100259,
  "segment": "blocklist99-crypto-env-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c ecdsa/ed/od1/mem逐族登记段(muse100339段99入账,下一刀①ecdsa/ed/od1/mem登记段100继续;②续拆rsa/core2/fe span不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist100/probe100.py,基线713832f,完整复刻shrink_analyze分类器,段99语料escape文本):ed15762B/29片occ语料4/十一形0声明27名/164边/3 unnamed并集(named27/unnamed2,pp0,multi0,paste无,未终止0,变体0),ecdsa18554B/28片occ5/0声明26名/166边/3 unnamed(named26/unnamed2),od123409B/35片occ3/0声明33名/157边/2 unnamed(named33/unnamed2),mem10384B/26片occ4/0声明25名/141边/1 unnamed(named25/unnamed1),合计111名/628边est465条(116+140+105+104,named437/unnamed28),全named droppable/root名0/unnamed root,plain unit边(main/sys_argc/_getpid)与非sa_/SA_边皆0,与十九族1049名及四组间重叠0,closure_extra估0,无合成名/重叠意外四组全可如实声明;基线fam_aligned64646/fam_uncovered29960/fine_anchored82644(87.4%)/fine_derived11962/span_covered65111/94606(68.8%)/span_piece465/ref_fallback0/ref_closure_extra1031;实施沿段83/84/88/89/91/93/99 family形状:源侧声明著于发射字面量旁,四组emit_family_pieces,片与span登记段98原样,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored/constpool保持登记前语义span仍计piece-group,四组为最后standalone piece组,emit_pieces登记器照段93先例移除(piece组分析面保留合成守卫),pin98记账机械同步shadow语义;shadow双跑全零差才切:语料aligned64646->65111(+465=ed29x4+ecdsa28x5+od135x3+mem26x4与probe est逐条合,named+437/unnamed+28),uncovered29960->29495,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra1031不变(probe估0),判定/ref_from/anchored/span记账基线值,十一形44份+语料1452份md5合基线;切后四组条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool四组span内归属须经对齐覆盖;pin98记账机械同步(span_piece pin98程序118->0);读数分账:语料fam_aligned64646->65111/94606(68.8%),fam_uncovered29960->29495,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family=65111,span_covered65111/94606(68.8%)不变span_piece_covered465->0(piece组清零),fine_anchored82644(87.4%)->83109(87.8%),fine_derived11962->11497;四组465条名/判定/引用本段真正源侧化,span段98已源侧化本段只改记账归属(piece->family),未覆盖29495条名/判定/引用/span仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:改前基线713832f现读复核十一形四模式合段99 final(默认427630)+语料1452份md5合段99 final,shadow/切后/HEAD final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist100 7名净增7 suite2455/0/0分段定版(A2016=450x3+666,B426,尾13,非full;pin先经A4单独跑666/0含新pin7名全ok,pin程序四组全触发aligned=entries=415 closure_extra5为既有族四组贡献0;A1-A3/B/尾日志与段99逐字节同,无抖动);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log138->139;残差与下一刀待muse裁:续拆rsa/core2/fe等中型字面量span(段98 probe est78/61/60,拆前probe复核,拆后逐族登记)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖29495条名/判定/引用/span+大字面量仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100339,
  "segment": "blocklist100-ecdsa-ed-od1-mem-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c rsa/core2/fe续拆span段(muse100404段100入账,下一刀①续拆rsa/core2/fe span段101继续;②未登记present族先拆后登不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist101/probe101.py,基线e484e9a,语料escape文本):单字面量emit点>=2000B共15点725654B est237;rsa10548B/13片occ语料6/十一形0 est78(named12/unnamed1,pp1,multi0,paste无,未终止0),core2 47179B/61片occ1/0 est61(named52/unnamed9,pp6,multi0),fe(ed||ecdsa field core)2803B/10片occ6/0 est60(named9/unnamed1,pp0),合计60530B/84片est199合段98 probe est78/61/60;基线span_covered65111/94606(68.8%)/span_piece0/fam_aligned65111/fam_uncovered29495/fine_anchored83109(87.8%)/ref_fallback0,十一形44份+语料1452份md5合段100 final;实施沿段90/92/97/98 piece_group形状:三组逐定义拆片,emit_pieces登记器段100移除后同形复置,checkpoint shadow(piece_cut=false)span覆盖/精确计数但判定/发射span不动,shadow全零差才切默认带逐条目exact守卫回退;shadow双跑全零差:语料span_covered65111->65310(+199=rsa13x6+core2 61x1+fe10x6与probe est逐条合),span_exact=span_covered,ws_diff/mismatch/missing/fallback全0,span_piece_covered199且piece_from_source0(未切),fam/fine/ref记账基线值,十一形44份+语料1452份md5合基线;切后三组条目verdict unit/细条目/发射span读源侧片登记(exact守卫,ws-diff/mismatch/缺片回退分类器计数不静默错剪),span_piece_from_source199,span_from_family65111不变;pin97-100程序触发新组记账机械同步(pin97/99 crypto程序rsa13片covered328->341,pin98/100 ed/ecdsa程序fe10片covered415->425);读数分账:语料span_covered65111->65310/94606(68.8%->69.0%),span_piece_covered0->199,未覆盖span29495->29296;本段只攻span,199条名/判定/引用仍分类器派生,fam_aligned65111/fam_uncovered29495/fine_anchored83109(87.8%)/fine_derived11497/ref_fallback0/ref_closure_extra1031不变,不冒认族登记或刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:基线e484e9a现读十一形四模式合段100 final(默认427630)+语料1452份md5合段100 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist101 7名净增7 suite2462/0/0分段定版(A2023=450x3+673,B426,尾13,非full;pin先经A4单独跑673/0含新pin7名全ok,pin程序三组全触发84片covered313 exact;A1-A3/B/尾日志与段100逐字节同;A2首跑因runtime重启中断,test文件还原pin版后复跑450/0/0日志合段100,披露);478默认扫首扫即match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0未解释0,无抖动复跑;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log139->140;残差与下一刀待muse裁:rsa/core2/fe逐族登记(名/判定/引用源侧化,登记前probe引用表;rsa named12/unnamed1,core2 named52/unnamed9 pp6,fe named9/unnamed1)或续拆bcrypt/unicode/aes span(probe est15/15/8)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖29296条span+29495条名/判定/引用仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100404,
  "segment": "blocklist101-rsa-core2-fe-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c rsa/core2/fe逐族登记段(muse100498段101入账,段102选①逐族登记;②续拆bcrypt/unicode/aes span不做,③未登记present族先拆后登不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist102/probe102.py,基线3624355,完整复刻shrink_analyze分类器,段101语料escape文本):core2 47179B/61片occ语料1/十一形0声明52名/245边/3 unnamed并集(named52/unnamed9,pp6,multi0,paste无,未终止0,变体0),rsa10548B/13片occ6/0声明12名/58边/0 unnamed(named12/unnamed1,pp1),fe2803B/10片occ6/0声明9名/38边/1 unnamed(named9/unnamed1,pp0),合计73名/341边est199条(61+78+60,named178/unnamed21),全named droppable/root名0/unnamed root,plain unit边(main/sys_argc/_getpid)与非sa_/SA_边皆0,与二十三族1160名及三组间重叠0,closure_extra估0,无合成名/重叠意外三组全可如实声明;基线fam_aligned65111/fam_uncovered29495/fine_anchored83109(87.8%)/fine_derived11497/span_covered65310/94606(69.0%)/span_piece199/ref_fallback0/ref_closure_extra1031;实施沿段83/84/88/89/91/93/99/100 family形状:源侧声明著于发射字面量旁,三组emit_family_pieces,片与span登记段101原样,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored/constpool保持登记前语义span仍计piece-group,三组为最后standalone piece组,emit_pieces登记器照段93/100先例移除(piece组分析面保留合成守卫),pin97-101记账机械同步shadow语义;shadow双跑全零差才切:语料aligned65111->65310(+199=core2 61x1+rsa13x6+fe10x6与probe est逐条合,named+178/unnamed+21),uncovered29495->29296,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra1031不变(probe估0),判定/ref_from/anchored/span记账基线值,十一形44份+语料1452份md5合基线;切后三组条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool三组span内归属须经对齐覆盖;pin97-101记账机械同步(span_piece各程序13/10/13/10/84->0);读数分账:语料fam_aligned65111->65310/94606(69.0%),fam_uncovered29495->29296,fam_verdict_from_family=ref_covered=ref_from_family=span_from_family=65310,span_covered65310/94606(69.0%)不变span_piece_covered199->0(piece组清零),fine_anchored83109(87.8%)->83303(88.1%,实测+194),fine_derived11497->11303;三组199条名/判定/引用本段真正源侧化,span段101已源侧化本段只改记账归属(piece->family),未覆盖29296条名/判定/引用/span仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变,cp六向差0/cp_byte_eq全真;等价证据:基线3624355现读十一形四模式合段101 final(默认427630)+语料1452份md5合段101 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist102 7名净增7 suite2469/0/0分段定版(A2030=450x3+680,B426,尾13,非full;pin先经A4单独跑680/0含新pin7名全ok,pin程序三组全触发aligned=entries=313 closure_extra0;A1/A3/B/尾日志与段101逐字节同,A2首跑449/1 FAIL emit_c core_http_client抖动复跑450/0/0日志合段101,A4首跑676/4暴露pin97/98 span_piece_from_source json同步漏改已修正并入cut提交复跑680/0/0,均披露);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log140->141;残差与下一刀待muse裁:续拆bcrypt/unicode/aes span(probe est15/15/8,拆前probe复核,拆后逐族登记)或未登记present族(multipart/regex/json/toml/yaml/cookie/term语料occ0)先拆片后登记;未覆盖29296条名/判定/引用/span+大字面量仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100498,
  "segment": "blocklist102-rsa-core2-fe-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c未登记present族先拆后登记段(muse100593段102入账,段103选②未登记族先拆后登;①续拆bcrypt/unicode/aes span不做,47类型差待BEAR不做,刀五删文本解析不做):probe现读(.tmp/blocklist103/probe103.py+probe103b.py,基线612ef6d,完整复刻shrink_analyze分类器扫七族字面量,段102语料escape文本):multipart22521B/54片occ语料0/十一形0声明38名/180边/5 unnamed(named38/unnamed16,pp12),regex45491B/91片occ0/0声明75名/409边/35 unnamed(named77/unnamed14,pp0,paste宏SA_CX_RX_PUSH无paste调用),json50522B/85片occ0/0声明80名/445边/7 unnamed(named80/unnamed5),toml59044B/95片occ0/0声明87名/546边/7 unnamed(named88/unnamed7),yaml98647B/158片occ0/0声明133名/962边/16 unnamed(named141/unnamed17,pp1),cookie56736B/102片occ0/0声明94名/449边/7 unnamed(named94/unnamed8,pp1),term44506B/141片occ0/0声明62名/320边/10 unnamed(named62/unnamed79,pp57),合计377467B/726片569名/3311边/87 unnamed est0条(occ0逐族实测),全named droppable(580条)/root名0/unnamed root(146条)/multi0/未终止0,变体名11(前向声明+定义regex2/toml1/yaml8)声明一次引用并集,multipart unnamed并集带plain _getpid边,与二十六族1233名及七族间重叠0,closure_extra pin实例估122;余单字面量>=2000B:bcrypt/unicode/aes(①不做)+compress/js(occ0不在裁决);基线fam_aligned65310/fam_uncovered29296/fine_anchored83303(88.1%)/fine_derived11303/span_covered65310/94606(69.0%)/span_piece0/ref_fallback0/ref_closure_extra1031;pin七族全触发基线aligned719/uncovered803/anchored837/derived685/closure_extra8/escape647934B/default47283B;实施沿段83/84/88/89/91/93/99/100/102 family形状:七族字面量逐定义拆片+源侧声明著于发射字面量旁,emit_family_pieces,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored保持登记前语义span计piece-group,occ0使语料/十一形双跑对七族空转,pin双跑为真闸;shadow双跑全零差才切:pin aligned719->1445(+726 named+580/unnamed+146),uncovered803->77,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra8->115(probe估122实测+107),判定/ref_from/anchored基线值span_piece726,pin escape/default字节同基线,十一形44份+语料1452份md5合基线读数不变;切后七族条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool七族span内归属须经对齐覆盖;pin97-102程序不触发七族无记账同步;读数分账:pin fam_aligned719->1445,uncovered803->77,verdict_from=ref_covered=ref_from=span_from=span_covered=1445,span_piece726->0,fine_anchored837->1496(实测+659),fine_derived685->26;语料occ0读数全不变(aligned65310/uncovered29296/anchored83303/span65310);七族726条名/判定/引用/span本段真正源侧化,未覆盖29296条仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式+pin escape/default md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线612ef6d现读十一形四模式合段102 final(默认427630)+语料1452份md5合段102 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist103 7名净增7 suite2476/0/0分段定版(A2037=450x3+687,B426,尾13,非full;pin先经A4单独跑687/0含新pin7名全ok,pin程序七族全触发aligned1445/uncovered77 closure_extra115钉住,三十三族名两两不重叠1802;A1/A2/A3/B/尾日志与段102逐字节同,A4日志868行=段102 861+pin7);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log141->142;残差与下一刀待muse裁二选一:①续拆bcrypt/unicode/aes span(probe est15/15/8合计38,拆前probe复核,拆后逐族登记)或②compress/js未登记present族(8756B/18片+9734B/28片,语料occ0)先拆片后登记;未覆盖29296条名/判定/引用/span+余大字面量仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100593,
  "segment": "blocklist103-multipart-regex-json-toml-yaml-cookie-term-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c compress/js未登记present族先拆后登记段(muse100685段103入账060a1961 suite2476/0/0,段104选②compress/js未登记present族先拆后登;①续拆bcrypt/unicode/aes span不做,47类型差待BEAR不动,刀五删文本解析不做):probe现读(.tmp/blocklist104/probe104.py+probe104b.py,基线060a1961,完整复刻shrink_analyze分类器扫两族字面量,段103语料escape文本):compress8756B/18片occ语料0/十一形0声明17名/71边/1 unnamed(named17/unnamed1,pp0),js9734B/28片occ0/0声明23名/104边/5 unnamed(named23/unnamed5,pp0),合计18490B/46片40名/175边/6 unnamed est0条(occ0逐族实测,非照抄段103估算),全named droppable(40条)/root名0/unnamed root(6条)/multi0/未终止0/变体名0,无paste宏/plain边,与三十三族1802名及两族间重叠0,closure_extra pin实例估0;余单字面量>=2000B:bcrypt23635B/15片occ1/unicode235554B/15片occ1/aes9978B/8片occ1(①不做);基线fam_aligned65310/fam_uncovered29296/fine_anchored83303(88.1%)/fine_derived11303/span_covered65310/94606(69.0%)/span_piece0/ref_fallback0/ref_closure_extra1031;pin两族全触发基线aligned162/uncovered114/anchored208/derived68/closure_extra0/escape84056B/default10801B;实施沿段83/84/88/89/91/93/99/100/102/103 family形状:两族字面量逐定义拆片+源侧声明著于发射字面量旁,emit_family_pieces,checkpoint shadow(fs_cut=false)对齐/ref-group计数但判定/引用/anchored保持登记前语义span计piece-group,occ0使语料/十一形双跑对两族空转,pin双跑为真闸;shadow双跑全零差才切:pin aligned162->208(+46 named+40/unnamed+6),uncovered114->68,fam name/verdict/straddle/declared-missing/overlap与ref group/closure-missing/decl全0,ref_fallback0,ref_closure_extra0,判定/ref_from/anchored基线值span_piece46,pin escape/default字节同基线,十一形44份+语料1452份md5合基线读数不变;切后两族条目verdict unit名/判定读声明(段83守卫错位回退),引用表读声明表(段84逐条目超集守卫表过期回退计数不静默错剪),span计family span,constpool两族span内归属须经对齐覆盖;pin97-103程序不触发两族无记账同步(A1/A2/A3/B/尾日志与段103逐字节同为证);读数分账:pin fam_aligned162->208,uncovered114->68,verdict_from=ref_covered=ref_from=span_from=span_covered=208,span_piece46->0,fine_anchored208->254(实测+46),fine_derived68->22;语料occ0读数全不变(aligned65310/uncovered29296/anchored83303/span65310);两族46条名/判定/引用/span本段真正源侧化,未覆盖29296条仍派生不冒认刀五障碍消失;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式+pin escape/default md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线060a1961现读十一形四模式合段103 final(默认427630)+语料1452份md5合段103 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist104 7名净增7 suite2483/0/0分段定版(A2044=450x3+694,B426,尾13,非full;A4先行单独跑pin7名全ok但ssh openssh pubkey interop抖动FAIL 693/1,复跑694/0定版披露,A1/A2/A3/B/尾日志与段103逐字节同,A4日志875行=段103 868+pin7);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时串行复跑interp/build-c/cc/C四步rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log142->143;残差与下一刀待muse裁:①续拆bcrypt/unicode/aes span(probe est15/15/8合计38,拆前probe复核,拆后逐族登记)为余单字面量>=2000B全集;未覆盖29296条名/判定/引用/span+余大字面量仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100685,
  "segment": "blocklist104-compress-js-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c bcrypt/unicode/aes中型字面量续拆span段(muse100775段104入账16c6f619,段105取1续拆bcrypt/unicode/aes span;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部拆片/登记):probe现读(.tmp/blocklist105/probe105.py,基线16c6f619,语料escape文本):单字面量emit点>=2000B恰余3个269167B est38,bcrypt23635B/15片occ语料1/十一形0 est15(named14/unnamed1,pp0,multi0,无paste,未终止0),unicode235554B/15片occ1/0 est15(named14/unnamed1,pp0,multi0),aes9978B/8片occ1/0 est8(named8/unnamed0,pp0,multi0),合计269167B/38片est38合段104 probe est15/15/8;基线span_covered65310/94606(69.0%)/span_piece0/fam_aligned65310/fam_uncovered29296/fine_anchored83303(88.1%)/fine_derived11303/ref_fallback0/ref_closure_extra1031,十一形44份+语料1452份md5合段104 final;实施沿段92/97/98/101 piece-span形状:三组字面量逐定义拆片,emit_pieces登记器复置(段102 rsa/core2/fe升family后移除),checkpoint shadow(piece_cut=false)span覆盖/精确计数计三组但verdict unit/细条目/发射span仍分类器chunk span;shadow双跑全零差才切:语料span_covered65310->65348(+38=bcrypt15x1+unicode15x1+aes8x1 probe est逐条合),span_exact=span_covered,ws_diff/mismatch/missing/fallback全0,span_piece_covered38且span_piece_from_source0(未切),fam/fine/ref记账基线值,十一形44份+语料1452份md5合基线;切后三组条目verdict unit/细条目/发射span读源侧片登记,逐条目exact守卫回退(ws-diff/mismatch/缺片回退分类器并计数不静默错剪),span_from_source65348,span_piece_from_source38,span_from_family65310不变;既有pin程序不触发三组无记账同步(A1/A2/A3/B/尾日志与段104逐字节同为证);读数分账:span_covered65310(69.0%)->65348/94606(69.1%),未覆盖span29296->29258;本段只攻span,三组38条名/判定/引用仍分类器派生,fam_aligned65310/fam_uncovered29296/fine_anchored83303(88.1%)/fine_derived11303不变,不冒认族登记或刀五障碍消失;单字面量>=2000B emit点至此清零;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线16c6f619现读十一形四模式合段104 final(默认427630)+语料1452份md5合段104 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist105 7名净增7 suite2490/0/0分段定版(A2051=450x3+701,B426,尾13,非full;A4先行单独跑701/0/0含pin7名全ok,A1/A2/A3/B/尾日志与段104逐字节同,A4日志882行=段104 875+pin7);478默认扫首扫即match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log143->144;残差与下一刀待muse裁:bcrypt/unicode/aes逐族登记(名/判定/引用源侧化,沿family形状,登记前probe引用表;bcrypt named14/unnamed1,unicode named14/unnamed1,aes named8/unnamed0)为自然续刀;未覆盖29296条名/判定/引用+未覆盖span29258条仍派生,刀五障碍未消失;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100775,
  "segment": "blocklist105-bcrypt-unicode-aes-piece",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c bcrypt/unicode/aes逐族登记段(muse100886段105入账ef7aaccd,段106逐族登记bcrypt/unicode/aes;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(.tmp/blocklist106/probe106.py,基线ef7aaccd,分类器全复刻+语料escape文本):bcrypt23635B/15片occ语料1/十一形0声明14 droppable名/60引用边/1 unnamed union(named14/unnamed1,pp0,multi0,无paste,未终止0),unicode235554B/15片occ1/0声明14/52/1(named14/unnamed1,pp0),aes9978B/8片occ1/0声明8/29/0(named8/unnamed0,pp0),合计36名/141边est38条(named36/unnamed2);全named droppable,root名0,unnamed root,变体0,plain unit名边0,non-sa_/SA_边0,与35已登记族1842名及三组互重叠0,closure-extra估计0,三组全可登记不部分登记;基线fam_aligned65310/fam_uncovered29296/fine_anchored83303(88.1%)/fine_derived11303/span_covered65348/94606(69.1%)/span_piece38/span_from_family65310/ref_fallback0/ref_closure_extra1031,十一形44份+语料1452份md5合段105 final,pin三组全触发aligned162/uncovered105/anchored209/derived58/escape334525B/default9357B;实施沿段83/84/88/89/91/93/99/100/102/103/104 family形状:三组声明源侧化(名/判定/引用),片与span登记沿段105不变,checkpoint shadow(fs_cut=false)对齐/引用组计数计三组但verdict/引用/锚定/span仍分类器+piece组记账;三组为最后standalone piece组,emit_pieces登记器再移除(段93/100/102先例),piece组分析面留合成守卫;shadow双跑全零差才切:语料fam_aligned65310->65348(+38=bcrypt15x1+unicode15x1+aes8x1 probe est逐条合,named+36/unnamed+2),fam_uncovered29296->29258,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl计数全0,ref_fallback0,ref_closure_extra1031不变(估计0),verdict/ref_from_family/fine/span_piece基线值,pin aligned162->200/uncovered105->67同零差,十一形44份+语料1452份md5合基线;切后三组条目verdict unit名/判定读声明(段83守卫,错位回退细条目判定),引用表读声明(段84逐条目superset守卫,过期表回退并计数不静默错剪),span计族span,span_piece_covered38->0(piece组清零),span_from_family65310->65348,span_covered65348(69.1%)不变;pin105记账机械同步(span_piece38->0);读数分账:fam_aligned65310->65348/94606,fam_uncovered29296->29258,fine_anchored83303(88.1%)->83341(88.1%,+38实测),fine_derived11303->11265,未覆盖span29258不变;pin aligned200/uncovered67/fine_anchored209->247/derived58->20;余下派生面fam_uncovered29258条名/判定/引用+未覆盖span29258条细条目,刀五障碍未消失不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线ef7aaccd现读十一形四模式合段105 final(默认427630)+语料1452份md5合段105 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist106 7名净增7 suite2497/0/0分段定版(A2058=450x3+708,B426,尾13,非full;A4先行单独跑708/0/0含pin7名全ok,A1/A2/A3/B/尾日志与段105逐字节同,A4日志889行=段105 882+pin7);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp 5s超时单例复跑interp rc0/C rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log144->145;残差与下一刀待muse裁:未覆盖29258条名/判定/引用+未覆盖span29258条仍派生(无standalone piece组余,单字面量>=2000B emit点段105已清零),刀五障碍量更新待裁;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100886,
  "segment": "blocklist106-bcrypt-unicode-aes-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c未覆盖29258构成探查后定刀段(muse100963段106入账e5f56d44,段107未覆盖29258构成探查后定刀;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(临时插桩dump全部fam_uncovered细条目,363例语料,行数29258恰合,span未覆盖同数因span_covered=fam_aligned且ws/mismatch/missing/fallback全0;插桩未入仓已还原):构成prelude pp17344(59.3%,406926B)/droppable func5596(77名)/droppable decl2706(21名)/extern原型1042/untagged941/extern块root func649/type617/header注释363,每例64..140中位79,anchored82未覆盖17993(pp17344+extern块649),derived未覆盖11265=fine_derived全量,distinct snippet652/定义名474;定刀选择:恒发head脚手架为最大可安全切组head_inc8 pp+head_port24 pp+head_core28条(12 droppable名sa_f64/sa_bits/sa_f32/sa_bits32/sa_sext/sa_panic_user/sa_panic_msg/sa_panic/sa_cx_glock_w/sa_cx_glock_depth/sa_cx_glock/sa_cx_gunlock,34边,unnamed46/60,unnamed_refs[sa_fallible])=60条/程序,语料est21780(未覆盖74.4%);三段静态文本363语料+11十一形逐字节同,分类器chunk=piece span exact,与38已登记族1878名重叠0,引用exact,closure-extra估计0;条件extern原型/guard区不能静态piece留未覆盖,extern块root为逐程序名;head_inc起于stddef(stdint并入header注释chunk),head_port起于首个SA_UNUSED define(GNUC #if在22例并入math注释chunk),pp结尾族用内部exact_last/exact_first登记器变体(pp chunk span含尾随换行,pp后族ws前缀0),span计数守卫;基线fam_aligned65348/94606/fam_uncovered29258/fine_anchored83341(88.1%)/fine_derived11265/span_covered65348(69.1%)/ref_fallback0/ref_closure_extra1031,十一形44份+语料1452份md5合段106 final;实施沿段83/84/88 family形状:三组声明源侧化(名/判定/引用/span),checkpoint shadow(fs_cut=false)对齐/引用组/span piece记账计三组但verdict/引用/锚定仍分类器语义,head每程序触发故既有real-program pin的span_piece=0/绝对span计数在shadow按设计失败(67名),pin记账同步随cut落不双 churn约50 pin,已披露checkpoint unproven;shadow双跑全零差才切:语料fam_aligned65348->87128(+21780=est逐条合,named+5082/unnamed+16698),fam_uncovered29258->7478,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl计数全0,ref_fallback0,ref_closure_extra1031不变,span_exact=span_covered87128,ws_diff/mismatch/missing/fallback0,cp计数不变,十一形44份+语料1452份md5合基线;切后三组条目verdict unit名/判定读声明(段83守卫,错位回退细条目判定),引用表读声明(段84逐条目superset守卫,过期表回退并计数不静默错剪),span计族span,span_piece_covered0,span_from_family87128;pin绝对记账机械同步8处(span/aligned+60,uncovered-60,partition pin exact_last两族末片=fs_stop);读数分账:fam_aligned65348->87128/94606(92.1%),fam_uncovered29258->7478,fine_anchored83341(88.1%)->89512(94.6%,+6171实测),fine_derived11265->5094,span_covered65348(69.1%)->87128(92.1%),未覆盖span29258->7478;pin aligned60/uncovered4/fine_anchored61/derived3/escape6741B/default3128B;余下派生面fam_uncovered7478条名/判定/引用+未覆盖span7478条,刀五障碍未消失不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线e5f56d44现读十一形四模式合段106 final(默认427630)+语料1452份md5合段106 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist107 7名净增7 suite2504/0/0分段定版(A2065=450x3+715,B426,尾13,非full;A4先行单独跑715/0/0含pin7名全ok,A1/A2/A3/B/尾日志与段106逐字节同,A4日志896行=段106 889+pin7);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp 5s超时单例复跑interp rc0/C rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log145->146;残差与下一刀待muse裁:未覆盖7478条(条件extern原型/pp guard、散布guard/builtin/helper droppable、extern块root、header注释、argc/argv等)名/判定/引用+span仍派生,下一刀建议构成再探查后定(条件区动态登记形状或散布小emit整组)或刀五障碍清单逐项核销;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 100963,
  "segment": "blocklist107-head-inc-port-core-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c未覆盖7478构成再探查后定刀段(muse101061 seg107入账38c837f6,段108未覆盖7478构成再探定刀;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(临时插桩env门控dump全部fam_uncovered细条目,363例语料默认模式,行数7478恰合段107定版,未覆盖span7478同集合因span_covered=fam_aligned且ws/mismatch/missing/fallback全0;插桩未入仓已还原):构成按发射区域guard chunks(r22_guard_chunks)3595(48.1%,1538724B,59 distinct名)/条件extern原型+pp guard1628(21.8%,52320B,unnamed)/argc-argv726(9.7%,2名)/extern块root649(8.7%,376逐程序名)/header注释363(4.9%,637574B,83文本变体)/fs-nh-std helpers278(6名)/thr-fd-sig小emit156(16名)/builtin externs72/other11,每例4..80中位19;按形func droppable1966/pp1735/decl droppable1254/decl root extern原型1042/func root649/untagged578/type254,named3869(462 distinct名)/unnamed3609,大小中位51B p90 912B最大5454B;定刀选择:guard chunks为最大可安全切组,47 chunk沿段83/84/88 family形状整组升族(不新发明登记形状):每chunk作者声明59 droppable名/262边/unnamed_refs0/77 pieces,chunk文本静态、分类器复刻chunk=piece span exact,与41已登记族1890名重叠0,chunk间名重叠0,引用exact,closure-extra估计0;选择仍r22依赖闭包逐程序动态选chunk、按表序发射,base以pp行结尾用exact_last、base后一chunk用exact_first(段107登记器变体);不切更大:条件extern原型/pp区1628为逐名条件emit的unnamed root、无整组静态段,需动态登记形状待裁;extern块root逐程序名,header文本83变体;基线fam_aligned87128/94606(92.1%)/fam_uncovered7478/fine_anchored89512(94.6%)/fine_derived5094/span_covered87128/ref_fallback0/ref_closure_extra1031,十一形44份+语料1452份md5合段107 final;实施:guard_chunk_families表(47族声明+pieces)为chunk文本单一来源,r22 tuple去text只留名/依赖/registry标记,发射点lookup逐chunk emit_family_pieces;checkpoint shadow(fs_cut=false)对齐/引用组/span piece记账计guard族但verdict/引用/锚定仍分类器语义,标unproven;shadow双跑全零差才切:语料fam_aligned87128->90723(+3595=est逐条合,named+2053/unnamed+1542),fam_uncovered7478->3883,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl计数全0,ref_fallback0,ref_closure_extra1031不变,span_exact=span_covered90723,ws_diff/mismatch/missing/fallback0,span_piece_covered3595,cp计数不变,十一形44份(aligned+184)+语料1452份md5合基线;切后guard条目verdict unit名/判定读声明(段83守卫,错位回退细条目判定),引用表读声明(段84逐条目superset守卫,过期表回退并计数不静默错剪),span计族span,span_piece_covered0,span_from_family90723;pin同步:r22表检查改读pieces文本,blocklist85 partition pin exact_last名单加guard_base,既有绝对记账pin无一失败(A4切后715/0/0现读);读数分账:fam_aligned87128->90723/94606(95.9%),fam_uncovered7478->3883,fine_anchored89512(94.6%)->92533(97.8%,+3021实测),fine_derived5094->2073,span_covered87128(92.1%)->90723(95.9%),未覆盖span7478->3883;pin(printf程序)aligned71/uncovered4/named19/unnamed52/fine_anchored72/derived3/escape12454B/default8841B,88族1949名两两不重叠;余下派生面fam_uncovered3883条名/判定/引用+未覆盖span3883条,刀五障碍未消失不冒认;逃生独立不变:SA_EMIT_C_BLOCKLIST=0回文本法(十一形四模式md5合基线),SA_EMIT_C_CONSTPOOL=0只关池,SA_EMIT_C_SHRINK=0池归属查全文本细登记+族对齐,cp候选10456/fine10456/coarse0/gap0/入池53/替换267不变;等价证据:基线38c837f6现读十一形四模式合段107 final(默认427630)+语料1452份md5合段107 final,shadow/切后/final十一形四模式44份与语料363例四模式1452份md5逐份同基线(总量逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),REPORT只读不影响字节;pin blocklist108 7名净增7 suite2511/0/0分段定版(A2072=450x3+722,B426,尾13,非full;A4先行单独跑722/0/0含pin7名全ok);478默认扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp 5s超时单例复跑interp rc0/C rc0输出等(皆空),定版match345/mismatch0/timeout10静默0未解释0;entries/candidates/tombstones 23/0/18不变(无守卫面变更,不退役),change_log146->147;残差与下一刀待muse裁:未覆盖3883条(条件extern原型/pp1628、argc/argv726、extern块root649、header363、fs/nh/std278、thr/fd/sig156、builtin72、other11)名/判定/引用+span仍派生,下一刀建议条件extern原型/pp区动态登记形状(逐名条件emit的unnamed root整组)或argc/argv+builtin恒发小段,或刀五障碍清单逐项核销;47类型差待BEAR;ambig不作体积宣称,constpool净省0.018%量级不宣称收益,生成C字节与二进制体积口径分开",
  "ruling_relay": 101061,
  "segment": "blocklist108-guard-chunk-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c条件extern原型/pp区动态登记段(muse101151 seg108入账8e4804b8,段109条件extern;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(段108未覆盖3883残差集按发射位置复核,363例语料):head条件区1515条=cond_extern逐名POSIX原型自声明1124(637pp/482decl/4type/1named _getpid,171例)+math/mem include块与portability #if行385(math include22/math注释并入GNUC pp22/GNUC pp341,mem语料0例)+atomic/rdtsc #error pp6;段108分类1628另含head_core后thr/fd pp/decl113条,留其自段;定刀形状:动态登记而非逐原型小族、不新发明接口:收集器在三段bracket区记录实际发射行(一行一chunk,注释行并入后chunk同分类器),声明在close时由同一触发条件构造(droppable _getpid仅声明时,unnamed sa_cx_timespec仅clock_gettime/nanosleep声明时),静态声明会在无触发程序报declared-missing/group-extra;三区皆紧随pp chunk故首chunk exact_first式ws_prefix0,pp span含尾随换行,decl/func/type span止于;/};shadow双跑全零差才切默认(cond_dyn_cut翻转,逐条目exact守卫回退):语料fam_aligned90723->92238(+1515 est逐条合,named+1/unnamed+1514,族+536=171+363+2),fam_uncovered3883->2368,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source+37(timespec族内36+_getpid1),span ws/mismatch/missing/fallback全0,span_piece shadow1515;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=92238(97.5%),fine_anchored92533->93042(+509),fine_derived2073->1564,span_piece_covered0;十一形每形+1 GNUC aligned+44/uncovered-44;等价:改前基线现读复核合段108 final(十一形44份+语料1452份md5,dual全同),shadow/切后/final复跑md5逐份同基线(默认十一形427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist109 7名(close/clock_gettime/_getpid/exp/mmap/signal/atomic程序三族pieces11/11/3 aligned220/uncovered3/named125/unnamed95/span220 exact/fine220/derived3,动态声明触发/无触发两形,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变)+既有11 pin绝对记账同步(GNUC条aligned/span+1 uncovered-1,partition exact_last名单加三cond族);suite分段定版2518/0/0非full(A450+450+450+729=2079含pin净增7,A2 core_pty首跑FAIL单例复跑ok抖动定版,B426,尾13,67调用恰覆盖一次,门控补丁未入仓test_sci.ml已还原pin版,TMPDIR落.tmp/blocklist109/tmpdir);478全扫默认双开首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时单例复跑rc0/rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log147->148末条blocklist109-cond-extern-dynamic-family ruling101151 type改 entry_id-,layers不变;证据known-fork-registry-blocklist109-evidence-20261227.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered2368条名/判定/引用+未覆盖span2368(argc/argv726,extern块root649,header363,fs/nh/std278,thr/fd/sig156+head_core后pp/decl113,builtin72,other11口径段108分类),47类型差待BEAR;族维护纪律:cond区新增发射行须同步动态声明触发条件(_getpid/timespec形),否则exact守卫fam/ref计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101151,
  "segment": "blocklist109-cond-extern-dynamic-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c argc/argv恒发全局+builtin extern定义源侧登记段(muse101269 seg109入账62818e82,段110 argc/argv+builtin小段开工;47类型差待BEAR不动,刀五删文本解析不做,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(段109未覆盖2368残差集,363例语料):argc/argv726=sa_argc_g363+sa_argv_g363 decl droppable每例恒发(一行两chunk,第二chunk含分隔空格,首chunk 31..34字节随ws前缀),builtin72=sa_print_bytes71+sys_argc1 func droppable 72例(其余六builtin语料0例,pin程序触发全八含sys_write_file/sys_read_file多行体);定刀形状:argc/argv静态两片族(pieces拼接=原行逐字节,pp结尾guard chunk后exact_first)+builtin走段109动态收集器泛化(cut/ws_prefix/unnamed_root/group_braces参数,声明由同一externs表构造,ws_prefix1承argc行尾换行,花括号分组多行体),不新发明接口;shadow双跑全零差才切默认(argc_builtin_cut翻转,逐条目exact守卫回退):语料fam_aligned92238->93036(+798 est逐条合,named+798,族+435=363+72,declared+798),fam_uncovered2368->1570,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source+1738,span ws/mismatch/missing/fallback全0,span_piece shadow798;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=93036(98.3%),fine_anchored93042->93840(+798),fine_derived1564->766,span_piece_covered0;十一形七形+3四形+2 aligned;等价:改前基线现读复核合段109 final(十一形44份+语料1452份md5,dual全同),shadow/切后/final复跑md5逐份同基线(默认十一形427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist110 7名(八builtin程序两族pieces2/8 aligned208/uncovered1/named142/unnamed66/span208 exact/fine208/derived1,动态声明全八/无builtin/sys_argc单例三形,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变)+既有13 pin绝对记账同步(argc+2/-2型,85 partition exact_last名单加builtin_externs,98/97/101/105 span+2,109/108/107 aligned/named/span/fine+2 uncovered/derived-2及109/108 report,106/104/103 aligned+2 uncovered-2);suite分段定版2525/0/0非full(A450+450+450+736=2086含pin净增7,B426,尾13,67调用恰覆盖一次,门控补丁未入仓test_sci.ml已还原pin版,TMPDIR落.tmp/blocklist110/tmpdir);478全扫默认双开首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时单例复跑rc0/rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log148->149末条blocklist110-argc-argv-builtin-family ruling101269 type改 entry_id-,layers不变;证据known-fork-registry-blocklist110-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered1570条名/判定/引用+未覆盖span1570(extern块root649,header363,fs/nh/std278,thr/fd/sig156+head_core后pp/decl113,other11口径段108分类),47类型差待BEAR;族维护纪律:builtin新增名/改体须同步动态声明refs表,收集器bracket内不得新增非builtin发射,花括号分组要求体内字符串无花括号,否则exact守卫fam/ref计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101269,
  "segment": "blocklist110-argc-argv-builtin-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c fs/nh/std散布小emit整组源侧登记段(muse101380 seg110入账f57e040b,段111 fs/nh/std小emit开工;thr/fd/sig,extern块root,header注释,47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(段110未覆盖1570残差集,363例语料):fs/nh/std278=sa_fs_next/sa_fs_alloc67+67+sa_nh_next/sa_nh_alloc40+40+sa_cx_std_last_error/sa_cx_finish_std32+32,全runtime_prelude droppable decl+func对,每对同例,78例58311字节,定尺寸336/69,414/111,212/106;定刀形状:三对皆条件小emit(fs:probe/regex/json/string/fs/proc/net/http/term在场;nh:multipart/toml/yaml/compress/cookie/crypto/string/env/js/task/http/term;std:fs/proc/net/http/term/parse_iso且无io+time,io+time族已登记同名),故三静态两片族(注释+decl,func;pieces拼接=原literal逐字节)只在实际发射处登记,不恒发冒充,不需动态收集器;refs逐名authored(SA_UNUSED+自名,alloc/finish加计数器/状态名),unnamed_root false;shadow双跑首轮全零差才切默认(fs_nh_std_cut翻转,逐条目exact守卫回退):语料fam_aligned93036->93314(+278 est逐条合,named+278,族+139=67+40+32,declared+278),fam_uncovered1570->1292,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source/text_sa各+695,span ws/mismatch/missing/fallback全0,span_piece shadow278;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=93314(98.6%),fine_anchored93840->94118(+278),fine_derived766->488,span_piece_covered0;十一形44报告aligned+24;等价:改前基线现读合段110 final(fam_uncovered1570),shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(默认十一形427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist111 7名(fs+multipart无io+time程序三族pieces2/2/2 aligned824/uncovered3/named493/unnamed331/span824 exact/fine826/derived1/closure_extra3,条件声明四形:空无,fs单例fs+std,multipart单例nh,fs+io_time仅fs(std归io_time族),合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变)+既有4 pin绝对记账同步(A4首跑4失败,CLI report逐核:98 span488->490,97 span404->406,104 aligned271->273 uncovered5->3,103 aligned1508->1514 uncovered14->8);suite分段定版2532/0/0非full(A450+450+450+743=2093含pin净增7,B426,尾13,67调用恰覆盖一次,A1/A2/A3/B/尾日志md5与段110同,门控补丁未入仓test_sci.ml已还原pin版,TMPDIR落.tmp/blocklist111/tmpdir);478全扫默认双开首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11静默0,抖动例29755ec96b interp超时单例复跑rc0/rc0输出等,定版match345/mismatch0/timeout10静默0未解释0;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log149->150末条blocklist111-fs-nh-std-family ruling101380 type改 entry_id-,layers不变;证据known-fork-registry-blocklist111-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered1292条名/判定/引用+未覆盖span1292(extern块root649,header363,thr/fd/sig156+head_core后pp/decl113,other11口径段108分类),47类型差待BEAR;族维护纪律:三对改体/改触发须同步声明refs与pieces,触发条件扩面会使declared-missing/overlap计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101380,
  "segment": "blocklist111-fs-nh-std-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c thr/fd/sig小发射源侧登记段(muse101471 seg111入账ce58906c,段112 thr-fd-sig小发射;extern块root,header注释,other,47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(段111未覆盖1292残差集,363例语料):header363+extern块root649+runtime_prelude280(恰5例x56 chunk同序34005字节);段108分类复核thr/fd/sig140+head_core后pp/decl130+other10,与沿用口径156+113+11不合(SA_CX_NOINLINE/timespec/_getpid部分已被guard/cond段取走,other现为每例2注释chunk),按实测构成定刀不硬凑;定刀形状:thr_present literal为九extern(sa_thr_*/sa_fd_write/sa_last_errno/sa_signal_pending)条件单发射,不恒发冒充;在两other注释chunk(thr头注释并_WIN32 pp行,KF-NBR-07注释并signal声明)处切分,两chunk保持plain emit未登记,其余54 chunk/例登记两静态族:pp/原型前导19 unnamed chunk(unnamed_root,unnamed_refs[sa_cx_timespec])+thr/fd/sig定义35 chunk(18 named条目16 droppable名,thr_tls三pp变体,refs逐名authored,unnamed_root),pieces=分类器chunk,与两plain emit拼接=原literal逐字节;shadow双跑首轮全零差才切默认(thr_fd_sig_cut翻转,逐条目exact守卫回退):语料fam_aligned93314->93584(+270 est逐条合,named+90,unnamed+180,族+10,declared+80),fam_uncovered1292->1022,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source+375/text_sa+295,span ws/mismatch/missing/fallback全0,span_piece shadow270;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=93584(98.9%),fine_anchored94118->94233(+115),fine_derived488->373,span_piece_covered0;十一形th1 aligned+54其余不变;等价:改前基线现读合段111 final(fam_uncovered1292,十一形默认427630),shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist112 7名(sa_thr_tls_get程序pieces19/35 aligned279/uncovered4/named177/unnamed102/span279 exact/fine280/derived3/closure_extra0,条件声明:空与fs单例两族皆无,sa_signal_pending两族皆有,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变),既有pin绝对记账零失败无需同步(A4首跑750/0/0=743+7);suite分段定版2539/0/0非full(A450+450+450+750=2100含pin净增7,B426,尾13,67调用恰覆盖一次,A1/A2/A3/B/尾日志md5与段111同,门控补丁未入仓test_sci.ml已还原pin版md5 c3728d6f,TMPDIR落.tmp/blocklist112/tmpdir);478全扫默认双开首扫即match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10静默0未解释0,与段111定版口径合;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log150->151末条blocklist112-thr-fd-sig-family ruling101471 type改 entry_id-,layers不变;证据known-fork-registry-blocklist112-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered1022条名/判定/引用+未覆盖span1022(extern块root649,header363,other10),47类型差待BEAR;族维护纪律:thr literal改体/改触发须同步两族声明refs与pieces及两plain注释chunk切分点,触发扩面会使declared-missing/overlap计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101471,
  "segment": "blocklist112-thr-fd-sig-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c other小发射源侧登记段(muse101543 seg112入账060b5112,段113 other小发射;extern块root,header注释,47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读(段112未覆盖1022残差集,363例语料):extern块root649+header注释363+other10,与段112口径合;other恰5例x2注释chunk(thr头注释并_WIN32 pp行999字节refs空,KF-NBR-07注释并signal声明340字节refs void,signal,int,void无sa_/SA_名,anchored全false,chunk首含前导空白行字节);定刀形状:两chunk登记为段112两族旁两单piece unnamed root族thr_other_head(exact_last带尾换行,ws_prefix2)/thr_other_kf(ws_prefix1),unnamed_refs皆空,既有两族记账不动使shadow为真零差;pieces与段112两族拼接=原literal逐字节;shadow双跑首轮全零差才切默认(thr_other_cut翻转,逐条目exact守卫回退):语料fam_aligned93584->93594(+10 est逐条合,unnamed+10,族+10),fam_uncovered1022->1012,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source/text_sa不变,span ws/mismatch/missing/fallback全0,span_piece shadow10;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=93594(98.9%),fine_anchored94233->94243(+10),fine_derived373->363,span_piece_covered0;十一形th1 aligned+2其余不变;等价:改前基线现读合段112 final(fam_uncovered1022,十一形默认427630),shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist113 7名(sa_thr_tls_get程序pieces1/1 ws_prefix2/1 aligned281/uncovered2/named177/unnamed104/span281 exact/fine282/derived1/closure_extra0,条件声明:空与fs单例两族皆无,sa_signal_pending两族皆有,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变),pin112绝对记账同步279->281等(A4首跑757/0/0=750+7);suite分段定版2546/0/0非full(A450+450+450+757=2107含pin净增7,B426,尾13,67调用恰覆盖一次,A1/A2/A3/B/尾日志md5与段112同,A4 938行md5 cd850a06,门控补丁未入仓test_sci.ml已还原pin版md5 22fa96ab,TMPDIR落.tmp/blocklist113/tmpdir);478全扫默认双开首扫match344/mismatch1(clock_gettime_src计时抖动,单例复跑3/3 match,生成C逐字节同基线非回归)/emit_reject115/match_stub5/stub_surface3/timeout10;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log151->152末条blocklist113-other-family ruling101543 type改 entry_id-,layers不变;证据known-fork-registry-blocklist113-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered1012条名/判定/引用+未覆盖span1012(extern块root649,header363,other清零),47类型差待BEAR;族维护纪律:thr literal改体/改触发须同步四族声明refs与pieces及切分点,触发扩面会使declared-missing/overlap计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101543,
  "segment": "blocklist113-other-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c header注释源侧登记段(muse101628 seg113入账dad52b22,段114续;extern块root,47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记):probe现读两项构成(段113未覆盖1012残差集,363例语料,基线现读合段113 final fam93594/uncovered1012十一形427630):extern块root649(108例376名SA_CORE_LINK581/SA_WEAK68 anchored全true多行体,582条refs含自名与link宏外sa名)与header注释363(每例1 chunk offset0,五注释加可选declared-core签名注释并入stdint pp行,refs空unnamed anchored全false,1613字节262例declared-core变体101例合计637574字节);定刀header理由:shadow真零差生成C逐份等价风险最小——静态单piece unnamed root族header unnamed_refs空,span在既有emit后登记不移字节不移seg79 header块边界;extern暂缓:per-body sa引用表源侧无著录(emit_core/weak-stub体),dyn_close无root_names通道,从发射文本派生refs违著录声明纪律,待收集器能按发射条件声明root名与refs;只做一刀不贪两项;shadow双跑首轮全零差才切默认(header_cut翻转,逐条目exact守卫回退):语料fam_aligned93594->93957(+363 est逐条合,unnamed+363至35338,族+363),fam_uncovered1012->649,fam名/判定/straddle/declared-missing/overlap与ref组/closure-missing/decl全0,ref_closure_extra1031不变,ref_edges_source/text_sa不变,span ws/mismatch/missing/fallback全0,span_piece shadow363;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=93957(99.3%),fine_anchored94243->94606(+363),fine_derived363->0,span_piece_covered0;十一形每形aligned+1 uncovered-1;等价:改前基线现读合段113 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist114 7名(sa_thr_tls_get程序piece1 ws_prefix0 start0 aligned282/uncovered1/named177/unnamed105/span282 exact/fine283/derived0/closure_extra0,无条件声明:空程序plain与core程序declared-core变体,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);header在每程序,绝对记账同步+1/-1:pin113/112与blocklist83(hello uncovered0)/85(header exact_last piece划分)/97/98/101/103/104/105/106/107/108/109/110/111 covers与report检查(A4首跑745/19暴露旧绝对读数,同步后764/0/0=757+7);suite分段定版2553/0/0非full(A450+450+450+764=2114,B426,尾13,67调用恰覆盖一次,A4先行单独跑核pin含blocklist114 7名与同步后旧pin全ok,A1/A2/A3/B/尾日志md5与段113逐字节同);478全扫默认双开首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11(29755ec96b interp计时抖动timeout单例复跑3/3 match,clock_gettime_src本轮match,生成C逐字节同基线非回归);登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log152->153末条blocklist114-header-family ruling101628 type改 entry_id-,layers不变;证据known-fork-registry-blocklist114-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered649条名/判定/引用+未覆盖span649(extern块root649唯一残差,header与other清零,fine_derived清零),47类型差待BEAR;下一刀建议extern块root逐程序名动态登记(收集器须扩root_names通道且refs按发射条件著录,不可文本派生)或刀五障碍清单核销;族维护纪律:header注释或stdint行改体须同步header族span几何(declared-core行在注释内不影响声明),漂移时declared-missing/overlap与span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101628,
  "segment": "blocklist114-header-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern weak root源侧登记段(muse101699 seg114入账1d91843a,段115续extern root动态登记;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读649构成(段114残差集,363例语料,基线现读合段114 final fam93957/uncovered649十一形427630):SA_CORE_LINK581(101例309名)+SA_WEAK68(8例67名)anchored全true;weak refs公式(SA_WEAK+自名+每参sa_p<i>+fallible时sa_fallible,c_type无sa名)68/68 exact,refs合计348,字节19039,fallible1例,几何chunk换行+SA_WEAK至} ws run语料全1;定刀weak先行:收集器dyn_close扩root_names通道(首个root_names用户,分析层本已支持root名判定/refs/declared-missing),每weak stub逐体extern_weak动态族(root_names=[sanitize名],refs按sig发射条件著录不扫发射文本,group_braces单piece,ws_prefix发射点实测前置空白run且pp前置扣除其换行,unnamed_root false);core581暂缓:emit_core约1172臂per-arm refs著录为同通道多批刀,一刀过大不硬凑;shadow双跑首轮全零差才切默认(extern_weak_cut翻转,逐条目守卫回退):语料fam_aligned93957->94025(+68 est逐条合,named+68至58687,declared/families/entries各+68),fam_uncovered649->581,ref_edges_source/text_sa各+348,span exact+68字节+19039,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变(anchored82本真);切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94025(99.4%),span_piece_covered0;十一形无weak stub读数不变;等价:改前基线现读合段114 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist115 7名(thr core+ruled sentinel+ruled fallible+unknown非sa名程序,extern_weak声明逐字核aligned285/uncovered1 core残差/named180/unnamed105/families17/declared162/span285 exact/fine286/derived0/closure_extra0,条件声明:空/core-only/builtin程序不登记,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin绝对读数按程序weak数实测同步98 span+4/97+1/101+3/106 aligned+3 uncovered3->0/105 span+3/104 aligned+2 uncovered2->0/103 aligned+7 uncovered7->0(A4首跑748/23暴露ws_prefix固定1在空白行族尾后ws-diff与旧绝对读数,ws改发射点实测后A4 771/0);suite分段定版2559/1/0非full(A450+449/1+450+771=2120/1,B426,尾13;1 fail emit_c core_http_client基线1d91843单例复跑同fail,既有/环境非本段回归;A1/A3/B/尾日志与段114逐字节同);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10(段114 timeout11中29755ec96b本轮match,其余10同;生成C逐字节同基线);登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log153->154末条blocklist115-extern-weak-root-family ruling101699 type改 entry_id-,layers不变;证据known-fork-registry-blocklist115-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered581条名/判定/引用+未覆盖span581(extern core-link root581唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一刀建议core-link分批(emit_core per-arm refs著录+extern_core逐体root登记,同root_names通道,按族分批shadow零差切)或刀五障碍清单核销;族维护纪律:weak stub发射形改体须同步weak_stub_refs公式,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101699,
  "segment": "blocklist115-extern-weak-root-family",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记首批段(muse101786 seg115入账4da463be,续段116;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读581构成(段115残差集,363例语料,基线现读合段115 final fam94025/uncovered581十一形427630):core581条/101例/309名,refs3458,字节115811,fallible6例,anchored全true;前缀组sa_std222/30/94,sa_http91/15/85,sa_global84/14/6,sa_fs34/9/16,sa_net28/2/28,sa_env27/4/17,sa_thr18/4/6,sa_fmt9/3/8;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个576条,2-4个5条;定批sa_global族:6条连排emit_core臂(单helper value,无prelude),84条=6名x14例,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+每参sa_p<i>+唯一helper+fallible时sa_fallible,无sa_fr因不在status名单,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测前置空白run与weak共用preceding_ws_prefix,unnamed_root false),公式84/84 exact,refs574,字节21210,fallible0;shadow双跑首轮全零差才切默认(extern_core_cut翻转,逐条目守卫回退):语料fam_aligned94025->94109/94606(+84 est逐条合,named+84至58771,declared/families/entries各+84),fam_uncovered581->497,ref_edges_source/text_sa各+574,span exact+84字节+21210,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94109(99.5%),span_piece_covered0;十一形无global读数不变;等价:改前基线现读合段115 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist116 7名(global u64_get/bytes_get+fallible u64_set程序,extern_core声明逐字核aligned402/uncovered1 thr core残差/named286/unnamed116/families23/declared268/span402 exact/fine403/derived0/closure_extra0,arity-fallback u64_add登记weak非core,条件声明:空/thr-only/arity-fallback程序不登记extern_core,合成shadow/切语义,判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin绝对读数无同步(A4首跑777/1仅pin自身末字节断言fs_stop-1为换行,改fs_stop-2两字节后778/0);suite分段定版2567/0/0非full(A450+450+450+778=2128,B426,尾13,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓,test_sci.ml已还原pin版md5 8b3c6fb2;A4先行单独跑核pin输出777/1后778/0;段115唯一fail emit_c core_http_client本轮A2内通过无fail;注A段整跑一次外层timeout560在a3中途截断+一次运行重启中断a4,test_sci.ml变体残留均已还原pin版md5后分段重跑定版,截断轮读数不计;TMPDIR落.tmp/blocklist116/tmpdir);478全扫默认双开(corpus475+examples3,interp对build-c+cc,单例5s,3并发)首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,timeout较段115定版多1例29755ec96b(interp计时抖动,c_rc0)单例复跑3/3 match定版match345/timeout10,其余10例同;生成C与基线逐字节同非回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log154->155末条blocklist116-extern-core-global-batch ruling101786 type改 entry_id-,layers不变;证据known-fork-registry-blocklist116-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered497条名/判定/引用+未覆盖span497(extern core-link root497唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(同形状单helper臂组如sa_fs34+sa_env27或sa_http_client46,core_batch_refs表逐臂扩,shadow零差切)或刀五障碍清单核销;族维护纪律:global臂value/helper/守卫改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101786,
  "segment": "blocklist116-extern-core-global-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第二批段(muse101888 seg116入账249926bb,续段117;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读497构成(段115残差集去global84,363例语料,基线现读合段116 final fam94109/uncovered497十一形427630):core497条/87例/303名,refs2884,字节94601,fallible/sa_fr6例,anchored全true;前缀组sa_std222/30/94,sa_http91/15/85,sa_fs34/9/16,sa_net28/2/28,sa_env27/4/17,sa_thr18/4/6,sa_fmt9/3/8;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个492条,2-4个5条;定批sa_fs+sa_env合批(段116建议):sa_env23臂全组+sa_fs metadata-status4/metadata-field37/metadata_free/read_buffer3/path_op12/two_path4=84名(fs file/read/write/dir/watch42名留后批,sa_std别名不入),语料61条/13例/33名,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper(s)(read_buffer_len/free双helper)+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status prelude struct sa_fallible sa_fr,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测,unnamed_root false),独立cut标记extern_core_fs_env_cut(global批shadow期保持cut),公式61/61 exact,refs278,字节9482,fallible/sa_fr6;shadow双跑首轮全零差才切默认(翻extern_core_fs_env_cut,逐条目守卫回退):语料fam_aligned94109->94170/94606(+61 est逐条合,named+61至58832,declared/families/entries各+61),fam_uncovered497->436,ref_edges_source/text_sa各+278,span exact+61字节+9482,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94170,span_piece_covered0;十一形无fs/env读数不变;等价:改前基线现读合段116 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist117 7名(env home/get+fs metadata fallible/metadata_json非fallible status/read_buffer_len双helper/symlink程序,extern_core声明逐字核aligned898/uncovered1 thr core残差/named526/unnamed372/families26/declared505/span898 exact/fine899/derived0/closure_extra3,arity-fallback env_set_var登记weak非core,条件声明:空/thr-only/arity-fallback程序不登记extern_core且84名全量合成程序roots=84名aligned975/uncovered1/families103/declared582/ref组差0,合成shadow/切语义(metadata status形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin绝对读数同步1处blocklist97 span408->409(sa_env_argc入族,A4首跑784/1唯一fail即此,同步后复跑定版);suite分段定版2574/0/0非full(A450+450+450+785=2135,B426,尾13,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓,test_sci.ml还原pin版md5 38696050;A4首跑784/1唯一fail blocklist97 span408同步409后复跑785/0,A段整跑一次外层timeout560截断a3已还原重跑定版截断轮不计,A1/A2/A3/B/尾日志md5与段116同);478全扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11(与段116首扫逐例同),timeout多1例29755ec96b单例复跑3/3 match定版match345/timeout10,生成C与基线逐字节同非回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log155->156末条blocklist117-extern-core-fs-env-batch ruling101888 type改 entry_id-,layers不变;证据known-fork-registry-blocklist117-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered436条名/判定/引用+未覆盖span436(extern core-link root436唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(同形状单helper臂组如sa_http_client46或sa_net28+sa_thr18或fs余42名file/read/write/dir/watch,core_batch_refs表逐臂扩,含status/prelude臂著录sa_fr/局部名,shadow零差切)或刀五障碍清单核销;族维护纪律:env/fs臂value/helper/守卫/status名单改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101888,
  "segment": "blocklist117-extern-core-fs-env-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第三批段(muse101989 seg117入账a809c5ae,续段118;101988同义重复只做一次;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读436构成(段115残差集去global84与段117批84名,363例语料,基线现读合段117 final fam94170/uncovered436十一形427630):core436条/77例/270名,refs2606,字节85119,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_http91/15/85,sa_net28/2/28,sa_thr18/4/6,sa_fmt9/3/8;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_http_client46/10/40,sa_http_server36/5/36;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个433条,3-4个3条;定批sa_http_client(段117建议,probe证明合批):emit_core连排整块53臂(new/free/req/async/resp/websocket/sse,单helper value无prelude无status臂,表逐臂guard/helper与emit_core臂核对全合),语料46条/10例/40名,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper+每参sa_p<i>+sa_fallible iff fallible,无sa_fr,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测,unnamed_root false),独立cut标记extern_core_http_client_cut(global/fs-env批shadow期保持cut),公式46/46 exact,refs316,字节11345,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_http_client_cut,逐条目守卫回退):语料fam_aligned94170->94216/94606(+46 est逐条合,named+46至58878,declared/families/entries各+46),fam_uncovered436->390,ref_edges_source/text_sa各+316,span exact+46字节+11345,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94216,span_piece_covered0;十一形无http_client读数不变;等价:改前基线现读合段117 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist118 7名(http_client new/resp_status/sse_turn_free_all/req_send_v2 fallible/websocket_connect_unix_v2/req_new_joined程序,extern_core声明逐字核aligned978/uncovered1 thr core残差/named610/unnamed368/families27/declared588/span978 exact/fine979/derived0/closure_extra8,arity-fallback new_v2登记weak非core,条件声明:空/thr-only/arity-fallback程序不登记extern_core且53名全量合成程序roots=53名aligned1024/uncovered1/families73/declared634/ref组差0,合成shadow/切语义(req_send_v2 fallible形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin绝对读数无同步(A4首跑792/0含新7名);suite分段定版2581/0/0非full(A450+450+450+792=2142段117 A2135+pin净增7,A4先行单独跑核pin输出含blocklist118 7名全ok首跑即792/0无旧pin同步,日志631/631/631/973行md5 9d453a81/1ffaca1d/234c347d/b0718173,A1/A2/A3与段117逐字节同;B426/0/0日志428行md5 c6cf2b7d与段117同;尾13/0/0日志15行md5 e8e34230与段117同;TMPDIR落.tmp/blocklist118/tmpdir;A1-A3整跑一次被外层timeout590截断a3中途test_sci.ml变体残留,已按genpin重建pin版md5 32b46b74后a3单独重跑定版,截断轮读数不计);478全扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11(与段117首扫逐例同),timeout多1例29755ec96b单例复跑3/3 match(interp/c rc0输出逐字节同)定版match345/timeout10,生成C与基线逐字节同非回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log156->157末条blocklist118-extern-core-http-client-batch ruling101989 type改 entry_id-,layers不变;证据known-fork-registry-blocklist118-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered390条名/判定/引用+未覆盖span390(extern core-link root390唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(同形状单helper臂组如sa_http_server36或sa_net28+sa_thr18或fs余42名file/read/write/dir/watch或sa_std_ssh140切分,core_batch_refs表逐臂扩,含status/prelude臂著录sa_fr/局部名,零helper臂只著录header/参/fallible,shadow零差切)或刀五障碍清单核销;族维护纪律:http_client臂value/helper/守卫/status名单改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 101989,
  "segment": "blocklist118-extern-core-http-client-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第四批段(muse102080段118入账198fd1da fam99.6%,裁段119 sa_http_server36 shadow零差再切默认;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读390构成(段115残差集去global84与段117批84名与段118批53名,363例语料,基线现读合段118 final fam94216/uncovered390十一形427630):core390条/70例/230名,refs2290,字节73774,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_http45/8/45,sa_net28/2/28,sa_thr18/4/6,sa_fmt9/3/8;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_http_server36/5/36,sa_net_udp19/1/19;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个387条,3-4个3条;定批sa_http_server整组(muse裁):emit_core连排整块54臂(new/start/accept/req/resp/hist/free/serve/websocket,单helper value无prelude无status臂,表逐臂guard/helper解析emit_core臂面且连排断言全合,hist_v2零参helper/websocket_write条件ptr_p4形refs仍按全部声明参著录),语料36条/5例/36名,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper+每参sa_p<i>+sa_fallible iff fallible,无sa_fr,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测首例前空白行2共5条其余1共31条,unnamed_root false),独立cut标记extern_core_http_server_cut(global/fs-env/http_client批shadow期保持cut),公式36/36 exact,refs215,字节7818,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_http_server_cut,逐条目守卫回退):语料fam_aligned94216->94252/94606(+36 est逐条合,named+36至58914,declared/families/entries各+36),fam_uncovered390->354,ref_edges_source/text_sa各+215,span exact+36字节+7818,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94252,span_piece_covered0;十一形无http_server读数不变;等价:改前基线现读合段118 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist119 7名(http_server new_v2/hist_v2/resp_send_file_v2/websocket_write_v2 fallible/serve_threaded/free_v2程序,extern_core声明逐字核aligned908/uncovered1 thr core残差/named548/unnamed360/families26/declared527/span908 exact/fine909/derived0/closure_extra3,arity-fallback start_v2登记weak非core,条件声明:空/thr-only/arity-fallback程序不登记extern_core且54名全量合成程序roots=54名aligned955/uncovered1/families73/declared574/ref组差0,合成shadow/切语义(websocket_write_v2 fallible形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin绝对读数无同步(A4首跑799/0含新7名);suite分段定版2588/0/0非full(A450+450+450+799=2149段118A2142+pin净增7,A4先行单独跑核pin含blocklist119 7名全ok首跑799/0无旧pin同步,日志631/631/631/980行md5 9d453a81/1ffaca1d/234c347d/e9f757e0,A1/A2/A3与段118逐字节同;A2首跑1 FAIL emit_c core_http_client_sse本地服务器抖动,区间530-540复跑sse ok而core_http_client抖动FAIL,A2整段复跑450/0定版日志md5 1ffaca1d同段118,抖动轮不计定版;B426/0/0日志428行md5 c6cf2b7d同段118,尾13/0/0日志15行md5 e8e34230同段118;67调用恰覆盖一次stdin</dev/null门控补丁未入仓test_sci.ml已还原pin版md5 2ab1169e,TMPDIR落.tmp/blocklist119/tmpdir);478全扫默认双开(corpus475+examples3,interp对build-c+cc单例5s 3并发):首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,timeout11例与段118首扫逐例同且分类逐例同;timeout多1例29755ec96b interp计时抖动c_rc0单例复跑3/3 match(rc0输出逐字节同)定版match345/timeout10,其余10例同;生成C与基线逐字节同非本段回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log157->158末条blocklist119-extern-core-http-server-batch ruling102080 type改 entry_id-,layers不变;证据known-fork-registry-blocklist119-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered354条名/判定/引用+未覆盖span354(extern core-link root354唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(同形状单helper臂组如sa_net28+sa_thr18或sa_http余9 websocket或fs余42名file/read/write/dir/watch或sa_std_ssh140/sa_std_tls50切分,core_batch_refs表逐臂扩,含status/prelude臂著录sa_fr/局部名,零helper臂只著录header/参/fallible,shadow零差切)或刀五障碍清单核销;族维护纪律:http_server臂value/helper/守卫/status名单改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102080,
  "segment": "blocklist119-extern-core-http-server-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第五批段(muse102190段119入账a98debfa,裁段120 sa_net28+sa_thr18 shadow零差再切默认;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读354构成(段115残差集去global84与段117批84名与段118批53名与段119批54名,363例语料,基线现读合段119 final fam94252/uncovered354十一形427630):core354条/65例/194名,refs2075,字节65956,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_net28/2/28,sa_thr18/4/6,sa_http9/3/9,sa_fmt9/3/8;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_net_udp19/1/19,sa_thr_mutex8/4/2,sa_net_tcp7/1/7;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个351条,3-4个3条;定批sa_net+sa_thr合批(muse裁):69臂逐臂著录(net63 parse/format/tcp/udp/unix/addr含零helper flush与十一status prelude臂,status集与emit_core status-return名单逐名合,thr6 tls/mutex/cond单helper,散布emit_core表逐臂guard/helper/status解析),语料46条/6例/34名,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper(s)+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status,slot_type/return cast无sa名),arity守卫镜像臂(flush守卫0),守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测首例前空白行2共3条其余1共43条,unnamed_root false),独立cut标记extern_core_net_thr_cut(段116-119批shadow期保持cut),公式46/46 exact,refs238,字节8209,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_net_thr_cut,逐条目守卫回退):语料fam_aligned94252->94298/94606(+46 est逐条合,named+46至58960,declared/families/entries各+46),fam_uncovered354->308,ref_edges_source/text_sa各+238,span exact+46字节+8209,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94298,span_piece_covered0;十一形th1含6 thr条目aligned496->502/uncovered14->8,其余不变;等价:改前基线现读合段119 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist120 7名(net tcp_connect status fallible/addr_free status/flush零helper/udp_send_to+thr tls_get/cond_wait/mutex_lock程序,extern_core声明逐字核aligned841/uncovered1 netx core残差/named482/unnamed359/families27/declared461/span841 exact/fine842/derived0/closure_extra3,arity-fallback tcp_listener_bind登记weak非core,条件声明:空/netx-only/arity-fallback程序不登记extern_core且69名全量合成程序roots=69名aligned963/uncovered1/families89/declared574/ref组差0,合成shadow/切语义(tcp_connect status fallible形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin112-119绝对读数同步(thr_tls_get残差今aligned,aligned/named/families/declared/span各+1 uncovered1->0,116/117加批次前缀过滤;A4首跑783/23暴露,同步后806/0);suite分段定版2595/0/0非full(A450+450+450+806=2156,B426,尾13,67调用恰覆盖一次,stdin/dev/null,门控补丁未入仓test_sci.ml已还原pin版md5 4015cd52;A4先行单独跑首跑783/23为旧pin thr残差同步差,同步后A4 806/0含blocklist120 7名全ok,A1/A2/A3/B/尾日志md5与段119逐字节同9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4日志987行md5 78b8075a;TMPDIR全程落.tmp/blocklist120/tmpdir);478全扫默认双开(corpus475+examples3,interp对build-c+cc,单例5s,3并发):首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,timeout11例与段119首扫逐例同分类逐例同,29755ec96b interp计时抖动单例复跑3/3 match(rc0输出逐字节同)定版match345/timeout10,生成C与基线逐字节同非本段回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log158->159末条blocklist120-extern-core-net-thr-batch ruling102190 type改 entry_id-,layers不变;证据known-fork-registry-blocklist120-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered308条名/判定/引用+未覆盖span308(extern core-link root308唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(sa_http余9 websocket+sa_fmt9或sa_netx7+sa_rsa8+sa_modstate8小组合批,或fs余42名file/read/write/dir/watch,或sa_std_ssh140/sa_std_tls50切分,core_batch_refs表逐臂扩,含prelude臂著录sa_tmp/sa_tl等局部名,shadow零差切)或刀五障碍清单核销;族维护纪律:net/thr臂value/helper/守卫/status名单改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102190,
  "segment": "blocklist120-extern-core-net-thr-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第六批段(muse102341段120入账86aefe40,裁段121 sa_http余9+sa_fmt9合批 shadow零差再切默认;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读308构成(段115残差集去global84与段117批84名与段118批53名与段119批54名与段120批69名,363例语料,基线现读合段120 final fam94298/uncovered308十一形427630):core308条/64例/160名,refs1837,字节57747,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_http9/3/9(websocket8/2/8+fetch_bytes1),sa_fmt9/3/8,sa_rsa8/5/6,sa_modstate8/2/4;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_std_process11/4/5,sa_std_ws9/2/9,sa_http_websocket8/2/8;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个305条,3-4个3条(fmt预备);定批sa_http余9+sa_fmt9合批(muse裁):25臂逐臂著录(http9 fetch_bytes+websocket write/read/poll/close/free单helper,fmt16整组producer/buffer/_into含fmt_text预备局部名sa_tmp/sa_tl与float_p sa_f64 iff参0非F64/F32条件著录),语料18条/6例/17名,core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper(s)/局部名+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测首例前空白行2共4条其余1共14条,unnamed_root false),独立cut标记extern_core_http_fmt_cut(段116-120批shadow期保持cut),公式18/18 exact,refs130,字节4531,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_http_fmt_cut,逐条目守卫回退):语料fam_aligned94298->94316/94606(+18 est逐条合,named+18至58978,declared/families/entries各+18),fam_uncovered308->290,ref_edges_source/text_sa各+130,span exact+18字节+4531,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94316,span_piece_covered0;十一形std含4 fmt条目aligned227->231/uncovered7->3,其余不变;等价:改前基线现读合段120 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist121 7名(http fetch_bytes/websocket_read_v2/websocket_free+fmt i64_into预备局部名/f64_shortest_into float条件+局部名/bool_into/buffer_len程序,extern_core声明逐字核aligned923/uncovered1 netx core残差/named593/unnamed330/families24/declared573/span923 exact/fine924/derived0/closure_extra8,arity-fallback fmt_bytes_into登记weak非core,条件声明:空/netx-only/arity-fallback程序不登记extern_core且25名全量合成程序(参0 ptr形float四臂sa_f64入refs)roots=25名aligned1044/uncovered1/families42/declared688/ref组差0,合成shadow/切语义(fmt_i64_into预备形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin112-120绝对读数不受本批影响(A4首跑813/0含新7名全ok,无同步差);suite分段定版2602/0/0(A450+450+450+813=2163,B426,尾13,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 9e4a50c6,TMPDIR落.tmp/blocklist121/tmpdir;A4先行单独跑813/0含blocklist121 7名全ok旧pin无同步差,A1/A2/A3/B/尾日志与段120逐字节同;full未跑如实披露);478全扫定版match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10(默认双开corpus475+examples3,interp对build-c+cc,单例5s,3并发;首扫即定版timeout10例与段120定版逐例同分类同,生成C与基线逐字节同非本段回归);登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log159->160末条blocklist121-extern-core-http-fmt-batch ruling102341 type改 entry_id-,layers不变;证据known-fork-registry-blocklist121-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered290条名/判定/引用+未覆盖span290(extern core-link root290唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(sa_netx7+sa_rsa8+sa_modstate8小组合批,或fs余42名file/read/write/dir/watch,或sa_std_ssh140/sa_std_tls50切分,core_batch_refs表逐臂扩,含prelude/条件臂著录局部名与条件名,shadow零差切)或刀五障碍清单核销;族维护纪律:http/fmt臂value/helper/守卫/fmt_text预备/float_p条件改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102341,
  "segment": "blocklist121-extern-core-http-fmt-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第七批段(muse102468段121入账9fcce544,裁段122 sa_netx7+sa_rsa8+sa_modstate8合批;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读290构成(段115残差集去global84与段117批84名与段118批53名与段119批54名与段120批69名与段121批25名,363例语料,基线现读合段121 final fam94316/uncovered290十一形427630):core290条/58例/143名,refs1707,字节53216,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_rsa8/5/6,sa_modstate8/2/4,sa_ecdsa7/4/6,sa_netx7/1/7,sa_x5095/1/5,sa_ed25519 5/2/5,sa_time5/3/3;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_std_process11/4/5,sa_std_ws9/2/9,sa_ecdsa_p256 5/3/4,sa_rsa_pkcs1 4/3/2,sa_modstate_get/set各4/2/2;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个290条;定批sa_netx7+sa_rsa8+sa_modstate8合批(muse裁):17臂逐臂著录(netx7整组init/listen/recv_ticket/push_outbound/broadcast/close_slot/shutdown,rsa6整组jwk/spki/pkcs1 sign/verify/oaep decrypt/keygen,modstate4整组get/set对共享helper,全单helper value无prelude/status/条件名),语料23条/8例/17名(netx7/1/7 refs38字节1321,rsa8/5/6 refs84字节3224,modstate8/2/4 refs36字节1078),core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测首例前空白行2共8条其余1共15条,unnamed_root false),独立cut标记extern_core_netx_rsa_modstate_cut(段116-121批shadow期保持cut),公式23/23 exact,refs158,字节5623,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_netx_rsa_modstate_cut,逐条目守卫回退):语料fam_aligned94316->94339/94606(+23 est逐条合,named+23至59001,declared/families/entries各+23),fam_uncovered290->267,ref_edges_source/text_sa各+158,span exact+23字节+5623,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94339,span_piece_covered0;十一形std含2 modstate条目aligned231->233/uncovered3->1,其余不变;等价:改前基线现读合段121 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist122 7名(netx broadcast/shutdown+rsa jwk_to_spki/pkcs1_sign/generate_keypair+modstate get/set_u64程序,extern_core声明逐字核aligned933/uncovered1 ed25519 core残差/named610/unnamed323/families27/declared591/span933 exact/fine934/derived0/closure_extra3,arity-fallback rsa_spki_to_jwk登记weak非core,条件声明:空/ed25519-only/arity-fallback程序不登记extern_core且17名全量合成程序roots=17名aligned942/uncovered1/families36/declared600/ref组差0,合成shadow/切语义(modstate_get形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin120/121绝对记账同步(netx_shutdown残差现aligned,+1 aligned/named/families/declared/span,uncovered1->0,fine_anchored不变;A4首跑820/0含新7名与同步后旧pin全ok);suite分段定版2608/1/0非full(A=main首段33调用计数门控四段450+449/1+450+820=2169/1,B=31调用426/0,尾=3调用13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓,test_sci.ml已还原pin版md5 98541af0;A4先行单独跑820/0含pin122 7名与同步旧pin120/121全ok;A2唯一失败emit_c core_http_client复跑两次同失败,基线emit_c单例533亦同失败,非本段回归;A1/A3/B/尾日志与段121逐字节同);478全扫首扫定版match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,timeout10例与段121定版逐例同分类逐例同,生成C与基线逐字节同非本段回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log160->161末条blocklist122-extern-core-netx-rsa-modstate-batch ruling102468 type改 entry_id-,layers不变;证据known-fork-registry-blocklist122-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered267条名/判定/引用+未覆盖span267(extern core-link root267唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(sa_ecdsa7+sa_x5095+sa_ed25519 5+sa_time5小组合批,或fs余42名file/read/write/dir/watch,或sa_std_ssh140/sa_std_tls50切分,core_batch_refs表逐臂扩,含prelude/条件臂著录局部名与条件名,shadow零差切)或刀五障碍清单核销;族维护纪律:netx/rsa/modstate臂value/helper/守卫改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102468,
  "segment": "blocklist122-extern-core-netx-rsa-modstate-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第八批段(muse102646段122入账aef071d4,裁段123 ecdsa7+x509 5+ed25519 5+time5合批;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线只做内部登记,bin/与lib/compile.ml零diff):probe现读267构成(段115残差集去global84与段117批84名与段118批53名与段119批54名与段120批69名与段121批25名与段122批17名,363例语料,基线现读合段122 final fam94339/uncovered267十一形427630):core267条/51例/126名,refs1549,字节47593,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,sa_ecdsa7/4/6,sa_x5095/1/5,sa_ed25519 5/2/5,sa_time5/3/3;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_std_process11/4/5,sa_std_ws9/2/9,sa_ecdsa_p256 5/3/4,sa_std_http2 5/1/5,sa_std_net5/3/5;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个267条;定批ecdsa7+x509 5+ed25519 5+time5合批(muse裁):19臂逐臂著录(ecdsa6语料名p256 spki/sign/verify/verify_prehashed+signature der/raw互转,x509 5 spki/subject共享helper+subject_cn/public_key/validity,ed25519 5 spki/pkcs8/public_key/sign/verify,time3语料名instant/cpu共享helper+sleep_ms,全单helper value无prelude/status/条件名),语料22条/9例/19名(ecdsa7/4/6 refs49字节1826,x509 5/1/5 refs40字节1475,ed25519 5/2/5 refs32字节1146,time5/3/3 refs16字节488),core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status,slot_type/return cast无sa名),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测首例前空白行2共8条其余1共14条,unnamed_root false),独立cut标记extern_core_ecdsa_x509_ed25519_time_cut(段116-122批shadow期保持cut),公式22/22 exact,refs137,字节4935,fallible/sa_fr0;shadow双跑首轮全零差才切默认(翻extern_core_ecdsa_x509_ed25519_time_cut,逐条目守卫回退):语料fam_aligned94339->94361/94606(+22 est逐条合,named+22至59023,declared/families/entries各+22),fam_uncovered267->245,ref_edges_source/text_sa各+137,span exact+22字节+4935,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94361,span_piece_covered0;十一形无本批条目读数不变;等价:改前基线现读合段122 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist123 7名(ecdsa p256_sign/der_to_raw+ed25519_sign+time instant_ns/sleep_ms+x509 spki/validity程序,extern_core声明逐字核aligned500/uncovered1 aes_gcm core残差/named367/unnamed133/families27/declared351/span500 exact/fine501/derived0/closure_extra0,arity-fallback x509_subject登记weak非core,条件声明:空/aes-only/arity-fallback程序不登记extern_core且19名全量合成程序roots=19名aligned511/uncovered1/families38/declared362/ref组差0,合成shadow/切语义(time_sleep_ms形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin122绝对记账同步(ed25519_sign残差现aligned,+1 aligned/named/families/declared/span,uncovered1->0,fine_anchored不变;A4首跑827/0含新7名与同步后旧pin全ok);suite分段定版2616/0/0非full(A450+450+450+827=2177/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 4f751967;A4首跑827/0含blocklist123 7名与同步旧pin122全ok;A2段122唯一fail core_http_client loopback本轮450/0未复现;A3/B/尾日志与段122逐字节同,A1 623行md5 5c417366,A2 631行1ffaca1d,A4 1008行d1cb6f2a;TMPDIR落.tmp/blocklist123/tmpdir;A1-A3首轮外层timeout590在A3中途截断致test_sci.ml暂留门控版,已由基线+genpin123重建md5 4f751967复核,A3单独重跑450/0);478全扫(默认双开corpus475+examples3,interp对build-c+cc,单例5s,3并发):首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11(29755ec96b interp超时,段122为match),复扫定版match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10与段122定版逐例同分类逐例同,生成C与基线逐字节同非本段回归;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log161->162末条blocklist123-extern-core-ecdsa-x509-ed25519-time-batch ruling102646 type改 entry_id-,layers不变;证据known-fork-registry-blocklist123-evidence-20261228.jsonl 12行;残差:刀五仍未做,障碍fam_uncovered245条名/判定/引用+未覆盖span245(extern core-link root245唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批建议待muse裁:core分批续(fs余42名file/read/write/dir/watch,或sa_std_ssh140/sa_std_tls50切分,或pthread/fd/signal/aes/bcrypt/io小组合批,core_batch_refs表逐臂扩,含prelude/条件臂著录局部名与条件名,shadow零差切)或刀五障碍清单核销;族维护纪律:ecdsa/x509/ed25519/time臂value/helper/守卫改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102646,
  "segment": "blocklist123-extern-core-ecdsa-x509-ed25519-time-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "分TU/流式立项probe+设计与三weak stub真实现段(muse102728裁定段123完后分TU/流式立项优先于下一extern批,试拼冻结面不让路等BEAR结论,L_SET等komodo修三weak stub ruili补,102793续段124;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线,bin/与lib/compile.ml零diff,不合并ruili-c):DESIGN-ruili-c-blocklist124-tu-stream-thr-stubs-20261228.md 206行(checkpoint 8da1fbe):三名sa_sigprocmask/sa_thr_create/sa_thr_join在本树lib/全无无pin语义可镜像,声明与hello.sa调用点语义(how0/2=SIG_BLOCK/SIG_SETMASK,create失败-errno,join out=entry返回码,entry形u64(*)(u64));真补core_externs增三名+emit_core三臂(arity守卫n>=3/4/2,守卫下weak stub)+core_batch_refs三臂独立cut标记extern_core_thr_spawn_cut+条件chunk thr_spawn_decl(仅声明三名之一时发,不进thr chunk本体,存量程序字节不变);语义取舍登记待裁:mask位序取内核sigset bit=signo-1(备选bit=signo与signal_pending对齐须裁),entry/out空-22不创建,stack<16384走默认栈,handle=pthread_t原值,join out=entry码,非linux pthread_sigmask逐位构造,windows-38 ENOSYS降级,interp无三名补名归属待裁,build-c不带-lpthread既有暴露面登记不扩大;shadow be3541b双跑零差后cut 6cee52f翻extern_core_thr_spawn_cut,pin 3239089 blocklist124 7名(family_covers三体extern_core声明逐字核refs SA_CORE_LINK+自名+helper+sa_p<i>逐参,aligned257/uncovered1 aes_gcm core残差/named174/unnamed83/families15/declared158/span257 exact/fine258/derived0/closure_extra0/ws[2,1,1]/piece1,decl_conditional,synthetic_shadow_uncut,verdict_eq_text,accounting,escapes_independent,report_fields_byte_eq);trio真跑build-c+cc rc0(sigprocmask全1屏蔽+old回环,8MiB栈create,join收42,SETMASK恢复,生成C无三名weak stub);分TU probe合成缩放(N函数每34指令1/7跨call,build-c默认shrink+constpool):2000/1371140B/1.27s/153.2MB,4000/2744570B/2.87s/284.0MB,8000/5491425B/6.98s/541.7MB,16000/10997997B/20.12s/1059.6MB,32000/22019713B/62.34s/2094.0MB,默认C恒17813(shrink只留可达),未shrink N=16000 C52653658B=SA4.8倍,墙钟翻倍x2.26/2.43/2.88/3.10指数1.17->1.63趋二次,RSS约95MB/1MB SA;分相N=16000 check4.76s/231MB,默认20.12s/1059.6MB,SHRINK=0 19.31s,CONSTPOOL=0 20.17s,BLOCKLIST=0 13.20s/612.1MB(blocklist+shrink+constpool记账约6.9s/448MB);热点全文string驻留+全文分析+64MiB cap lib/util.ml:137;设计待裁不切默认:A函数级分TU/B流式单TU(可达性预分析前移刀五方向)/C前端分片,冻结面关系与待裁清单四项(三stub语义四问,分TU选型粒度,cap政策与符号面,试拼结论前shadow先行与否)登记不自裁,本段分TU零默认输出形状变化;等价:基线a33063d现读合段123 final(fam94361/uncovered245十一形427630),shadow/final十一形44份+语料1452份md5逐份同基线(语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),dual deltas全0,fam_aligned94361/94606与uncovered245不变(语料无三名),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线;suite分段定版2623/0/0非full(A450+450+450+834=2184/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 eb783c03;A4含blocklist124 7名全ok;A2首轮449/1 FAIL emit_c core_http_client_sse loopback抖动,单独复跑450/0定版,A2/A3/B/尾日志与段123逐字节同(md5 1ffaca1d/234c347d/c6cf2b7d/e8e34230),A1 631行9d453a81,A4 1015行8432ce50;TMPDIR落.tmp/blocklist124/tmpdir;A段首轮外层timeout590在A3中途截断致test_sci.ml暂留门控版,git checkout还原md5 eb783c03复核后A3单独重跑450/0);478全扫(默认双开corpus475+examples3,interp对build-c+cc,单例5s,3并发)match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,与段123定版逐例分类差0;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log162->163末条blocklist124-tu-stream-thr-spawn-stubs ruling102728 type改 entry_id-,layers不变;证据known-fork-registry-blocklist124-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered245 extern core-link root唯一残差不变,47类型差待BEAR;待裁:muse/BEAR/komodo四项(见DESIGN),下一extern批或分TU shadow先行待muse裁不自派;族维护纪律:三臂value/helper/arity守卫与thr_spawn chunk改体须同步core_batch_refs/thr_spawn_decl,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102728,
  "segment": "blocklist124-tu-stream-thr-spawn-stubs",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "三stub语义按裁定核+shadow预分析/流式等价先行段(muse102960裁定:mask位序bit=signo-1 POSIX,out空EINVAL-22,stack0默认8MiB,interp补名归ruili;cap按真实规模放行不设硬顶/符号面static改外部/helper归emit_c为已裁设计参数,A/B/C未定前不切默认输出形状只登记;A/B/C一句话watch已relay102966本段不重发;shadow预分析+流式等价先行不等试拼结论;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线,bin/与lib/compile.ml对基线69ec61c2 diff0行,不合并ruili-c):DESIGN-ruili-c-blocklist125-thr-stubs-shadow-stream-20261228.md checkpoint daf0f4b;三stub逐条核真跑:mask位序段124已合(linux rt_sigprocmask sigset原形/非linux pthread_sigmask逐位1<<(i-1)),探针mask C/interp rc0(SIGINT bit1=2 block/query/unblock old回环,全1屏蔽后query清SIGKILL bit8/SIGSTOP bit18,非法how99返-22且old不写,old空成功不写);out空裁定指thr_create的&out(段124待裁问句),现已-22不创建确认,sigprocmask old空/thr_join out空为POSIX合法形保持成功不写并真跑登记,若muse口径为三out全-22待纠;stack0修显式pthread_attr_setstacksize(8388608)(现默认栈通常8MiB但不保证),非零>=16384按值,非零小值保持默认登记,真跑stack0 create/join收42+生成C文本含8388608(默认栈亦常8MiB运行时不可分辨如实写);真缺陷二修:linux syscall()失败返-1+errno,段124 helper返-1非-errno,修为函数体内局部声明__errno_location返-errno(不增piece/refs);三helper int32_t改int64_t使-22/-3符号扩展入槽同fd_write先例(原零扩展0xFFFFFFEA与interp -22等值比较不一致);interp补三名lib/interp.ml:thr_sigmask状态初0,how0/1/2 block/unblock/setmask,非法how-22不写old不改mask,不可屏蔽位清除;thr_create同步模型(pthread_spawn先例)entry非VFn/out空-22不跑,新线程TLS0+mask继承创建者,跑完恢复创建者TLS/mask不串,结果存thread_results,handle写out,stack不建模(超大stack C可失败interp不失败登记);thr_join命中写out(out空不写)移除返0,无效/重复join返-3 ESRCH(C真跑repeat/join0 rc97=-3+100,garbage handle C段错误UB interp-3登记差);双跑对账mask/thr rc0/0,repeat/join0 97/97,trio原形interp rc0;shadow预分析lib/emit_c.ml shadow125_preanalyze:SA module函数级引用图(定义函数+const节点,Call/Const_ref/Borrow与base字符串位/vtable slots边,根main+export或无main全定义同extra_roots口径)闭包保留集对现shrink判定Bk_user_func保留集,env SA_EMIT_C_SHADOW125_REPORT门控默认关只读零输出变化;语料363例defined451/roots363/edges1212/extern_edges3852,pre_retained450=shrink_retained450/both450/pre_only0/shrink_only0函数面全合,const pre1111/shrink1161/pre_only0/shrink_only50(19例,shrink文本面多留const登记不冒充全保留集,helper/core面不在函数级图内);流式等价shadow125_stream_equiv:最终生成串定长65536分段+行界>=8192分段写临时文件md5对整串,语料363例四模式全等(逃生口径stream_bytes32390255/fixed段700/line段4134),整串仍驻留whole_resident=true只证等价不宣称内存收益,真流式待A/B/C裁定;十一形shadow四形+合成形pre/shrink全合;pin blocklist125 6名(trio_text_ruling/interp_mask_probe/interp_thr_probe/shadow_synthetic/stream_equiv/shadow_report_zero_output;A4首轮839/1 stream_equiv文本未跨64KiB段fc=1 pin自身缺陷,修8000行窄跑16/0后A4重跑840/0定版,首轮日志保留);等价:十一形四模式44份+语料363例四模式1452份md5逐份同段124 final(默认427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,fam_aligned94361/94606 uncovered245不变(语料无三名,stack0/返回宽修只改声明三名程序文本);suite分段定版2629/0/0非full(A450+450+450+840=2190/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 0d91a43c;A4含blocklist125 6名全ok;A1/A2/A3/B/尾日志md5与段124同(9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230),A4 1021行beac7c22;TMPDIR落.tmp/blocklist125/tmpdir;A段首轮运行时重启中断于A2中途,test_sci.ml暂留门控版已git checkout还原md5复核,A2起逐段重跑);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,与段124逐例分类差0;登记表entries/candidates/tombstones23/0/18不变,change_log163->164末条blocklist125-thr-stubs-shadow-stream ruling102960 type改 entry_id-,layers不变;证据known-fork-registry-blocklist125-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered245不变,47类型差待BEAR,A/B/C待Jev裁,cap/static/helper已裁参数待A/B/C后另段实施;held与SAB未动,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102960,
  "segment": "blocklist125-thr-stubs-shadow-stream",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "分TU A函数级shadow实现段(muse102980 Jev裁定选A函数级0.77/B0.03/C0.20,shadow等价先行零默认变化;103093口径裁定POSIX合法形成功不写续段126;102960已裁参数cap按真实规模不设硬顶/符号面static改外部/helper归emit_c;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线,bin/与lib/compile.ml对基线8d54e6b8 diff0行,不合并ruili-c):DESIGN-ruili-c-blocklist126-tu-a-shadow-20261228.md checkpoint a86e349+修订b06169a(138行);shadow发射lib/emit_c.ml shadow126:env SA_EMIT_C_TU126_DIR门控默认关,emit_c/emit_c_opt签名与返回字节不变,开时额外写sa_tu_common.h+sa_tu_runtime.c+sa_tu_NNNN.c分片+sa_tu_manifest.json;粒度env FUNCS默认64/BYTES默认262144超限关片单函数超限自成一TU,登记可调不宣称最优;分区源默认=block-list shrink后文本+kept-chunk map重映射Bk_user_func span(死用户函数随shrink判定丢弃manifest dropped_funcs登记,与单TU同口径;shrink关/blocklist逃生=未shrink全文死函数亦分片登记),pre-constpool文本,行为等价对账非字节等价;helper/core/weak/const/main wrapper集中runtime TU一份(选集中不选weak每TU:registry/glock/const shadow/TLS static状态须单例,weak每TU复制状态或链接器选一定义而其余TU static仍分裂),core weak只runtime一份sa_std强符号覆盖不变;static改外部:顶层brace depth0 static/inline/SA_INLINE去(行首与constructor形,#define体内static/inline/SA_INLINE一并去宏helper SA_CX_TK_WRAP* 32bc159宏名保留,SA_CORE_LINK非GNU static回退同去),SA_CORE_LINK/SA_WEAK弱属性保留,函数内static局部不动,sa_前缀全局唯一跨TU直呼;共享头:guard+runtime顶层声明面抽取去重(pp行按序+条件栈,struct/union/enum/typedef原文,函数头转声明,变量/const数组转extern去初始化器,声明去SA_WEAK/SA_CORE_LINK/SA_UNUSED/SA_INLINE,去重键含pp条件栈平台变体不互吞,定义宏调用不进头),runtime不include common头自含,分片只include common头+本片函数;等价探针.tmp/blocklist126/tu_probe.py:十一形+synth(跨函数call/const/vtable/export)+trio共13形xFUNCS=1/默认粒度=26例单TU vs多TU cc编译链接运行rc/stdout/stderr全同26/26,env开默认字节同26/26,强符号重名0弱重名0链接全解;语料478 sweep match确定性子集80例FUNCS=1同口径80/80全同强弱重名0(子集多为单用户函数,max shards5如实写);缩放合成可达链2000/4000/8000函数:分片32/63/126,runtime 71901/141901/281901,header 70366/140366/280366,单TU cc 1.04/2.21/4.82s vs多TU串行2.8/5.67/12.39s并行-j4 1.9/4.25/8.97s(多TU cc墙钟未胜单TU:每片include全声明面头重复解析+runtime重复,头面随函数数线性涨,登记不宣称收益;emit 0.87/2.28/6.64s,run rc同87/229/198);cap不设硬顶只登记:64MiB源cap lib/util.ml未动未切,分片cap为TU粒度非源cap,切默认时cap按片/总量待裁;pin blocklist126 5名(partition_synthetic/shard_caps/externalize/header_extract/tu_env_zero_output,A4含5名全ok);等价:十一形四模式44份+语料363例四模式1452份md5逐份同段125 final(默认427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,dual/shadow字段与段125逐例同,fam_aligned94361/94606 uncovered245不变;suite分段定版2634/0/0非full(A450+450+450+845=2195/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 d18c82dc;A1/A2/A3/B/尾日志md5与段125同(9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230),A4 1026行8ab9d243含blocklist126 5名;TMPDIR落.tmp/blocklist126/tmpdir;A1-A3链首跑560s外层timeout中断于A3中途,test_sci.ml暂留门控版已git checkout还原md5复核,A3单独重跑定版);478全扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,唯一分类差29755ec96bmatch->timeout(interp 5s限负载抖动,单跑interp rc0 1.56s/C rc0),有效口径match345/timeout10与段125逐例分类差0;登记表entries/candidates/tombstones23/0/18不变,change_log164->165末条blocklist126-tu-a-shadow ruling102980 type改 entry_id-,layers不变;证据known-fork-registry-blocklist126-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered245不变,47类型差待BEAR,多TU未切默认(build-c接线冻结,驱动只走探针脚本),多TU cc墙钟未胜单TU头面重复解析为切默认前登记项,SA_INLINE去后shadow性能差登记;held与SAB未动,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 102980,
  "segment": "blocklist126-tu-a-shadow",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "头文件瘦身shadow段(muse103176裁定段127头文件瘦身前置声明最小化/PCH,目标多TU胜单TU,shadow等价不变;47类型差待BEAR,held与SAB不碰,BEAR试拼期冻结emit_c接口与build-c接线,bin/与lib/compile.ml对基线6acd781f diff0行,不合并ruili-c):DESIGN-ruili-c-blocklist127-header-slim-20261228.md checkpoint 465ad91(150行);probe定刀:全头99.5%为用户前置声明(8000档280366字节中278914),最小头/PCH/粒度单独或组合(外部符号面不变)仍不胜单TU(8000档64/片全头串行12.41/并行-j4 9.29,最小头10.45/8.26,PCH 10.53/7.58,512/片最小头8.09/5.83,单TU 4.65量级),根因单TU用户函数static的-O1单调用者内联+死消除,段126 static改外部后IPA消除全失串行总CPU约8.1s对单TU 4.65s;LTO对照512/片最小头编译并行2.4+链接-flto=4 1.9=4.3勉强胜但与增量/并行模型冲突登记不采;PCH登记不采:与最小头同量级收益,.gch 8390634字节,flags/宏严格绑定,gcc/clang不互通,与每片最小头不兼容无复用;定刀引用图驱动声明面+链接面最小化:用户函数仅被runtime真引用(原型行不算)/其他片引用/头pp类型行引用/root(export/无main全部定义extra_roots口径)时外部,其余恢复static(定义+本片头声明),runtime未真引用用户原型行删除,每片头只带本片标识符集引用声明(pp/typedef/struct/宏调用声明恒保留,pp条件栈原序只删声明行),粒度默认256函数/1MiB;shadow发射lib/emit_c.ml shadow127复用段126分区后变换:env SA_EMIT_C_TU127_DIR门控默认关,emit_c/emit_c_opt签名与返回字节不变,段126 env行为不变,开时写sa_tu_common.h全头+sa_tu_runtime.c原型最小化+sa_tu_hNNNN.h每片最小头+sa_tu_NNNN.c分片+sa_tu_manifest.json(segment127/relay103176,外部/static函数数,每片头字节),粒度env FUNCS默认256/BYTES默认1048576;引用判定标识符集扫描去注释字符串内容亦扫假阳性只多保留外部安全侧,宏定义pp行/typedef/struct行恒保留且标识符视为全片引用,声明名提取失败/宏调用声明/typedef/struct/函数指针extern恒保留,root恒外部库形符号面不缩,helper/core/weak定义仍集中runtime外部weak覆盖语义不动,SA_INLINE仍去除static恢复只加static不加inline;等价探针.tmp/blocklist127/tu_probe.py:十三形xFUNCS=1/默认粒度=26例单TU vs多TU rc/stdout/stderr全同26/26,env开默认字节同26/26,强弱重名0链接全解,max shards5;语料子集80例FUNCS=1同口径80/80全同强弱重名0链接全解(子集多为单用户函数max shards5如实写);缩放合成可达链2000/4000/8000函数默认粒度256/片:分片8/16/32,runtime 3011/3011/3011(段126 71901/141901/281901),每片最小头合计94068/189228/379548,全头70366/140366/280366,外部/static函数9/1992,17/3984,33/7968,emit 1.02/2.53/6.72s,单TU cc 0.99/2.19/4.90s vs多TU串行1.10/2.18/4.37s并行-j4 0.84/1.57/3.38s(两轮单TU 0.99/1.12,2.19/2.31,4.90/4.92;串行1.10/1.08,2.18/2.27,4.37/4.26;并行0.84/0.69,1.57/1.50,3.38/3.53),多TU并行-j4三档全胜单TU,串行8000胜2000/4000约平,run rc同87/229/198,nproc=4合成口径;pin blocklist127 5名(min_header_synthetic/static_restore/cross_shard_external/runtime_proto_min/tu_env_zero_output,A4含5名全ok);等价:十一形四模式44份+语料363例四模式1452份md5逐份同段126 final(默认427630,语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),dual/shadow字段与段126逐例同,corpus-final行集差0,final-report逐字节同,fam_aligned94361/94606 uncovered245不变;suite分段定版2639/0/0非full(A450+450+450+850=2200/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原30950ed版md5 8fc887bd;A1/A2/A3/B/尾日志md5与段126同(9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230),A4 1031行930d6eeb含blocklist127 5名;TMPDIR落.tmp/blocklist127/tmpdir;原worker取消中断时test_sci.ml暂留B段门控版已git checkout还原md5复核,B/尾由续跑worker重跑定版);478全扫首扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,与段126逐例分类差0,29755ec96b单跑interp rc0 3.94s墙钟负载下/C rc0,有效口径match345/timeout10;登记表entries/candidates/tombstones23/0/18不变,change_log165->166末条blocklist127-header-slim-shadow ruling103176 type改 entry_id-,layers不变;证据known-fork-registry-blocklist127-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered245不变,47类型差待BEAR,多TU未切默认(build-c接线冻结,驱动只走探针脚本,切默认待试拼结论+muse裁cap按片/总量/粒度),helper仅runtime内引用再static化登记不做,SA_INLINE去后shadow性能差登记,shrink关死函数分片引用与constpool池化文本不进分区源登记延续;held与SAB未动,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103176,
  "segment": "blocklist127-header-slim-shadow",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "多TU切默认段(muse103300裁定多TU切默认cap256函数/片,段128做切换+试拼;47类型差待BEAR,held与SAB不碰,试拼期冻结emit_c接口与build-c接线,本次为103300授权的唯一接口面变更,不合并ruili-c不动BEAR分支):DESIGN-ruili-c-blocklist128-tu-default-20261228.md checkpoint 81a2fc1;切换lib/emit_c.ml+bin/main.ml:段126分区+段127最小头/static恢复形态切build-c默认,cap256函数/1MiB每片单函数超限自成一片;新增对外入口emit_c_files_opt~shrink~constpool~out_name:(文件名,内容)list,emit_c/emit_c_opt签名与返回字节不变(单TU字符串API保留),内部抽emit_c_prepare共享计算(report/shadow env副作用顺序不变),shadow127_partition加~prefix形参(shadow入口签名与sa_tu命名逐字节不变,默认prefix由-o stem派生<stem>_tu,guard大写派生);bin/main.ml do_build_c改走emit_c_files_opt写-o所在目录,多片stderr一行提示,usage两处同步;lib/compile.ml 0行;输出形状:分区<=1片只写-o一份=段127默认单TU逐字节同(constpool已应用),>=2片-o本身=runtime TU(helper/core/weak/main wrapper集中)+<stem>_tu_NNNN.c分片+<stem>_tu_hNNNN.h每片最小头+<stem>_tu_manifest.json(segment128/relay103300/片表/compile_files),编译cc -std=c99 -O1 <out> <stem>_tu_*.c -lm或逐片-c并行后链接;多片源pre-constpool文本(段126登记延续)语义等价非字节等价;回退SA_EMIT_C_SINGLE_TU=1强制单文件逐字节同段127,SA_EMIT_C_TU_FUNCS覆盖cap(探针强制多片,登记可调),TU126/TU127 shadow env语义不变;等价探针.tmp/blocklist128/tu_probe.py:13形xTU_FUNCS=1/默认cap=26例默认多TU vs SINGLE_TU单TU rc/stdout/stderr全同26/26强弱重名0链接全解(cap1 max shards5,capdef13形全单片逐字节同);语料子集80例TU_FUNCS=1同口径80/80全同强弱重名0链接全解(首跑79/80,29755ec96b单跑超时负载抖动同字节单片,重跑80/80);hello默认build-c rc0 cc运行rc0输出hello,saasm与SINGLE_TU逐字节同;chain300默认2片(256+45)manifest segment128,cc链接运行rc0与单TU同;缩放默认路径抽4000档:16片外部/static17/3984 runtime3011最小头合计189228,emit默认2.48s/单TU2.06s,cc单TU2.18/2.18s串行2.20/2.23s并行-j4 1.70/1.68s并行胜单TU,run rc同229;段127三档2000/4000/8000并行0.84/1.57/3.38对单TU0.99/2.19/4.90引用不重跑;md5变化范围:十一形四模式44份+语料363例四模式1452份默认输出与段127逐份同(全单片,语料四模式默认多片0例,单TU API md5/dual/shadow逐例差0,默认427630语料逃生32390255/shrink_only17620004/pool_only32385693/默认17616826),变化只在>256函数真多片程序(合成chain300/4000形状变runtime+分片+头+manifest);pin blocklist128 5名(small_single_byte_eq/forced_multi_files/single_tu_escape/cap256_default/shadow127_compat,A4含5名全ok);suite分段定版2644/0/0非full(A450+450+450+855=2205/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 d373d168;A1/A2/A3/B/尾日志md5与段127同9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 1036行16d4339d含blocklist128 5名;TMPDIR落.tmp/blocklist128/tmpdir;A链首跑外层540s timeout中断于A3中途test_sci.ml暂留门控版已git checkout还原md5复核,A3/A4单独重跑定版);478全扫默认路径驱动(manifest compile_files全编译)首扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,29755ec96b+cf492840ed单跑interp/C rc0 stdout同,有效口径match345/timeout10与段127有效口径逐例分类差0,默认多片0例;试拼增量相对段101头3624355:git diff --stat lib/emit_c.ml bin/ lib/compile.ml=emit_c 12220行变更(+9387/-2859内部实现为主,顶层名新增56删除0,其中接口面仅emit_c_files_opt,emit_c_prepare/prepared与shadow126/127_partition等为内部但无.mli故暴露,emit_c/emit_c_opt签名不变),bin/main.ml 26行(全为本段do_build_c+usage,段102-127 bin零触),lib/compile.ml 0行;相关lib/interp.ml+75行(段125 thr trio内部),test/test_sci.ml+9131行pin,registry/evidence/RESULT/DESIGN文档;供BEAR选择性移植,不实际合并;登记表entries/candidates/tombstones23/0/18不变,change_log166->167末条blocklist128-tu-default ruling103300 type改 entry_id-,layers不变;证据known-fork-registry-blocklist128-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered245不变,47类型差待BEAR,多片源pre-constpool与SA_INLINE去除登记延续,emit_c字符串API仍单TU(嵌入方切多TU须改走emit_c_files_opt,登记),held与SAB未动,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103300,
  "segment": "blocklist128-tu-default",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "emit_c extern core-link root分批登记第九批段(muse103383段128入账e041db6f,下一段自选;用户2026-12-28定分批清零后紧随刀五,本段不做刀五;47类型差待BEAR,held与SAB不碰,接口面零新增emit_c_files_opt签名不动,bin/与lib/compile.ml零diff,lib/emit_c.ml仅内部登记表):probe现读245构成(段115残差集SA_CORE_LINK581去sa_global与段117-123批名,363例语料,基线现读合段128 final fam94361/uncovered245十一形427630):core245条/42例/107名,refs1412,字节42658,fallible/sa_fr0例,anchored全true;前缀组sa_std222/30/94,pthread_spawn3,sa_pthread3,sa_fd3,sa_signal3,aes/bcrypt/io各2;depth3 sa_std_ssh140/16/26,sa_std_tls50/3/42,sa_std_process11/4/5,sa_std_ws9/2/9,sa_std_http2 5,sa_std_net5;段123建议fs余42名已不存在(fs仅1条)如实更正;extra refs(SA_CORE_LINK/自名/sa_p*/sa_fallible/sa_fr外)每条1个245条;定批sa_std_tls切分第一刀tls_client11+tls_shaped16合批(自选):25臂逐臂著录(client11语料名connect/connect_config/start_tls/add_ca_file/read/write/close/status_json/buffer_data/len/free,shaped14语料名start_tls/read/write/close/negotiated/peer/session_blob/ja3/ja3_string/ja4/buffer_data/len/free/supported,全单helper value无prelude/status/条件名),语料27条/2例/25名(client11/1/11 refs62字节2221,shaped16/2/14 refs90字节2693),core_batch_refs逐臂按发射条件著录refs(SA_CORE_LINK+自名+helper+每参sa_p<i>+sa_fallible iff fallible-or-status+sa_fr iff status),arity守卫镜像臂,守卫下走weak stub登记;每体extern_core动态族(root_names=[sanitize名],段115 root_names通道,group_braces单piece,ws_prefix发射点实测双换行头1条其余单换行26条,unnamed_root false),独立cut标记extern_core_tls_client_shaped_cut(段116-124批shadow期保持cut),公式27/27 exact,refs152,字节4914,fallible/sa_fr0;tls_server23条留下批;shadow双跑首轮全零差才切默认(翻extern_core_tls_client_shaped_cut,逐条目守卫回退):语料fam_aligned94361->94388/94606(+27 est逐条合,named+27至59050,declared/families/entries各+27),fam_uncovered245->218,ref_edges_source/text_sa各+152,span exact+27字节+4914,fam名/判定/straddle/declared-missing/overlap与ref组/closure/decl/fallback/ws全0增量,ref_closure_extra1031不变,fine_anchored94606/fine_derived0不变;切后fam_verdict_from_family=ref_from_family=span_from_family=span_covered=94388,span_piece_covered0;十一形无本批条目读数不变;等价:改前基线现读合段128 final,shadow/切后/final复跑十一形44份+语料1452份md5逐份同基线,逃生SA_EMIT_C_BLOCKLIST=0十一形同基线,三逃生独立不变;pin blocklist129 7名(client connect/add_ca_file/status_json+shaped start_tls/negotiated_json/hello_ja3/supported程序,extern_core声明逐字核aligned307/uncovered1 aes_gcm core残差/named235/unnamed72/families22/declared218/span307 exact/fine308/derived0/closure_extra5,arity-fallback client_read登记weak非core,条件声明:空/aes-only/arity-fallback程序不登记extern_core且25名全量合成程序roots=25名aligned324/uncovered1/families39/declared235/ref组差0,合成shadow/切语义(shaped_supported形),判定=文本判定,分账恒等,逃生独立,REPORT字段字节不变);旧pin无tls名残差绝对记账无同步;suite分段定版2651/0/0非full(A450+450+450+862=2212/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 5b74c64d;A1/A2/A3/B/尾日志md5与段128同9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 1043行ab7e2551含blocklist129 7名;TMPDIR落.tmp/blocklist129/tmpdir;A2首跑449/1唯一失败emit_c core_http_client loopback例,重跑450/0未复现,生成C与基线逐字节同如实记录);478全扫(默认双开,corpus475+examples3,interp对build-c+cc,单例5s,3并发)match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,与段128有效口径match345/timeout10同,生成C与基线逐字节同;登记表entries/candidates/tombstones23/0/18不变(无守卫面变更不退役),change_log167->168末条blocklist129-extern-core-tls-client-shaped-batch ruling103383 type改 entry_id-,layers不变;证据known-fork-registry-blocklist129-evidence-20261228.jsonl 12行;残差:刀五仍未做(分批清零后紧随),障碍fam_uncovered218条名/判定/引用+未覆盖span218(extern core-link root218唯一残差,weak/header/other清零,fine_derived清零),47类型差待BEAR;下一批:tls_server23条或ssh140切分或process/ws/http2/net/小名组合,core_batch_refs表逐臂扩,shadow零差切;族维护纪律:tls_client/shaped臂value/helper/守卫改体须同步core_batch_refs,漂移时group/closure/span计数先报自动回退不静默错剪;ambig/constpool体积不宣称,生成C字节与二进制体积分开;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103383,
  "segment": "blocklist129-extern-core-tls-client-shaped-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "流式读入+separate units接口shadow段(muse103535裁定流式读入+separate units接口cap不抬prepare分片驻留逐TU释放,103626整点催报;komodo供料103551 separate-supply 3e60aba契约+103560 chunks-only 8c6c673,本地clone无docs/SEPARATE-SUPPLY.md如实登记按relay摘要+合成夹具推进,komodo新代码未获用户运行放行未运行,盘上既有ococ194-lset.units只读量测;47类型差待BEAR,held与SAB不碰,不擅自切默认):DESIGN-ruili-c-stream130-separate-units-20261228.md checkpoint fdcedaf;probe驻留点:util read_channel_capped整文件string cap64MiB+flattener行表/指令表/sig表全量+referee全量+emit_c_prepare全文C/blocks/families/shrink/constpool多份拷贝+ep_result/ep_source双持+分区shards表+bin files全表,峰值随总规模叠加;单chunk现读List197191B/7093insts runtime583386B/16416 最大Catalog_marshal2227077B/433 hello13199insts,chunk独立parse+verify+emit成立最大约cap1/29;实施env门控shadow:SA_EMIT_C_STREAM130=1时build-c输入须chunk目录,逐chunk parse(cap逐chunk64MiB不抬)+verify+emit_c_files_opt写盘后释放Gc.full_major,manifest.json名单序定序无manifest文件名序runtime优先,产物每chunk<stem>.c(+段128分片)+stream130_manifest.json(segment130/relay103535/chunk表/总量/VmHWM);链接面:shadow激活期foreign colon-less @export声明引定义chunk sa_<name>原型不发weak stub,@export定义去static外部链接,非激活默认字节不变;接口面新增待裁逐项:env名/emit_c_stream130_dir入口/manifest字段/定序规则/每chunk runtime静态面重复(static单例分裂风险,切默认前须裁runtime唯一发射)/inits-segments链接序透传不解释;等价:合成3chunk(runtime/mid/main契约段序+manifest chunks_only/linker null/foreign/inits/segments)流式cc链接运行rc0 stdout stream130 ok与整文件concat同,per-chunk diff仅链接面;hello单chunk流式md5 ea68f57d=整文件;无env目录输入rc1同旧,env开普通文件rc1响亮;语料478四模式1452份md5+dual逐例同段129 final(fam94388/94606 uncovered218,默认17616826逃生32390255);量测ococ194-lset.units全量:373chunk源166895318B insts5289363 C549030805B产物1456文件墙钟282.03s峰值RSS291276KB,对抬cap探针600s未完约4.2GB(103531);C体积大因每chunk runtime重复发射登记不宣称,生成C与二进制分开;pin stream130 3名(chunk_dir_manifest_linkage/default_zero_change/cap_per_chunk_loud,A4含3名全ok);suite分段定版2654/0/0非full(A450+450+450+865=2215/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 939bcec2;A1/A2/A3/B/尾日志md5与段129同9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 b39de2e9含stream130 3名;TMPDIR落.tmp/stream130/tmpdir;A链首跑外层570s timeout中断于A3中途test_sci.ml暂留门控版已git checkout还原md5复核,A3孤儿进程跑完450/0,A4单独重跑定版);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout中4例单跑interp/C rc0 stdout同(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7;登记表entries/candidates/tombstones23/0/18不变,change_log168->169末条stream130-separate-units ruling103535 type改 entry_id-,layers不变;证据known-fork-registry-stream130-evidence-20261228.jsonl 12行;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认(runtime唯一发射/inits链接序/manifest字段待裁),每chunk prepare重复成本282s登记;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103535,
  "segment": "stream130-separate-units",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "流式runtime唯一发射+inits/segments链接序shadow段(muse103535流式+separate裁定,103751段130入账2b4aeb3b峰值291MB约1/14段131续runtime唯一发射;段130登记待裁(e)每chunk runtime静态面重复static单例分裂(f)inits/segments链接序透传,本段shadow内做成可核形状不切默认,env/入口/manifest字段仍待裁;47类型差待BEAR,held与SAB不碰):DESIGN-ruili-c-stream131-runtime-unique-20261228.md checkpoint 6d5ce79;probe段130产物只读:合成3chunk C52234B top-level精确重复13062B(25.0%),ococ194 373chunk主文件126247575B精确重复18120015B(14.4%主文件3.3%全部C),字节重复非主矛盾(user函数体大头)主矛盾static单例分裂registry/glock/shadow/TLS每TU一份;同名异文206名归一剥static/SA_INLINE后剩13名(TLS三变体同文件条件分支非真冲突,sa_reg_init 340变体chunk专属const注册表),generic runtime定义按名唯一成立;实施env门控shadow:SA_EMIT_C_STREAM131=1 build-c输入须chunk目录,定序/foreign/export链接面沿段130,单chunk回退段130逐字节;逐chunk parse(cap逐chunk不抬)+verify+emit_c_prepare+shadow127分区256函数/1MiB;user函数进<stem>_tu shard不变,pp/type/decl进common头union sa_stream131_common.h(按pp上下文+原文去重,上下文转换重开条件区,chunk专属sa_const extern不入头),generic定义helper/core weak/weak stub/全局/TLS/宏调用定义进runtime union按名+归一文去重同名异文保首份登记冲突,chunk专属sa_const定义/sa_const_fill族/main wrapper留chunk文件,sa_reg_init改名sa_reg_init__<stem>外链hook;carrier stem=runtime无则首chunk其<stem>.c最后写(common头+本chunk专属+union全部+sa_reg_init dispatcher按链接序调hook),其余chunk只含common头include+专属面,union只驻留runtime面有界于helper面;inits/segments:manifest.json解析两名单,segments全匹配chunk stem链接序按segments(carrier在前每chunk后跟shard)否则chunk序登记未匹配,inits全匹配stem/hook名dispatcher按inits序余者chunk序补尾否则chunk序登记原文;产物stream131_manifest.json(segment131/relay103535/chunk表/union统计/冲突/inits/segments/link_order/hooks/VmHWM)+stream131_link_order.txt逐行compile文件;修复:units首跑carrier cc失败sa_cx_guard_loud/wild重定义,根因shadow127_split_top brace-initializer declarator续扫至depth0分号吞后续函数定义(8474B片头sa_cx_overlap携guard两名),新增stream131_split_piece按真top-level边界重切(函数体闭brace切,declarator尾续至分号),修后conflicts[] carrier cc rc0;等价:合成3chunk(runtime/mid/main,inits main/mid segments全匹配)cc按link_order链接运行rc0 stdout mid/ok同段130,sa_panic定义仅carrier,dispatcher按inits序main后mid;hello单chunk回退md5 ea68f57d同段130;语料478四模式1452份md5+dual逐例同段130 final(fam94388/94606 uncovered218,默认17616826逃生32390255);量测ococ194 units全量:373chunk源166895318B insts5289363 C534100554B(较段130 549030805B减14930251B约2.7%,生成C非二进制),header3584226B union490定义188818B deduped110331 conflicts[] hooks371 link_order1085缺失0,产物1800文件墙钟285.27s峰值RSS380860KB(段130 291276KB,union+header驻留代价登记),无manifest故inits/segments未匹配登记chunk序;抽样cc -c runtime/runtime-prelude/List/List_tu_0000/Catalog_marshal全rc0,units全量链接运行未验明说;pin stream131 3名(runtime_unique_link_order/inits_dispatcher_order/single_chunk_fallback,A4含3名全ok);suite分段定版2657/0/0非full(A450+450+450+868=2218/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 78267435;A1/A2/A3/B/尾日志md5同段130 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 d90e66bf;TMPDIR落.tmp/stream131/tmpdir;A链首跑外层570s timeout中断A3中途test_sci.ml暂留门控版已git checkout还原,A3孤儿跑完450/0,A4单独重跑定版);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,timeout中3例单跑30s interp/C rc0 stdout同(acfa451075/ad9bab9cfa/e4bc24474d)有效口径match348/timeout7同段130有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log169->170末条stream131-runtime-unique-link-order ruling103751 type改 entry_id-,layers不变;证据known-fork-registry-stream131-evidence-20261228.jsonl 12行;接口待裁清单:env131名/emit_c_stream131_dir入口/common头名/carrier规则/hook命名/dispatcher形状/manifest131字段/link_order文件/inits-segments匹配规则/单chunk回退;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,header 3.58MB与峰值升至380860KB登记;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103751,
  "segment": "stream131-runtime-unique-link-order",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "env131契约shadow段(muse103895段131入账612890a下一段132不等逐项裁接口待裁清单第一项env131名SA_EMIT_C_STREAM131先做shadow/env门控默认零变化真实现带测试;held/SAB/47类型差不碰,不切流式默认):DESIGN-ruili-c-stream132-env131-contract-20261228.md checkpoint 2f4fa12;probe现读+实测:唯一读点bin/main.ml do_build_c恰=\"1\"激活,lib/emit_c.ml不读env入口无条件执行门控全在bin;非法/拼写近似值(true/yes/01/空串/\" 1\"/2)静默当关rc0默认产物md5 c522e7de与未设同,131=garbage+130=1静默降级stream130,131=1+130=garbage静默忽略,双开131优先为代码顺序副产物无登记无测试;实施13e875d单一真相源lib/emit_c.ml Emit_c.stream_env_mode_of纯解析+stream_env_mode读env,bin只接线分派lib/compile.ml diff0;合法集两变量同:未设/\"0\"关\"1\"开,其余一切值响亮拒绝Emit_error含变量名原值截断64字合法集unset,0 or 1,bin捕获error: build-c exit2(同--format未知值usage口径);两变量先各自校验任一非法即拒即使另一已开,都合法时131优先130登记为契约;选响亮拒绝非登记兜底:静默当关让shadow验证误测默认读数全错无信号,warn后当关仍产默认产物冒充shadow不取;bin级实测:未设/0+0 rc0 md5 c522e7de同probe,131=true/01 rc2,130=garbage rc2,131=1+130=garbage rc2,131=garbage+130=1 rc2,双开走stream131,131=0+130=1走stream130;hello单chunk回退md5 ea68f57de6283bccf0d2b0566e85b9b8同段131;合成3chunk c_bytes45610同段131 cc按link_order链接运行rc0 stdout mid/ok;pin stream132 3名(env131_default_off/env131_activates_and_precedence/env131_illegal_loud,A4含3名全ok);suite分段定版2660/0/0非full(A450+450+450+871=2221/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 8cce74e8;A1/A2/A3/B/尾日志md5同段131 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 e90dd400含stream132 3名;TMPDIR落.tmp/stream132/tmpdir;A链首跑外层570s timeout中断A3中途test_sci.ml暂留门控版,A3孤儿跑完450/0后git checkout还原md5复核,A4单独重跑定版);语料478四模式1452份md5+dual逐例同段131 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout中4例单跑30s interp/C rc0 stdout同(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段131有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log170->171末条stream132-env131-contract ruling103895 type改 entry_id-,layers不变;证据known-fork-registry-stream132-evidence-20261228.jsonl 11行;接口待裁清单剩余:emit_c_stream131_dir入口/common头名/carrier规则/hook命名/dispatcher形状/manifest131字段/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 103895,
  "segment": "stream132-env131-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "lib入口契约shadow段(muse104019段132入账a00cdc3 suite2660下一段清单第二项自选推进,接口待裁清单剩余第一项lib入口emit_c_stream131_dir;held/SAB/47类型差不碰,不切流式默认):DESIGN-ruili-c-stream133-lib-entry-contract-20261228.md checkpoint 6aff387;probe现读:签名shrink/constpool/dir/out_dir->string无.mli,调用点bin/main.ml do_build_c一处+test stream131 pin两处,lib内无调用compile.ml不涉;dir顶层非目录.sa为chunk manifest可选,out_dir单层mkdir或复用,返回manifest JSON同文落盘,多chunk产物每chunk stem.c+shard+common头+link_order+manifest最后写,单chunk委托stream130;probe实测缺陷:dir不存在/文件/空/无.sa已Emit_error rc1不建out_dir;out_dir父缺失Unix_error未捕获Fatal rc2,out_dir普通文件mkdir EEXIST被吞Sys_error rc1,坏第3chunk Trap rc1但前两chunk半成品落out_dir无manifest,x.sa+x_tu_0000.sa shard被chunk文件静默覆盖link_order同名两行rc0,空stem .sa rc0产.c;合法须保留a-b/a_b sanitize同形小chunk无hook rc0不可预拒,空chunk/dir=out_dir/stale不动/bad manifest静默(字段项后续);实施4290716不改名不改签名bin/main.ml零改lib/compile.ml diff0 emit逻辑零改:单一真相源lib/emit_c.ml入口契约注释+校验+staging;非法形固定序响亮Emit_error且不建不产:dir非目录/无chunk/空stem/shard名碰撞(stem等于另一stem+_tu_+至少4位数字)/out_dir空或非目录或父非既有目录;emit写out_dir内.stream131-staging-<pid>成功rename入位manifest最后提交标记,任一异常删staging原样重抛Trap/Emit_error/Sys_error类型消息不变,新建空out_dir一并移除,失败out_dir保持调用前状态stale不动;单chunk委托stream130同经staging产物逐字节不变仅补失败原子性回退形状仍后续项;bin级复测:合法2chunk rc0产物9文件逐字节同probe(manifest vm_hwm除外),nodir/filedir/empty/nonsa/outfile/outparent/dotstem/shardcoll全rc1 Emit_error指名且out_dir未建,坏chunk rc1 Trap且out_dir未建,hook同形/空chunk/dir=out_dir rc0,stale保留;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段132,hello单chunk segment130 c md5同默认;合成3chunk c_bytes45610 header7850 union85/27313 deduped232 conflicts空同段132 cc按link_order链接运行rc0 stdout mid/ok;pin stream133 4名(entry_legal_products/entry_illegal_loud_no_products/entry_failure_atomic/entry_default_zero_change,A4含4名全ok);suite分段定版2664/0/0非full(A450+450+450+875=2225/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 f32ae536;A1/A2/A3/B/尾日志md5同段132 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 f3aafb91含stream133 4名;TMPDIR落.tmp/stream133/tmpdir);语料478四模式1452份md5+dual逐例同段132 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255);478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,timeout中5例单跑30s interp/C rc0 stdout同(29755ec96b/9167d8f1f9/e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段132有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log171->172末条stream133-lib-entry-contract ruling104019 type改 entry_id-,layers不变;证据known-fork-registry-stream133-evidence-20261228.jsonl 11行;接口待裁清单剩余8项:common头名sa_stream131_common.h/carrier规则runtime优先否则首chunk/hook命名sa_reg_init__<stem>/dispatcher形状carrier内sa_reg_init顺序调hook/manifest131字段集/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,manifest损坏静默登记待字段项;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104019,
  "segment": "stream133-lib-entry-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "common头名契约shadow段(muse104183段133入账fb14857段134清单下一项自选,接口待裁清单剩余8项第一项common头名sa_stream131_common.h;held/SAB/47类型差不碰,不切流式默认):DESIGN-ruili-c-stream134-common-header-contract-20261228.md checkpoint 87a194a;probe现读:头名硬编码lib/emit_c.ml共6处字面量(非carrier include/guard三行/write_file名/carrier include)无单一真相源,改名漏一处include与落盘名静默不一致无校验;多chunk头恒写out_dir根与chunk .c同目录名与stem/dir/out_dir无关,carrier与非carrier各引号include一次,shard只include自身头,guard SA_STREAM131_COMMON_H,link_order不含头,manifest只有header_bytes无头名字段(字段项后续),单chunk回退无common(回退项后续);stem碰撞构造不可能(产物后缀.c/_tu_NNNN.c/_tu_hNNNN.h拼不出头名,shard guard形拼不出guard);probe实测缺陷:预置目录占sa_stream131_common.h(+stale+旧manifest)rc1 Sys_error Is a directory不指名且commit已rename入5文件旧manifest冒充提交标记link_order缺失,预置目录占runtime.c同形7文件入位link/manifest缺失,即段133 staging只保emit期commit期半成品;合法须保留stem=sa_stream131_common与sa_stream131_common.h rc0产物互异,两空chunk rc0 common头1483B,单chunk无common,symlink占名换链接目标不动,双重include cc rc0;引号stem时common include恒定但manifest JSON损坏登记manifest字段项;实施3444934 bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_common_header_name/guard/include常量+契约注释,6处字面量全改引用合法产物逐字节不变;commit预检rename前按名序lstat查staged产物既有占位真目录(S_DIR,symlink指目录不算rename换链接合法)即Emit_error指名产物删staging新建空out_dir一并移除out_dir保持调用前状态无一文件入位,预检全过才rename manifest最后不变;bin级复测:合法2chunk rc0产物9文件md5逐字节同probe(manifest vm_hwm除外)cc按link_order链接运行rc0,目录占common/runtime均rc1 Emit_error指名且out_dir原样(stale/旧manifest不动),特殊stem/空chunk/symlink/单chunk同probe;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段133;pin stream134 4名(common_name_contract/common_stem_no_collision/common_product_dir_loud_atomic/common_single_and_default,A4含4名全ok;pin独立根递归清理,首版借stream133根因三层目录残留致A2/A3 EEXIST已修);suite分段定版2668/0/0非full(A450+450+450+879=2229/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 6294deaf;A1/A3/B/尾日志md5同段133 9d453a81/234c347d/c6cf2b7d/e8e34230,A2 core_http_client 1 fail单索引533重跑ok网络flake,A4含stream134 4名;TMPDIR落.tmp/stream134/tmpdir);语料478四模式1452份md5+dual逐例同段133 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout中4例单跑30s interp/C rc0 stdout同(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段133有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log172->173末条stream134-common-header-contract ruling104183 type改 entry_id-,layers不变;证据known-fork-registry-stream134-evidence-20261228.jsonl 9行;接口待裁清单剩余7项:carrier规则runtime优先否则首chunk/hook命名sa_reg_init__<stem>/dispatcher形状carrier内sa_reg_init顺序调hook/manifest131字段集/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,manifest无头名字段与引号stem JSON损坏登记待字段项;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104183,
  "segment": "stream134-common-header-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "carrier规则契约shadow段(muse104417段134完工8750195段135清单下一项自选,接口待裁清单剩余7项第一项carrier规则runtime优先否则首chunk;held/SAB/47类型差不碰,不切流式默认):DESIGN-ruili-c-stream135-carrier-contract-20261229.md checkpoint 512828d;probe现读:carrier选择staged内联if List.mem runtime stems else List.hd stems无单一真相源无契约注释,bin/main.ml与lib/compile.ml不涉;stems序=stream130_chunk_names序(manifest存在时manifest内.sa出现序+未列名plain文件名序,无manifest时runtime*前缀优先+文件名序),carrier文件最后写=banner+common include+本chunk local+runtime union全部+hook声明+sa_reg_init dispatcher,非carrier只local面,manifest carrier字段与link_order首行一致,segments/inits不影响选择只影响link尾序与dispatcher调用序,单chunk不选carrier委托segment130;probe实测33形合法须保留:runtime+main carrier runtime dispatcher/banner/sa_reg_init定义仅runtime.c一份union仅carrier,aaa+zzz carrier aaa,manifest明列main前runtime后carrier仍runtime精确名优先,明列aaa前runtime2后carrier aaa明列序定首,空runtime carrier runtime union+dispatcher落空文件cc链接运行rc0,两空chunk carrier aaa dispatcher空调用定义一份,Runtime+runtime+aaa carrier runtime精确小写,单chunk回退无carrier字段,runtime.sa symlink指真文件carrier runtime,runtime.sa目录忽略carrier落首chunk,断链symlink rc1指名out_dir未建;probe缺陷一manifest存在静默翻转carrier:无manifest runtime2+aaa carrier runtime2(runtime*排序抢首)runtime-bar+runtime-foo+aaa carrier runtime-bar,但manifest.json只要存在哪怕垃圾或只有segments/inits未列名改plain序同一组chunk carrier静默翻aaa,union+dispatcher搬文件无提示且与段130自述文件名序runtime优先不一致;缺陷二重复登记双调双链:segments[main,main,runtime] link_order main TU两行dispatcher对sa_reg_init__main声明+调用两次hooks含重复名,inits重复同形;登记不改引号/反斜杠carrier stem manifest JSON损坏读回截断(字段项),carrier c_bytes只计shard空carrier记0(字段项),换chunk集重跑旧carrier残留带dispatcher(段133 stale口径),两@main双定义链接期爆,dispatcher调用序随segments/inits carrier hook不必首调(dispatcher项);实施c5317ee bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_carrier_runtime_stem=runtime+stream131_carrier_of_stems(精确小写runtime在stems则carrier之否则首chunk,空表Emit_error)+契约注释,staged改调用;缺陷一闭合stream130_chunk_names两分支共用stream130_chunk_name_compare(runtime*优先后文件名序)manifest未列名rest亦用之,明列序不变精确runtime仍优先,仅manifest存在未列全且未列名含runtime*形chunk序对齐段130自述carrier不再翻转,common头/union片序与chunk_list序随序对齐排序行集等价,stream130同函数受益默认不进;缺陷二闭合segment_order与dispatcher表stream131_dedup_first首次去重,manifest inits/segments原文与match标志不变hooks/link/dispatcher每名至多一次carrier link恰一次居首;bin级复测probe33形产物md5与改前比对225+57份仅变化形Z/AA/F/M/N/O/AE/AF/AI差异(manifest vm_hwm除外),段134头二进制对照等价核:变化文件排序行集等价除Z/AA carrier banner+union搬家与AE/AF重复声明调用行删除,cc按link_order链接运行rc0 stdout ok/空同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段134;pin stream135 5名(carrier_rule_contract/carrier_first_chunk_order/carrier_empty_and_case/carrier_no_duplicate_dispatch_link/carrier_single_and_default,A4含5名全ok);suite分段定版2673/0/0非full(A450+450+450+884=2234/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 7956cc93;A1/A3/B/尾日志md5同段134 9d453a81/234c347d/c6cf2b7d/e8e34230,A2 1ffaca1d同段133口径无flake,A4 a56e9cc0含stream135 5名;TMPDIR落.tmp/stream135/tmpdir);语料478四模式1452份md5+dual逐例同段134 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段134有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log173->174末条stream135-carrier-contract ruling104417 type改 entry_id-,layers不变;证据known-fork-registry-stream135-evidence-20261229.jsonl 9行;接口待裁清单剩余6项:hook命名sa_reg_init__<stem>/dispatcher形状carrier内sa_reg_init顺序调hook/manifest131字段集/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,manifest引号stem JSON损坏与carrier c_bytes口径登记待字段项;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104417,
  "segment": "stream135-carrier-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "hook命名契约shadow段(muse104478段135入账段136清单下一项,接口待裁清单剩余6项第一项hook命名sa_reg_init__<stem>;流式默认切换仍等裁定不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream136-hook-naming-contract-20261229.md checkpoint 963a081;probe现读:hook名拼接两处staged内联sa_reg_init__加stream131_sanitize_stem stem(定义重命名与dispatcher hook_of_stem)无单一真相源无契约注释,bin/main.ml与lib/compile.ml不涉;stem=chunk文件名去.sa后缀段133保证非空,sanitize逐字节[A-Za-z0-9_]原样大小写保留其余每字节折下划线非ASCII逐字节折叠;定义落本chunk .c外部链接,声明加调用在carrier dispatcher,manifest hooks同序,每hook至多一次,无registry chunk无hook,inits可按stem或精确hook名定序;probe实测29形合法须保留:runtime+main const hook定义各落本文件声明调用各一份manifest同序cc链接运行rc0 stdout ok,a-b/a.b/a+b c/反斜杠折a_b/a_b/a_b_c/a_b一致cc rc0,Main+main双hook大小写精确并存cc rc0,关键字stem int/static合法,stem=sa_reg_init时hook不撞dispatcher,200字符stem原样,cafe hook caf__双下划线,a__b与a-b相异,9lives hook本身合法,inits按stem与精确hook名均match,用户export sa_reg_init__main产物sa_前缀不撞,无const hooks空dispatcher一份,单chunk回退无重命名;撞名现状已响亮:a-b+a_b/a.b+a-b/横线+下划线/cafe+caf__双const rc1 Emit_error out_dir未建,孪生仅一侧const合法hook只调一次,空stem段133响亮;缺陷一无单一真相源两拼接点字面一致契约未pin,缺陷二撞名错误只报hook名不报相撞两stem;登记不改inits写sanitized形a_b既非stem又非hook静默回退chunk序(匹配规则项),引号stem hook正常manifest JSON损坏(字段项),数字首stem shard头guard 9LIVES_TU_H0000_H非法cc失败(段128 guard邻面非hook之过),用户extern冒名hook属sa_保留命名空间;实施41eeecb bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_hook_prefix=sa_reg_init__加stream131_hook_name_of_stem加契约注释,两拼接点改调用,hooks表携(hook,stem)撞名Emit_error指名hook与两stem;合法产物逐字节不变probe29形213份md5 diffs0仅撞名错误文本变化(manifest vm_hwm除外),cc链接运行rc0同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段135;pin stream136 5名(hook_name_contract/hook_collision_loud/hook_case_and_shape/hook_inits_names/hook_single_and_default,A4含5名全ok);suite分段定版2678/0/0非full(A450+450+450+889=2239/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 9b6db876;A1/A2/A3/B/尾日志md5同段135 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 1cbf0b19含stream136 5名;TMPDIR落.tmp/stream136/tmpdir,A段中途runtime重启中断A3后test_sci.ml变体版已git还原md5核对A3/A4重跑);语料478四模式1452份md5+dual逐例同段135 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段135有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log174->175末条stream136-hook-naming-contract ruling104478 type改 entry_id-,layers不变;证据known-fork-registry-stream136-evidence-20261229.jsonl 9行;接口待裁清单剩余5项:dispatcher形状carrier内sa_reg_init顺序调hook/manifest131字段集/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,manifest引号stem JSON损坏与数字首stem shard guard登记待裁;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104478,
  "segment": "stream136-hook-naming-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "dispatcher形状契约shadow段(muse104535段136入账段137清单下一项,接口待裁清单剩余5项第一项dispatcher形状carrier内sa_reg_init顺序调hook;流式默认不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream137-dispatcher-contract-20261229.md checkpoint ae6496a;probe现读:dispatcher顺序计算(hooks_in_order/inits_match/named/余部追加/dedup_first)与声明逐行拼与定义体逐行拼三处内联staged体,无单一真相源无契约注释,bin/main.ml与lib/compile.ml不涉;carrier规则段135与hook命名段136已定版,segment_order现算segments_match时segments去重首现序加未列stem按chunk序追加否则chunk序;probe实测28形形状恒定:dispatcher只在carrier文件尾部local加union之后EOF前最后一物,逐hook一行void hook(void);声明序等于调用序,紧跟void sa_reg_init(void) {逐hook两空格调用行}收尾外部链接,manifest hooks同一调用序表,公共头有registry面时声明void sa_reg_init(void);一份,调用点只在carrier union lookup守卫sa_reg_ready置1后调dispatcher本体无守卫幂等靠调用点,合法cc链接运行rc0 stdout ok;顺序规则:无匹配时segment_order过滤有hook stem映射hook名(runtime+main得runtime,main,aaa/bbb/main同序,manifest chunks列main在前得main,runtime且carrier仍runtime,carrier自身hook无特殊位置inits点aaa时退居第二);segments匹配全逆序/部分/重复定segment_order dispatcher随之部分列名余部追加重复去重hook永不丢永不重调;inits匹配stem或精确hook名点名在前部分不丢重复与stem加hook双形去重首现,点无registry stem跳过该名只点无registry时余部全量,segments加inits并存inits定前段余部按segment_order;未知整表不匹配静默回退chunk序空表同回退(匹配规则项登记);空集两空chunk hooks空dispatcher仍在carrier尾空体无声明公共头无声明无调用守卫;单hook声明调用各一份cc rc0;孪生单侧hook只调一次位置取segment_order孪生stem最早者,segments把空孪生列首hook仍排main前,inits点空孪生stem亦拉a-b的hook到首位(stem经hook_name_of_stem解析既有语义pin现状匹配项登记);单chunk回退段130 static sa_reg_init无dispatcher;同名const两chunk cc multiple definition响亮顺序不静默选值;缺陷顺序声明调用三处内联靠同一局部表字面一致契约未pin;实施ec106e1 bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_dispatcher_name=sa_reg_init加stream131_dispatcher_hooks收顺序规则加stream131_dispatcher_text收渲染形状加契约注释,staged三处内联改调用,段131/133总注释待裁清单删dispatcher一项;产物逐字节不变probe28形409份非manifest md5 diffs0(manifest vm_hwm除外同二进制重跑仅vm_hwm抖动实证),cc链接运行rc0同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段136;pin stream137 5名(dispatcher_shape_contract/dispatcher_order_rules/dispatcher_fallbacks/dispatcher_empty_and_twin/dispatcher_single_and_default,先gate范围1800-2000单跑201/0含5名,A4含5名全ok);suite分段定版2683/0/0非full(A450+450+450+894=2244/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 0a64d433;A1/A2/A3/B/尾日志md5同段136 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 6b24daef含stream137 5名;TMPDIR落.tmp/stream137/tmpdir,A段首跑540s超时杀在a3前a1/a2已绿变体版test_sci.ml已git还原md5核对a3/a4分段续跑);语料478四模式1452份md5+dual逐例同段136 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段136有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log175->176末条stream137-dispatcher-contract ruling104535 type改 entry_id-,layers不变;证据known-fork-registry-stream137-evidence-20261229.jsonl 9行;接口待裁清单剩余4项:manifest131字段集/link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,manifest引号stem JSON损坏与数字首stem shard guard登记待裁;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104535,
  "segment": "stream137-dispatcher-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "manifest131字段集契约shadow段(muse104601段137入账段138清单下一项,接口待裁清单剩余4项第一项manifest131字段集;流式默认不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream138-manifest-contract-20261229.md checkpoint ae92755;probe现读:多chunk manifest只一处staged体内联Printf模板加chunk_json逐chunk模板加stream131_json_list字符串原样加引号无转义,写stream131_manifest.json返回值即该文本bin原样打stdout,无字段表无契约注释,bin/main.ml与lib/compile.ml不涉;字段序20顶层segment131/relay103535/chunks/carrier/src_bytes/insts/c_bytes/header_bytes/union_defs/union_bytes/deduped_pieces/conflicts/inits/inits_match/segments/segments_match/hooks/link_order/vm_hwm_kb/chunk_list,chunk每项7字段chunk/src_bytes/insts/c_files/c_bytes/local_bytes/union_new_defs,单行JSON无空格尾换行,无可选字段空表false照发;值来源chunks数carrier段135 stem,src/insts总量等于chunk_list同名字段和且chunk_list为chunk序非segment/link序,c_bytes等于全部产物字节不含manifest自身与link_order.txt,header_bytes公共头字节,union_defs等于union piece数等于chunk union_new_defs和,union_bytes carrier内union段字节,deduped_pieces去重加conflict跳过计数,conflicts同名异文首现序正常为空,inits/segments原样登记含重复未知match布尔另记,hooks dispatcher调用序,link_order等于link_order.txt行表,vm_hwm_kb进程VmHWM唯一抖动字段同二进制重跑30048到30044其余逐字节同;chunk字段c_files等于1加shard数,c_bytes shard头体加非carrier本chunk文件carrier不含carrier文件本身故chunk c_bytes和加header_bytes加carrier文件等于顶层c_bytes不对称现状pin不改账,local_bytes local piece渲染字节,union_new_defs本chunk新增union数;probe实测31形合法manifest均可解析字段序类型恒定stdout等于文件link_order字段等于文件行表算术恒等全形holds,cc按link_order链接运行rc0 stdout ok(runtime加main/三六chunk/单hook/300函数分片/cafe/孪生/carrier空);carrier翻转runtime2空carrier只变carrier与计数;staged失败hook撞名旧manifest保留,manifest名目录占位响亮旧产物不动;单chunk回退段130 manifest 7顶层chunk 5字段,stream130同形,默认目录响亮无manifest;缺陷一本契约内修字符串未转义引号stem JSON解析损坏段136登记字段项,tab换行控制字符同样损坏,反斜杠stem解析成退格值被悄悄改,inits引号值靠输入残留反斜杠偶然可解析;缺陷二登记不改数字首stem shard guard非法cc失败与引号stem shard include损坏cc失败段128邻面,单chunk引号stem stream130 manifest未转义随回退项,inits输入转义残留反斜杠匹配不上属匹配规则项;实施275d1f7 bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_manifest_name加stream131_manifest_fields加stream131_manifest_chunk_fields加stream131_manifest_text加stream131_manifest_chunk_text加stream131_json_escape引号反斜杠控制字符转义其余字节原样UTF-8不折加契约注释,staged两模板改调用,段131/133/134总注释待裁清单删manifest字段一项;合法形逐字节不变probe31形274份产物raw diffs27全manifest vm_hwm,vm_hwm归一化diffs6仅转义形引号反斜杠tab换行stem与inits反斜杠引号值,非manifest diffs0,cc链接运行rc0同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段137;pin stream138 5名(manifest_field_contract/manifest_lists_and_carrier/manifest_escape/manifest_empty_and_shards/manifest_single_and_default,先gate范围1800-2100单跑301/0含5名,A4含5名全ok);suite分段定版2688/0/0非full(A450+450+450+899=2249/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 f9da7a69;A1/A2/A3/B/尾日志md5同段137 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 386371c4含stream138 5名;TMPDIR落.tmp/stream138/tmpdir);语料478四模式1452份md5+dual逐例同段137 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,timeout中5例单跑30s interp/C rc0 stdout同(29755ec96b/9167d8f1f9/e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段137有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log176->177末条stream138-manifest-contract ruling104601 type改 entry_id-,layers不变;证据known-fork-registry-stream138-evidence-20261229.jsonl 9行;接口待裁清单剩余3项:link_order文件/inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,数字首stem shard guard与引号stem shard include登记待裁;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104601,
  "segment": "stream138-manifest-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "link_order文件契约shadow段(muse104655段138入账段139清单下一项,接口待裁清单剩余3项第一项link_order文件;流式默认等裁定不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream139-link-order-contract-20261229.md checkpoint 5ce0507;probe现读:link_order只一处staged体内联计算加写文件,ordered_stems等于carrier加segment_order去carrier(segments全匹配先行未列chunk序补尾段135去重首现,不匹配或空chunk序),逐stem取chunk_files主文件后跟shard序,String.concat换行加尾换行写out_dir根stream131_link_order.txt字面量,同一行表传manifest link_order字段段138,无文件名常量无行渲染函数无契约注释,bin/main.ml与lib/compile.ml不涉,inits只定dispatcher序不动link序,公共头manifest自身不入表每名至多一次,提交段133 staging加段134 commit预检manifest最后入位;probe实测38形合法恒out_dir根逐行相对文件名无表头尾换行,行序carrier居首其shard紧随其余segment_order每chunk主文件后跟shard,manifest字段与文件行表逐项相等无重复行行文件存在,cc严格按文件行argv链接运行rc0 stdout ok(runtime加main/三六chunk/segments逆序/runtime2/carrier空/孪生/300函数分片big与runtime carrier/连字符点加号空格tab cafe stem);segments部分重复未知空表carrier重复登记如规则,inits部分重复未知不改变行表,carrier翻转仍runtime居首,runtime-bar居首,空chunk只主文件一行,stem恰stream131_link_order或stream131_manifest产物.c distinct行表照常,反斜杠长名100行表与manifest相等;link_order名目录占位响亮旧manifest stale不动,hook撞名staged失败旧link_order旧manifest保留;单chunk回退段130无link_order,stream130无,默认目录响亮无产物;缺陷本契约内修文件名与行渲染内联字面量无单一真相源,换行stem一行裂两行文件行与manifest不等重复行行文件不存在cc按表必坏产物却rc0静默发出不可用契约文件,回车stem同属行界通用行读取裂行且cc已因shard include内回车失败,一行一名无法表示含换行回车文件名;登记不改引号stem shard include损坏与数字首stem shard guard非法cc失败段128邻面,单chunk换行stem回退段130照常随回退项,空格tab名空白切分消费非契约逐行消费为契约;实施49f90d3 bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_link_order_name加stream131_link_order_text加stream131_check_link_order_stems加契约注释,staged拼接字面量改调用,段131/133总注释与段138 manifest注释待裁清单删link_order一项;多chunk入口既有校验序内空stem shard撞名之后out_dir校验之前对含换行或回车stem响亮Emit_error指名json_escape显示任何产物创建前拒绝如段133空stem口径,单chunk不拒;合法形逐字节不变probe38形改前347份改后329份差18为缺陷两形各9份不再发出,raw diffs33全manifest vm_hwm,vm_hwm归一化diffs0非manifest diffs0,cc按行ok15形同前,换行回车形rc0变响亮拒绝无产物;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段138;pin stream139 5名(link_order_file_contract/link_order_segments_and_inits/link_order_special_stems/link_order_atomicity/link_order_single_and_default,先gate范围1800-2150单跑351/0含5名,A4含5名全ok);suite分段定版2693/0/0非full(A450+450+450+904=2254/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 c1bd4748;A1/A2/A3/B/尾日志md5同段138 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 dbda78a2含stream139 5名;TMPDIR落.tmp/stream139/tmpdir;A链首跑外层中断test_sci.ml暂留门控版已按HEAD加pin重演还原md5核对后分段重跑定版);语料478四模式1452份md5+dual逐例同段138 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match348/timeout7同段138有效口径;登记表entries/candidates/tombstones23/0/18不变,change_log177->178末条stream139-link-order-contract ruling104655 type改 entry_id-,layers不变;证据known-fork-registry-stream139-evidence-20261229.jsonl 9行;接口待裁清单剩余2项:inits-segments匹配规则/单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,引号数字首stem邻面登记待裁;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104655,
  "segment": "stream139-link-order-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "inits/segments匹配规则契约shadow段(muse104703段139入账段140清单下一项,接口待裁清单剩余2项第一项inits/segments匹配规则;流式默认等裁定不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream140-matching-contract-20261229.md checkpoint 135cc09;probe现读:匹配逻辑散三处无单一真相源,列表抽取stream131_manifest_list全文找字段子串加其后第一个左括号逐引号串原样收不解JSON转义不辨顶层嵌套字符串内非字符串元素静默跳过,segments匹配内联staged体非空全在stems才match segment_order去重首现列名先行未列chunk序补尾否则chunk序,inits匹配内联dispatcher_hooks非空全在stems或hook_names才match命名hook先行未命名segment_order基序补尾段137,bin/main.ml与lib/compile.ml不涉;probe实测60形合法恒segments全部分重复去重首现manifest原样match=true列名先行未列补尾segment_order恒排列,carrier列末link仍carrier居首dispatcher基序按segment_order,hookless空chunk可列;inits stem形hook形混合重复两形同chunk去重部分match=true命名先行未命名补尾恒不丢不双调,inits不动link序两表独立一表未知不废另一表;无chunk必须有init空chunk无const main空runtime carrier均无hook dispatcher调全部已发hook各一次,命名hookless stem match=true不产生调用命名其would-be hook名未知,孪生hookless stem拉孪生hook,歧义sa_reg_init__foo hook形优先自身hook全名无歧义;未知空缺失match=false整表排序作废回基序manifest原样加match旗明示段137pin非静默,大小写.sa后缀空格空串segments列hook名均未知精确字节;cc链接运行rc0 13形12形stdout ok无const main空;单chunk两表全忽略未知畸形均回退段130,stream130忽略,默认目录响亮无产物,垃圾空单引号manifest与manifest为目录作缺失BOM可读;缺陷本契约内修均rc0静默发出与输入manifest不一致产物:字段非数组借表inits字符串借segments数组match=true登记借来表segments数字反借inits表;非字符串元素静默吞含数字布尔null只登记字符串match=true嵌套数组丢后续条目对象元素键x也收为条目;嵌套meta字段抢顶层真值被忽略顶层数组内inits亦采用;转义不解码unicode引号反斜杠cafe合法写法永不匹配引号反斜杠stem无法命名manifest登记双重转义转义键整表丢失;尾逗号未闭合数组注释照收match=true重复字段首现胜后值静默忽略;实施1efd03b bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_matching_lists顶层抽取校验解码含unicode代理对键亦解码BOM可选加stream131_segments_match与segment_order加stream131_inits_match与init_hook_of_entry加契约注释,dispatcher与staged改走真相源段131/133/137/138注释待裁清单删匹配规则一项段133校验序注释按代码序修正;多chunk入口既有校验序内空stem shard撞名link_order stem之后out_dir校验之前顶层字段非字符串数组元素非字符串尾逗号未闭合注释非法转义孤代理重复字段响亮Emit_error指名字段任何产物创建前拒绝旧产物不动,嵌套字符串内非顶层同名字段不冒充作缺失,转义解码后匹配manifest登记解码值,字段外结构畸形仍作缺失不扩大整manifest合法性,单chunk不校验回退不变;合法形逐字节不变probe60形改前648份改后494份差154为13畸形形不再发出,7转义嵌套顶层数组形按JSON真值或仅顶层,其余40形除manifest vm_hwm抖动逐字节同,cc rc0 13形同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段139;pin stream140 5名(matching_segments_rules/matching_inits_rules/matching_extraction_decode/matching_malformed_loud/matching_single_and_default,先gate范围1800-2150单跑351/0含5名,A4含5名全ok);suite分段定版2698/0/0非full(A450+450+450+909=2259/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 0ddb7521;A1/A2/A3/B/尾日志md5同段139 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 78a458f0含stream140 5名;TMPDIR落.tmp/stream140/tmpdir);语料478四模式1452份md5+dual逐例同段139 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match347/timeout8,多1例b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节时序抖动语料md5不变;登记表entries/candidates/tombstones23/0/18不变,change_log178->179末条stream140-matching-contract ruling104703 type改 entry_id-,layers不变;证据known-fork-registry-stream140-evidence-20261229.jsonl 9行;接口待裁清单剩余1项:单chunk回退,原样登记不擅自定版;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认,整manifest字段外合法性登记不改;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104703,
  "segment": "stream140-matching-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "单chunk回退契约shadow段(muse104752段140入账段141清单最后一项单chunk回退;流式默认等裁定不自切,held/SAB/47类型差不碰):DESIGN-ruili-c-stream141-single-chunk-fallback-contract-20261229.md checkpoint 6572521;probe现读:判定散三处无单一真相源,入口List.length大于1决定link_order stem校验段139与inits/segments抽取校验段140,staged体等于1委托emit_c_stream130_dir,names为顶层非目录.sa文件manifest列名定序单chunk无序可定;回退产物段130形stem.c经emit_c_files_opt stream130_active加foreign语义cap256分片另加tu shard/header/tu_manifest,加stream130_manifest.json返回值即该文本,无carrier无hook改名sa_reg_init原名无dispatcher无公共头无link_order无131 manifest;130 manifest内联两处Printf模板chunk名原样加引号未转义,emit_c_files_opt的tu manifest同样原样拼out_name/prefix/文件名,bin/main.ml与lib/compile.ml不涉;probe实测66形加5核合法恒main const/runtime单独/空chunk/无const main/const only只产stem.c加stream130_manifest.json segment130 chunks1 stdout等于manifest文件字节hook原名或无hook无carrier/local banner;字段8顶层含chunk_list每项5字段单行JSON尾换行,c_bytes为全部emit_c_files_opt产物含tu manifest不含130 manifest c_files为该文件数vm_hwm唯一抖动;分片边界250/256 worker单文件257起2 shard c_files6,300 worker加main时worker非root被剪仍单文件cc rc0;特殊stem runtime/Runtime/a-b/a_b/sa_reg_init__foo/stream130_manifest/stream131_manifest/sa_stream131_common/stream131_link_order/main_tu_0000/9lives/空格/cafe照常产物名与manifest名不撞;manifest.json合法未知畸形非数组重复尾逗号垃圾BOM为目录列他chunk全部不读两表产物与无manifest除vm_hwm逐字节同段139/140 pin定版忽略无link_order/匹配产物可损坏,换行CR stem照常无link文件可裂行,子目录sub.sa与.SA忽略仍单chunk段133顶层口径,空stem响亮无产物零chunk响亮源cap per chunk不抬响亮,产品名目录占位/坏chunk旧产物原样段133 staging原子性覆盖回退,陈旧131产物不删不改,dir等于out_dir照常out父缺失/out为文件响亮;等价单chunk main.c与130直入逐字节同与默认build-c同源逐字节同无foreign时,foreign声明回退发外部声明sa_rt_add无weak stub默认发stub段130语义登记,shrink/constpool透传,SA_EMIT_C_SINGLE_TU与SA_EMIT_C_TU_FUNCS经emit_c_files_opt单chunk生效TU_FUNCS等于1时10 worker分10 shard多chunk staged硬cap256不读二者登记定版,双env同开131胜段132单chunk仍130形,默认目录响亮无产物,cc链接运行rc0 17形;缺陷本契约内修均rc0静默发出损坏manifest:stream130 manifest chunk名未转义tab引号换行CR控制字符stem JSON解析损坏反斜杠stem解析成退格值被改段138/139登记残差;单chunk分片tu manifest同病runtime/shard file/header/compile_files原样拼引号换行解析损坏反斜杠值被改,emit_c_files_opt共用模板默认多TU同模板合法名转义后逐字节不变仅此前损坏形变可解析保真;登记不改引号stem分片shard include损坏数字首stem shard guard段128邻面,畸形两表换行stem单chunk忽略照常,130直入入口原子性空stem非回退入口段133只定131入口;实施06dd1e5 bin/main.ml零改lib/compile.ml diff0:单一真相源stream131_single_chunk谓词恰1顶层chunk加契约注释判定委托段130产物集无carrier-hook改名-dispatcher-公共头-link_order-131 manifest/130 manifest字段账目/两表与link stem不校验理由/foreign与默认差异/分片与TU环境面/原子性继承段133/空stem零chunk入口响亮,入口两处与staged改走谓词;stream130 manifest单一真相源name/fields8名序/chunk_fields5名序/text/chunk_text chunk名JSON转义;转义上移共用stream_json_escape stream131_json_escape保留别名段138 API不变,tu manifest runtime/shard/header/compile_files改走转义;段131/133/137注释待裁清单删单chunk回退一项清单归零,段130头注释manifest字段改注段141定版;合法形逐字节不变probe66形改前改后各202份raw diffs61全manifest vm_hwm归一化diffs14全转义形manifest非manifest diffs0 cc rc0 17形同前;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc同段140;pin stream141 5名(single_fallback_shape/single_fallback_equivalence/single_fallback_manifest_escape/single_fallback_ignored_lists/single_fallback_atomicity,先gate范围1800-2200单跑401/0含5名,A4含5名全ok);suite分段定版2703/0/0非full(A450+450+450+914=2264/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,门控补丁未入仓test_sci.ml还原pin版md5 8420bdc4;A链首跑外层540s中断于A3 test_sci.ml暂留门控版已git checkout还原md5核对后A3/A4分开重跑定版;A1/A2/A3/B/尾日志md5同段140 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 49aee01c含stream141 5名;TMPDIR落.tmp/stream141/tmpdir);语料478四模式1452份md5+dual逐例同段140 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout中3例单跑30s interp/C rc0 stdout同(e4bc24474d/acfa451075/ad9bab9cfa)有效口径match347/timeout8同段140,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节时序抖动语料md5不变;登记表entries/candidates/tombstones23/0/18不变,change_log179->180末条stream141-single-chunk-fallback-contract ruling104752 type改 entry_id-,layers不变;证据known-fork-registry-stream141-evidence-20261229.jsonl 9行;接口待裁清单剩余0项:单chunk回退本段定版清单归零,流式默认仍等裁定不自切;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,引号stem shard include损坏数字首stem shard guard登记邻面;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104752,
  "segment": "stream141-single-chunk-fallback-contract",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "切默认门禁证据包shadow段(muse104873段141入账清单归零裁定暂不切默认,段142做streaming与默认全语料逐字节对拍加478加hello加耗时缺口逐名列;只出证据不自切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream142-default-switch-gate-20261229.md checkpoint 4d1e131;入口现读:默认bin/main.ml do_build_c无stream env时load_and_verify单文件emit_c_files_opt shrink/constpool默认开multi-TU默认段128 cap256/shard单shard单文件成功stdout空目录输入响亮,streaming SA_EMIT_C_STREAM131=1段132契约输入chunk目录emit_c_stream131_dir单chunk回退段130形段141定版stem.c加TU分片加stream130_manifest.json stdout等于manifest字节stderr一行;可比面等于单文件默认vs单chunk目录streaming同源同stem prog,多chunk无默认对应物;语料478等于corpus.json475加examples hello/fib/vtable3段141同口径,fam94388/94606 uncovered218是同一478逃生模式dual族对齐读数非另一语料;工具tools/stream142_gate.py可复跑compare/hello/synthetic/timing原始读数落.tmp/stream142/;全语料逐字节对拍478:identical_c363 both_reject115 c_diff0 rc_mismatch0 file_set_mismatch0,363例C产物逐字节全同默认C总量17616826同段141,streaming仅多stream130_manifest.json一份363/363 manifest合计70153B stream总量17686979 stdout等于manifest字节363/363;115拒绝两边rc1,105例stderr原文同,10例仅前缀差build-c冒号vs build-c stream131冒号(emit段拒绝逐名1fb6868503/55a837bdb9/ad38091327/a474fe03cc/61f417b66d/2093e01150/c3477c287b/44294cc176/c4540e740f/dea6f361cf);8例含unimplemented extern stub两边逐字节同(9457cd26d3/b6f4c2fd2b/47b3403ea5/703f815919/1ae1238210/85c0669361/7233d01d93/ea49857b41 core/extern stub非foreign形);语料@export覆盖0例分片覆盖0例;合成形:plain prog.c md5 074cb5e8两边同仅多manifest;foreign@export rt_add无体默认prog.c3490B md5 05196814发SA_WEAK stub rt_add调用rt_add链接rc0,streaming3334B f919507d发外部声明uint64_t sa_rt_add调用sa_rt_add链接rc1 undefined reference sa_rt_add,语料零覆盖对拍看不见此缺口切默认直路由行为/链接面改变头号门禁缺口须裁定接受或先补stub等价;big300 export可达分片6份产物prog.c加2shard加2header加tu manifest逐字节全同仅多stream130 manifest语料无分片例靠合成形;拒绝形rc1两边stderr同无产物;多chunk默认目录rc1 ImportResolutionFailed Is a directory streaming rc0产物9份无默认对应物不可对拍,ococ194 units373 chunk全量链接运行未验段131登记源不在本树本段不复跑;hello默认/streaming prog.c同md5 c522e7de0392ba0f47aab8e55550d8fc 35049B同段141,两边cc rc0运行rc0 stdout hello, saasm;耗时同机串行单进程全478三轮交替序逐例落盘timing.jsonl:轮0默认12.59s streaming13.00s中位0.0245/0.0253,轮1 12.95/13.42中位0.0245/0.0256,轮2 12.78/13.18中位0.0247/0.0257,可发射363例均值默认11.13s streaming11.48s,streaming约慢3.2%中位约加1ms;pin stream142 5名(gate_identical_file_set文件集差恰manifest一份/gate_foreign_gap foreign差形定版/gate_sharded_identical 300export分片同除manifest/gate_reject_parity坏源两边响亮无产物/gate_default_off env关Stream_off默认单文件无manifest面,先gate范围1800-2200单跑401/0含5名,A4含5名全ok);suite分段定版2708/0/0非full基线2703加5(A450+450+450+919=2269/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,TMPDIR落.tmp/stream142/tmpdir;A1/A2/A3/B/尾日志md5同段141 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 79c92e06含stream142 5名,test_sci.ml还原pin版md5 0de36af8);冻结面bin/main.ml/lib/compile.ml/lib/emit_c.ml全部diff0,只加工具加pin加registry/evidence/RESULT;语料478四模式1452份md5+dual逐例同段141 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,timeout集合同段141,单跑30s四例interp/C rc0 stdout同(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d)有效口径match348/timeout7,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节时序抖动;门禁结论:语料字节门过(363/363 C同115/115拒绝同面),切默认仍缺三项裁定/证据:foreign stub语义差语料零覆盖链接面不同,产物面多manifest文件加stdout manifest加stderr行是否保留,多chunk无默认对应物加ococ194 units全量链接运行未验;登记表entries/candidates/tombstones23/0/18不变,change_log180->181末条stream142-default-switch-gate ruling104873 type改 entry_id-,layers不变;证据known-fork-registry-stream142-evidence-20261229.jsonl 10行;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR,流式未切默认等裁定;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104873,
  "segment": "stream142-default-switch-gate",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "foreign stub等价加manifest静默shadow段(muse104940段142入账裁定foreign stub补等价不接受新语义manifest文件保留但stdout/stderr默认抑制,段143真实现两项带测试多chunk ococ验随后;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream143-foreign-stub-manifest-quiet-20261229.md checkpoint 6a826ca;probe改前全貌单chunk foreign各形:rt_add i64默认3490B 05196814 SA_WEAK stub链接rc0运行rc1 streaming3334B f919507d外部声明sa_rt_add链接rc1,void rt_go默认SA_WEAK void streaming声明uint64_t sa_rt_go返回型亦差链接rc1,f64/ptr/fallible同形链接rc1,多foreign两声明链接rc1,foreign加有体export混排streaming声明加外部链接链接rc1,仅有体export字节差仅static有无3539B vs3525B,未调用foreign默认stub仍在streaming声明被剪prog.c同plain3128B,ruled前缀sa_std_ws_foo默认sentinel运行rc0 streaming链接rc1,core名sa_print_bytes两边同8214B 7351a9c9;多chunk provider在场STREAM130/131链接运行rc0两引用rc0无provider链接rc1 undefined sa_rt_add;manifest面streaming成功stdout等于manifest字节stderr一行bin/main.ml streaming分支,文件stream130/131_manifest.json由驱动写盘返回值即文本,默认stdout空;实施eabae97:lib/emit_c.ml emit_c_stream130_dir单chunk不激活stream130_active/foreign保持false/空foreign走默认extern面SA_WEAK stub裸名extern_ret_type fatal/ruled sentinel同默认有体export回static,STREAM131单chunk回退委托同入口自动同形,多chunk大于等于2跨chunk引用原样provider形pin守;stream_verbose_of/stream_verbose解析器SA_EMIT_C_STREAM_VERBOSE unset/0抑制1恢复其它响亮段132风格;bin/main.ml仅streaming分支解析verbose发射前默认不再print manifest不再eprintf成功行,verbose等于1恢复两形,非法exit2无产物,解析只在streaming分支默认带VERBOSE等于1/非法rc0 stdout空产物逐字节同;lib/compile.ml diff0;manifest文件保留内容不变foreign形c_bytes随产物3490;验证:gate compare478 identical_c363 both_reject115 c_diff0 rc_mismatch0 file_set_mismatch0,363例C逐字节同默认总量17616826 streaming仅多stream130_manifest.json manifest文件363/363 streaming stdout空363/363 stderr空363/363默认stdout空363/363,115拒绝105 stderr同10仅前缀差同段142逐名;synthetic foreign/foreign_void/foreign_multi/defined_export diff空链接rc0运行同默认(foreign系rc1 stub诊断defined rc0),big300分片6产物同除manifest,plain同,reject同,verbose opt-in stdout等于manifest stderr成功行非法rc2无产物默认不变;hello两边prog.c同md5 c522e7de0392ba0f47aab8e55550d8fc 35049B cc rc0运行rc0 hello, saasm streaming stdout/stderr空manifest文件在;pin stream143 4名(foreign_stub_equiv由段142 gate_foreign_gap改名改等价断言/foreign_shapes_equiv八形逐字节同/manifest_quiet_contract解析器加文件/multi_foreign_unchanged多chunk原样,stream141 single_fallback_equivalence foreign断言翻等价,先范围1950-2100单跑151/0含4名A4含4名全ok);suite分段定版2711/0/0非full基线2708加3(A450+450+450+922=2272/0,B426/0,尾13/0,67调用恰覆盖一次,stdin</dev/null,TMPDIR落.tmp/stream143/tmpdir;A1/A2/A3/B/尾日志md5同段142 9d453a81/1ffaca1d/234c347d/c6cf2b7d/e8e34230,A4 883bafce含stream143 4名,test_sci.ml还原pin版md5 afb43ae9);语料478四模式1452份md5加dual逐例同段142 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例interp/C rc0 stdout同(acfa451075/ad9bab9cfa/e4bc24474d)有效口径match348/timeout7同段142,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节时序抖动;结论:段142两缺口关闭foreign单chunk逐字节等价weak stub链接rc0,manifest文件保留stdout/stderr默认抑制verbose opt-in;剩余缺口只剩多chunk ococ验随后(含无provider foreign形),流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log181->182末条stream143-foreign-stub-manifest-quiet ruling104940 type改 entry_id-,layers不变;证据known-fork-registry-stream143-evidence-20261229.jsonl 10行;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 104940,
  "segment": "stream143-foreign-stub-manifest-quiet",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "多chunk ococ验真shadow段(muse105022段143入账,段144多chunk ococ验真实现带测试仍不切默认streaming仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream144-multichunk-ococ-verify-20261229.md checkpoint 0ca414c;输入ococ194-lset.units373份.sa src166895318B insts5289363,整SA161854581B extern130;验真发现三真缺陷:一vtable const槽位命名裸名,38份part chunk cc失败未声明,改extern_c_name与foreign原型/调用点同sa_名,改后文件恰38 part C加common header加manifest,重编1085/1085;二plain定义provider:runtime chunk184个sa_ocaml_普通定义被用户chunk foreign声明却static或shrink剪掉,nm未满足184,改stream130_providers全chunk foreign并集,provider定义外部链接加shrink根,仅多chunk;三重复const:part chunk共享字符串池1950个sa_const_强符号重复定义体同,nm dup_strong1950,改stream130激活时const SA_WEAK合并,单chunk/默认static字节不变;实施faf17f1加pin修正74177e4(单chunk weak stub类型签名断言):lib/emit_c.ml三处均门控多chunk stream130_active,bin/main.ml与lib/compile.ml diff0;全量读数:STREAM131发射rc0墙钟309.04s峰值414928KB stdout/stderr空,产物1802文件C1086总535858388B manifest chunks373 carrier runtime c_bytes535754296 header4048750 union492 deduped111522 conflicts空hooks371 link_order1086缺失空;cc -std=c99 -O0全量编译1086/1086 ok fail空.o总336268496B jobs2分批;nm objs1086 defined38042 weak81661 undefined119339未满足111全libc/libm/pthread/GOT零sa_名 dup_strong0 main强定义;extern130 weak122 strong3 undefined_only5(memcmp/memmove/memset/mmap/mprotect libc)absent0;全量链接cc全部.o -lm -lpthread -ldl rc0墙钟16.15s峰值624248KB二进制208219368B stderr空;抽掉runtime_tu_0000.o链接rc1 undefined sa_ocaml_lit_string_h等provider探针成立;运行--version rc1墙钟0.46s与--help rc1墙钟0.16s stdout空stderr原文sa: unimplemented extern sa_fd_read (weak stub; link the sa_std runtime to override):extern130系@extern sa_运行时名units373无provider chunk,carrier按段115发weak stub,启动先撞sa_fd_read,如实登记非通过,剩余缺口sa_std运行时链接裁定;默认对照:整SA build-c rc1超67108864 cap原文,units目录无env rc1 Is a directory,不抬cap不切默认;hello默认与STREAM131单chunk同md5 c522e7de0392ba0f47aab8e55550d8fc 35049B cc/run rc0 hello, saasm streaming stdout/stderr空;synthetic provider/vtable_provider/plain_provider/const_dup乘STREAM130/131发射链接运行rc0,no_provider/vtable_no_provider链接rc1 undefined sa_rt_add;pin stream144 5名(vtable_foreign_slot/vtable_foreign_no_provider/vtable_single_chunk_default/plain_provider_linkage/const_dup_weak,范围1950-2100单跑151/0含5名A4含5名全ok);suite分段定版2716/0/0非full基线2711加5(A450+450+450+927=2277/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段143,A4 a78e0f19);语料478四模式1452份md5加dual逐例同段143 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa interp/C rc0 stdout同,e4bc24474d interp rc0 C重编运行rc0 ok)有效口径match348/timeout7同段143,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:多chunk ococ全量发射编译符号链接验真关闭三缺陷,运行面剩extern130运行时provider缺口登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log182->183末条stream144-multichunk-ococ-verify ruling105022 type改 entry_id-,layers不变;证据known-fork-registry-stream144-evidence-20261229.jsonl 12行;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105022,
  "segment": "stream144-multichunk-ococ-verify",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_std runtime provider chunk shadow段(muse105207段144入账,裁定做sa_std runtime provider chunk段145目标--version真跑通真实现带测试不切默认,muse105411 BEAR确认段144全量链接1086/1086 seg145 runtime继续;streaming仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream145-provider-chunk-ococ-version-20261229.md checkpoint 0651171;probe:段144 carrier extern130中82名core真定义8名libm3名builtin5名libc,真缺口恰31名weak stub(sa_access/alarm/chmod/dup2/fchmod/fcntl/fd_close/fd_read/fstat/ioctl/lstat/pipe/pty_master_fd/pty_spawn_cwd/signal_default/ignore/watch/stat/term_restore_install/set_active/thr_detach/exit/unix_execve/fork/getpgid/getsid/kill/lockf/setpgid/setsid/waitpid),语义面komodo runtime.sa调用点注释bear exits形,pty handle表/signal mask/thr表在carrier static面故provider落carrier union不加新文件;实施3cead1d加arity修正ae5f019(sa_unix_kill/setpgid/fstat)加bear fd-handle shape overrides b506d0c(fs/term/epoll core名provider模式形):lib/emit_c.ml stream145_provider_active仅stream131多chunk staged发射期间置true发射后复位含异常路径,31名真POSIX定义强符号union按名去重,arity不符回落weak stub响亮,未知extern仍weak stub守段143裁定,单chunk/stream130/默认永不置字节不变;bin/main.ml与lib/compile.ml diff0;全量读数:STREAM131发射rc0墙钟307.73s峰值429280KB stdout/stderr空,产物1802文件C1086总535858586B manifest chunks373 carrier runtime c_bytes535754494 header4049529 union495 deduped111568 conflicts空hooks371 link_order1086缺失空;对段144同1797文件改恰5(runtime.c/runtime_tu_h0000.h/runtime_tu_h0001.h/sa_stream131_common.h/stream131_manifest.json)复用.o1085;carrier weak stub原文0;cc -std=c99 -O0编译1086/1086 ok fail空.o总336264208B;nm objs1086 defined38092 weak81615 undefined119349未满足121全libc/libm/pthread/GOT零sa_名 dup_strong0 main强定义;extern130 weak76 strong49 undefined_only5(memcmp/memmove/memset/mmap/mprotect libc)absent0;全量链接rc0墙钟10.75s峰值622852KB二进制208220096B stderr空;运行timeout30 stdin/dev/null:--version rc0墙钟3.97s stdout原文opencode v2.6.6 stderr空,--help rc0墙钟2.18s stdout首行DESCRIPTION/OpenCode command line interface (opencode-fast 0.1.194) stderr空,终版二进制亲核复跑同;段144 rc1 weak stub sa_fd_read缺口关闭;默认对照:整SA build-c rc1超67108864 cap原文,units目录无env rc1 Is a directory,不抬cap不切默认;hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B同段144;synthetic provider/vtable/plain/const乘STREAM130/131发射链接运行rc0,no_provider链接rc1 undefined sa_rt_add,provider_chunk STREAM131链接运行rc0而STREAM130单chunk运行rc1 weak stub默认形,provider_unknown_loud两形运行rc1;pin stream145 5名(provider_chunk_carrier/provider_version_path/provider_unknown_loud/provider_single_chunk_default/provider_fd_handle_shape,A4含5名全ok);suite分段定版2721/0/0非full基线2716加5(A450+450+450+932=2282/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段144,A4 ff9cb017);语料478四模式1452份md5加dual逐例同段144 final diffs0(fam94388/94606 uncovered218,默认17616826逃生32390255 shrink_only17620004 pool_only32385693);478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决有效口径match348/timeout7同段144,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:sa_std runtime provider chunk关闭ococ194运行缺口,units373多chunk --version/--help真跑通rc0;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log183->184末条stream145-provider-chunk-ococ-version ruling105207 type改 entry_id-,layers不变;证据known-fork-registry-stream145-evidence-20261229.jsonl 12行;残差:刀五仍未做,fam_uncovered218不变,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105207,
  "segment": "stream145-provider-chunk-ococ-version",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "uncovered218分类加最大族ssh登记段(muse105510段145入账8842f866,不等切默认裁定先开段146:uncovered218按族分类清单落盘挑最大一族真实现带测试minim先败后过推远端回读报号,流式仍shadow不切默认切默认时机主会话另裁;held/SAB/47类型差不碰):DESIGN-ruili-c-stream146-uncovered218-classify-ssh-batch-20261229.md checkpoint a9b5433;口径亲核:fam_uncovered=lib/emit_c.ml family_align段83 fine entry首个非空白字节落在任一family span外,SA_EMIT_C_BLOCKLIST_REPORT dual JSON fam_uncovered字段,478语料475加examples三例363例escape_rc0求和,段145 final fam_aligned94388/94606 uncovered218基线现读复核合(四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693,1452份md5对段145 final diffs0);分类f99e830:新增只读报告字段fam_uncovered_list(kind|name|names|drop|root,family_result fr_uncovered_list),tools/fam146_uncovered.py可复跑,清单FAM146-UNCOVERED218-CLASSIFY-20261229.md族名条例名成员逐名总数218:ssh140/16/26,tls23/3/17,process11/4/5,ws9/2/9,pthread7/3/3,http2 5/1/5,net5/3/5,fd3/3/1,signal3/3/1,aes2/1/2,bcrypt2/1/2,io2/2/1,last2/2/1,unicode1,fs1,close1,sha256 1;最大族ssh不涉held/SAB/47类型差/新语义,取之;minim先败后过:ssh六名程序红fam_aligned291 fam_uncovered6 uncovered_list六名全ssh func形,shadow与切后绿aligned297 uncovered0 verdict/ref/span_from_family297 span_piece0,C md5 b6e4f66c红shadow切三同;实施shadow a91dffb加切77b52f4:extern core-link第十批core_batch_refs逐臂著录ssh26名(buffer三名probe_data/len/free n>=1,supported og1_supported n>=1,client_connect og1_connect n>=4,hostkey/auth/exec/sftp/session/channel十二名og1_bad n>=1,server_listen oh1_listen n>=6,server_accept/channel_accept oh1_accept n>=2,server_auth/bind/channel_exec/session六名oh1_bad n>=1;全单helper value无prelude无status无条件名,arity守卫镜像emit_core守卫下weak stub登记),独立标记extern_core_ssh_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94388->94528 uncovered218->78 named59050->59190 declared54881->55021 families5704->5844 ref_edges双侧各加818(source455886->456704 text_sa279830->280648) span_piece140 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94528 span_piece0 verdict/ref_from_family94528;pin blocklist146 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned307 uncovered1 aes残差 named235 unnamed72 families22 declared218 closure_extra5 pieces全1 ws supported2余1,arity-fallback server_listen二参登记weak非core,条件声明空aes-only arity-fallback不登记extern_core,26名全量合成roots26 aligned325 uncovered1 families40 declared236 ref组差0);suite分段定版2728/0/0非full基线2721加7(A450+450+450+939=2289/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段145,A4 8d136ef1);语料478四模式1452份md5同段145 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段145,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:uncovered218按族分类落盘,最大族ssh140条真登记闭合切默认,uncovered218->78 fam_aligned94528/94606(99.9%),剩余tls23/process11/ws9/pthread7/http2 5/net5及小名18;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log184->185末条stream146-uncovered218-ssh-batch ruling105510 type改 entry_id-,layers不变;证据known-fork-registry-stream146-evidence-20261229.jsonl 10行;残差:刀五仍未做,fam_uncovered78,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105510,
  "segment": "stream146-uncovered218-ssh-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "tls23族真实现段(muse105658段146入账uncovered218到78,段147 tls23族真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream147-tls23-batch-20261229.md checkpoint 79b2ca9;基线d8594669 tracked干净,基线语料现读复核合段146 final fam_aligned94528/94606 uncovered78四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数tls23/3/17最大;minim先败后过:tls_server六名(supported/ctx_create/accept/read/buffer_len/status_json)红fam_aligned431 fam_uncovered6 uncovered_list六名全tls_server func形,shadow绿aligned437 uncovered0 span_piece6,切后verdict/ref/span_from_family437 span_piece0,C md5 c12f13c4d6774ea9439733fc5e7f2906红shadow切三同;实施shadow 9e4e433加切38c5516:extern core-link第十一批core_batch_refs逐臂著录tls_server17名(status_json probe_const n>=1,buffer_len probe_len n>=1,buffer_free probe_free n>=1,supported oc1_supported n>=1,ctx_create od1_create_files n>=5,ctx_create_memory od1_create_memory n>=5,ctx_free od1_ctx_free n>=1,ctx_require_client_cert od1_require n>=3,ctx_set_alpn od1_set_alpn n>=3,ctx_set_version_bounds od1_version_bounds n>=3,accept od1_accept n>=3,negotiated_json/peer_cert_chain_json od1_session_json n>=2,session_verify_result od1_verify n>=2,read/write oe1_rw n>=4,close oe1_close n>=1;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;ctx十名另在der/ed/ecdsa/probe条件helper块名单既有od1 mirror承载closure_extra不变;buffer_data臂存在但语料无条目本段不登记如实残留;真TLS语义既有od1/oe1/oc1/probe guard mirror不新增语义不引真TLS库),独立标记extern_core_tls_server_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94528->94551 uncovered78->55 named59190->59213 declared55021->55044 families5844->5867 ref_edges双侧各加133(source456704->456837 text_sa280648->280781) span_piece23 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94551 span_piece0 verdict/ref_from_family94551;剩余55 process11/ws9/pthread7/http2 5/net5/fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist147 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned447 uncovered1 aes残差 named366 unnamed81 families27 declared349 closure_extra5 pieces全1 ws supported2余1,arity-fallback ctx_set_alpn二参登记weak非core,条件声明空aes-only arity-fallback不登记extern_core,17名全量合成roots17 aligned456 uncovered1 families36 declared358 ref组差0);suite分段定版2735/0/0非full基线2728加7(A450+450+450+946=2296/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段146,A4 189a33d4);语料478四模式1452份md5同段146 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d/cf492840ed interp C rc0 stdout同)有效口径match348/timeout7同段146,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:tls23族真登记闭合切默认,uncovered78->55 fam_aligned94551/94606(99.9%),剩余process11/ws9/pthread7/http2 5/net5及小名18,buffer_data未登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log185->186末条stream147-tls23-batch ruling105658 type改 entry_id-,layers不变;证据known-fork-registry-stream147-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered55,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105658,
  "segment": "stream147-tls23-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "process11族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段147完工汇报105770自选剩余最大族process11真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream148-process11-batch-20261229.md checkpoint 2318df4;基线770e4ce9 tracked干净,基线语料现读复核合段147 final fam_aligned94551/94606 uncovered55四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数process11/4/5最大;minim先败后过:process五名(spawn/child_id/send_signal/close/id)红fam_aligned843 fam_uncovered5 uncovered_list五名全process func形,shadow绿aligned848 uncovered0 span_piece5,切后verdict/ref/span_from_family848 span_piece0,C md5 a1aa415772e0b103c46fc1bc33e92cc1红shadow切三同;实施shadow 81c8259加切edb8dfb:extern core-link第十二批core_batch_refs逐臂著录process5名(spawn proc_arm n>=3,child_id proc_child_id n>=2,send_signal proc_signal n>=2,close proc_close n>=1,id proc_id_field无守卫;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;5名另在core_externs/proc_externs名单既有proc helper块承载closure_extra不变;真process语义既有sa_cx_proc_* guard mirror不新增语义),独立标记extern_core_process_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94551->94562 uncovered55->44 named59213->59224 declared55044->55055 families5867->5878 ref_edges双侧各加53(source456837->456890 text_sa280781->280834) span_piece11 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94562 span_piece0 verdict/ref_from_family94562;剩余44 ws9/pthread7/http2 5/net5/fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist148 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned856 uncovered1 aes残差 named490 unnamed366 families20 declared471 closure_extra3 pieces全1 ws spawn2余1,arity-fallback spawn二参登记weak非core,条件声明空aes-only arity-fallback不登记extern_core,5名全量合成roots5 aligned856 uncovered1 families20 declared471 ref组差0);suite分段定版2742/0/0非full基线2735加7(A450+450+450+953=2303/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段147,A4 676f1110);语料478四模式1452份md5同段147 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段147,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:process11族真登记闭合切默认,uncovered55->44 fam_aligned94562/94606(99.9%),剩余ws9/pthread7/http2 5/net5及小名20,buffer_data未登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log186->187末条stream148-process11-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream148-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered44,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream148-process11-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "ws9族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段148完工汇报105866自选剩余最大族ws9真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream149-ws9-batch-20261229.md checkpoint 6b19f99;基线bdaf760b tracked干净,基线语料现读复核合段148 final fam_aligned94562/94606 uncovered44四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数ws9/2/9最大;minim先败后过:ws九名(frame_parse/client supported/connect/add_ca_file/recv/send_text/send_binary/ping/close)红fam_aligned352 fam_uncovered9 uncovered_list九名全ws func形,shadow绿aligned361 uncovered0 span_piece9,切后verdict/ref/span_from_family361 span_piece0,C md5 44881dbfee69b93b41c39099dea79ff3红shadow切三同;实施shadow 6e2bad1加切6a2b842:extern core-link第十三批core_batch_refs逐臂著录ws9名(frame_parse sa_cx_ws_frame_parse n>=9,supported sa_cx_oi1_supported n>=1,connect sa_cx_oi1_connect n>=3,add_ca_file sa_cx_oi1_add_ca n>=2,recv sa_cx_oi1_recv n>=3,send_text/send_binary/ping/close sa_cx_oi1_bad n>=1;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;frame_parse另在core_externs,client八名另在core_externs/probe_externs既有oi1 helper块承载closure_extra不变;真ws语义既有sa_cx_ws_*/sa_cx_oi1_* guard mirror不新增语义),独立标记extern_core_ws_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94562->94571 uncovered44->35 named59224->59233 declared55055->55064 families5878->5887 ref_edges双侧各加58(source456890->456948 text_sa280834->280892) span_piece9 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94571 span_piece0 verdict/ref_from_family94571;剩余35 pthread7/http2 5/net5/fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist149 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned369 uncovered1 aes残差 named288 unnamed81 families24 declared271 closure_extra5 pieces全1 ws frame_parse2余1,arity-fallback connect二参登记weak非core,条件声明空aes-only arity-fallback不登记extern_core,9名全量合成roots9 aligned369 uncovered1 families24 declared271 ref组差0);suite分段定版2749/0/0非full基线2742加7(A450+450+450+960=2310/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段148,A4 3be06293);语料478四模式1452份md5同段148 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段148,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:ws9族真登记闭合切默认,uncovered44->35 fam_aligned94571/94606(99.9%),剩余pthread7/http2 5/net5及小名18,buffer_data未登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log187->188末条stream149-ws9-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream149-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered35,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream149-ws9-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "pthread7族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段149完工汇报105937自选剩余最大族pthread7真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream150-pthread7-batch-20261229.md checkpoint 72f0965;基线1d476a8 tracked干净,基线语料现读复核合段149 final fam_aligned94571/94606 uncovered35四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数pthread7/3/3最大;minim先败后过:pthread三名(pthread_spawn/sa_pthread_join/pthread_drop)红fam_aligned413 fam_uncovered3 uncovered_list三名全pthread func形,shadow绿aligned416 uncovered0 span_piece3,切后verdict/ref/span_from_family416 span_piece0,C md5 35b799c8e0f9636250a7a093e73ad121红shadow切三同;实施shadow bf10546加切dfb1f64:extern core-link第十四批core_batch_refs逐臂著录pthread3名(pthread_spawn sa_cx_tk_pthread_spawn n>=2,sa_pthread_join sa_cx_tk_pthread_join n>=1,pthread_drop sa_cx_tk_pthread_drop n>=1;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;三名另在core_externs/task_externs既有tk helper块承载closure_extra不变;真pthread语义既有sa_cx_tk_pthread_* guard mirror不新增语义),独立标记extern_core_pthread_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94571->94578 uncovered35->28 named59233->59240 declared55064->55071 families5887->5894 ref_edges source456948->456982 text_sa280892->280922 span_piece7 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94578 span_piece0 verdict/ref_from_family94578;剩余28 http2 5/net5/fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist150 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned424 uncovered1 aes残差 named281 unnamed143 families16 declared237 closure_extra260 pieces全1 ws spawn2余1,arity-fallback spawn一参登记weak非core,条件声明空aes-only arity-fallback不登记extern_core,3名全量合成roots3 aligned424 uncovered1 families16 declared237 ref组差0);suite分段定版2756/0/0非full基线2749加7(A450+450+450+967=2317/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段149,A4 0f83b246);语料478四模式1452份md5同段149 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段149,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:pthread7族真登记闭合切默认,uncovered35->28 fam_aligned94578/94606(99.9%),剩余http2 5/net5及小名18,buffer_data未登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log188->189末条stream150-pthread7-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream150-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered28,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream150-pthread7-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "http2族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段150完工汇报106002自选剩余最大族http2 5真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream151-http2-batch-20261229.md checkpoint f8d7a67;基线47c782d tracked干净,基线语料现读复核合段150 final fam_aligned94578/94606 uncovered28四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数http2 5/1/5与net5并列最大;minim先败后过:http2五名(get_packed_settings/get_unpacked_settings_json/buffer_data/buffer_len/buffer_free)红fam_aligned291 fam_uncovered5 uncovered_list五名全http2 func形,shadow绿aligned296 uncovered0 span_piece5,切后verdict/ref/span_from_family296 span_piece0,C md5 708e0a1ea1e25c3a7868f26f79d5d8bd红shadow切三同;实施shadow f0928a8加切16a80be:extern core-link第十五批core_batch_refs逐臂著录http2 5名(get_packed_settings sa_cx_probe_packed n>=3,get_unpacked_settings_json sa_cx_probe_unpacked n>=3,buffer_data sa_cx_probe_data n>=1,buffer_len sa_cx_probe_len n>=1,buffer_free sa_cx_probe_free n>=1;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;五名另在core_externs/probe helper名单既有sa_cx_probe_* helper块承载closure_extra不变;真http2语义既有sa_cx_probe_* guard mirror不新增语义),独立标记extern_core_http2_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94578->94583 uncovered28->23 named59240->59245 declared55071->55076 families5894->5899 ref_edges source456982->457006 text_sa280922->280946 span_piece5 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94583 span_piece0 verdict/ref_from_family94583;剩余23 net5/fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist151 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned304 uncovered1 aes残差 named232 unnamed72 families19 declared215 closure_extra5 pieces全1 ws packed2余1,arity-fallback packed二参不登记extern_core,条件声明空aes-only arity-fallback不登记extern_core,5名全量合成roots5 aligned304 uncovered1 families19 declared215 ref组差0);suite分段定版2763/0/0非full基线2756加7(A450+450+450+974=2324/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段150,A4 ce2587d7);语料478四模式1452份md5同段150 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段150,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:http2族真登记闭合切默认,uncovered28->23 fam_aligned94583/94606(99.9%),剩余net5及小名18,buffer_data未登记;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log189->190末条stream151-http2-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream151-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered23,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream151-http2-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段151完工汇报106069自选剩余最大族net 5真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream152-net-batch-20261229.md checkpoint d9ea2d2;基线a75031f tracked干净,基线语料现读复核合段151 final fam_aligned94583/94606 uncovered23四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0 dual_diff0,族计数net 5/3/5最大;minim先败后过:net五名(interface_addresses_json/to_socket_addr_first/unix_listen/unix_connect/tcp_stream_write)红fam_aligned777 fam_uncovered5 uncovered_list五名全net func形,shadow绿aligned782 uncovered0 span_piece5,切后verdict/ref/span_from_family782 span_piece0,C md5 7e137dede7d7884037b59becd1bead9b红shadow切三同72045B;实施shadow 610eff4加切6b9eeba:extern core-link第十六批core_batch_refs逐臂著录net 5名(interface_addresses_json sa_cx_net_ifaddrs_json n>=1,to_socket_addr_first sa_cx_net_to_addr_first n>=4,unix_listen sa_cx_net_unix_listen_path n>=3,unix_connect sa_cx_net_unix_connect_path n>=3,tcp_stream_write sa_cx_net_stream_write_std n>=4;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;五名另在core_externs既有sa_cx_net_* helper块承载closure_extra不变;真net语义既有sa_cx_net_* helper不新增语义),独立标记extern_core_net_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94583->94588 uncovered23->18 named59245->59250 declared55076->55081 families5899->5904 ref_edges source457006->457036 text_sa280946->280976 span_piece5 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94588 span_piece0 verdict/ref_from_family94588;剩余18 fd3/signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist152 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned790 uncovered1 aes残差 named469 unnamed321 families21 declared450 closure_extra3 pieces全1 ws interface2余1,arity-fallback to_socket_addr_first三参不登记extern_core,条件声明空aes-only arity-fallback不登记extern_core,5名全量合成roots5 aligned790 uncovered1 families21 declared450 ref组差0);suite分段定版2770/0/0非full基线2763加7(A450+450+450+981=2331/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段151,A4 d00ca969);语料478四模式1452份md5同段151 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段151,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:net族真登记闭合切默认,uncovered23->18 fam_aligned94588/94606(99.9%),剩余fd3/signal3及小名12;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log190->191末条stream152-net-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream152-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered18,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream152-net-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fd族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段152完工汇报106099自选剩余最大族fd 3真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream153-fd-batch-20261229.md checkpoint 21c2fb5;基线f5742a5 tracked干净,基线语料现读复核合段152 final fam_aligned94588/94606 uncovered18四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数fd 3/3/1与signal3并列最大;minim先败后过:sa_fd_write一名红fam_aligned282 fam_uncovered1 uncovered_list func|sa_fd_write|sa_fd_write|false|true,shadow绿aligned283 uncovered0 span_piece1,切后verdict/ref/span_from_family283 span_piece0,C md5 21987eedfc83fcc723e6b56488dab3f5红shadow切三同11413B;实施shadow d50614e加切391cce1:extern core-link第十七批core_batch_refs逐臂著录fd 1名(sa_fd_write sa_cx_fd_write n>=3;全单helper value无prelude无status臂,arity守卫镜像emit_core守卫下weak stub登记;该名另在core_externs既有sa_cx_fd_write helper块承载closure_extra不变1031;真fd语义既有sa_cx_fd_write helper不新增语义),独立标记extern_core_fd_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94588->94591 uncovered18->15 named59250->59253 declared55081->55084 families5904->5907 ref_edges source457036->457054 text_sa280976->280994 span_piece3 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94591 span_piece0 verdict/ref_from_family94591;剩余15 signal3/aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist153 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned291 uncovered1 aes残差 named186 unnamed105 families16 declared168 closure_extra0 pieces1 ws2 refs SA_CORE_LINK,sa_cx_fd_write,sa_fd_write,sa_p0,sa_p1,sa_p2,条件声明空aes-only不登记extern_core,1名全量合成roots1 aligned291 uncovered1 families16 declared168 ref组差0);suite分段定版2777/0/0非full基线2770加7(A450+450+450+988=2338/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段152,A4 5ce98103);语料478四模式1452份md5同段152 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅fd三例6bf3e9b1be/146bb75a67/b035b476ae族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,有效口径match348/timeout7同段152(C字节md5 diffs0+sweep同构),b035b476ae thr_sig interp仍timeout C rc8;结论:fd族真登记闭合切默认,uncovered18->15 fam_aligned94591/94606(99.98%),剩余signal3及小名12;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log191->192末条stream153-fd-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream153-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered15,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream153-fd-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "signal族真实现段(muse relay105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进,段153完工汇报106163自选剩余最大族signal 3真实现带测试不切默认;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream154-signal-batch-20261229.md checkpoint 5e2e726;基线a2ac89b tracked干净,基线语料现读复核合段153 final fam_aligned94591/94606 uncovered15四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数signal 3/3/1最大;minim先败后过:sa_signal_pending一名红fam_aligned282 fam_uncovered1 uncovered_list func|sa_signal_pending|sa_signal_pending|false|true,shadow绿aligned283 uncovered0 span_piece1,切后verdict/ref/span_from_family283 span_piece0,C md5 781b1f7ad3dd0d3fb82d09540ed49850红shadow切三同11791B;实施shadow 43049df加切36683d2:extern core-link第十八批core_batch_refs逐臂著录signal 1名(sa_signal_pending sa_cx_signal_pending n>=0;全单helper value无prelude无status臂,守卫恒真无arity-fallback路径;该名另在core_externs既有sa_cx_signal_pending helper块承载closure_extra不变1031;真signal语义既有sa_cx_signal_pending helper不新增语义),独立标记extern_core_signal_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94591->94594 uncovered15->12 named59253->59256 declared55084->55087 families5907->5910 ref_edges source457054->457063 text_sa280994->281003 span_piece3 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94594 span_piece0 verdict/ref_from_family94594;剩余12 aes2/bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1;pin blocklist154 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned291 uncovered1 aes残差 named186 unnamed105 families16 declared168 closure_extra0 pieces1 ws2 refs SA_CORE_LINK,sa_cx_signal_pending,sa_signal_pending,条件声明空aes-only signal_watch-only不登记extern_core多参仍登记,1名全量合成roots1 aligned291 uncovered1 families16 declared168 ref组差0);suite分段定版2784/0/0非full基线2777加7(A450+450+450+995=2345/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段153,A4 fc05bd13接手带TMPDIR复跑同md5);语料478四模式1452份md5同段153 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅signal三例6bf3e9b1be/146bb75a67/b035b476ae族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫接手复跑match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段153,b035b476ae thr_sig interp30s仍timeout C rc8;结论:signal族真登记闭合切默认,uncovered15->12 fam_aligned94594/94606(99.99%),剩余小名12;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log192->193末条stream154-signal-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream154-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered12,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream154-signal-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "aes族真实现段(muse relay106417段154完工c64b57e8已入账立即开段155 uncovered下一族真实现带测试先回小节名完工推远端回读报号仍不切默认流式,106848整点催办,watch relay106892回实况派续跑收口;依据链含105690转用户令暂停向主会话汇报成员自己小组消化自己抓主意推进与段154完工汇报106393自选剩余并列最大族aes 2;流式仍shadow,held/SAB/47类型差不碰):DESIGN-ruili-c-stream155-aes-batch-20261229.md checkpoint 67c3545;基线c64b57e tracked干净,基线语料现读复核合段154 final fam_aligned94594/94606 uncovered12四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数aes 2/1/2并列最大;minim先败后过:sa_aes_gcm_encrypt/decrypt两名红fam_aligned234 fam_uncovered2 uncovered_list两条func|sa_aes_gcm_*|sa_aes_gcm_*|false|true,shadow绿aligned236 uncovered0 span_piece2,切后verdict/ref/span_from_family236 span_piece0,C md5 9520ff6c10617d82f74174133ed97700红shadow切三同46308B;实施shadow 87de7e8加切ca05ab3:extern core-link第十九批core_batch_refs逐臂著录aes 2名(sa_aes_gcm_encrypt sa_cx_aes_gcm n>=10,sa_aes_gcm_decrypt sa_cx_aes_gcm n>=10;全单helper value无prelude无status臂,arity守卫镜像emit_core臂,n<10无登记;两名另在core_externs与aes_externs/aes_present既有sa_cx_aes_* helper块承载closure_extra不变1031;真AES-GCM语义既有sa_cx_aes_gcm helper不新增语义),独立标记extern_core_aes_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94594->94596 uncovered12->10 named59256->59258 declared55087->55089 families5910->5912 ref_edges source457063->457089 text_sa281003->281029 span_piece2 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94596 span_piece0 verdict/ref_from_family94596;剩余10 bcrypt2/io2/last2/unicode1/fs1/close1/sha256 1,unc_removed仅aes两名unc_added空,dual差仅aes一例8b38274649;pin blocklist155 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned353 uncovered1 sha256残差 named282 unnamed71 families17 declared266 closure_extra0 pieces0 ws2/1 refs SA_CORE_LINK,sa_aes_gcm_*,sa_cx_aes_gcm,sa_p0..sa_p9,条件声明空sha256-only短参不登记extern_core多参仍登记,2名全量合成roots2 aligned353 uncovered1 families17 declared266 ref组差0;旧aes残差pin十二处blocklist123/124/129/146-154迁sha256残差计数逐pin重探);suite分段定版2791/0/0非full基线2784加7(A450+450+450+1002=2352/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段154,A4 cba8558d接手带TMPDIR复跑同md5);语料478四模式1452份md5同段154 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅aes一例8b38274649族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫接手复跑match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段154,b035b476ae thr_sig interp30s仍timeout C rc8;结论:aes族真登记闭合切默认,uncovered12->10 fam_aligned94596/94606(99.99%),剩余小名10;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log193->194末条stream155-aes-batch ruling105690 type改 entry_id-,layers不变;证据known-fork-registry-stream155-evidence-20261229.jsonl 9行;残差:刀五仍未做,fam_uncovered10,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 105690,
  "segment": "stream155-aes-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "bcrypt族真实现段(muse relay106723若seg155已完工报号并自选下一段开工不等放行,段155完工汇报106906自选剩余并列最大族bcrypt 2;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream156-bcrypt-batch-20261230.md checkpoint 8223ea0;基线808f54e tracked干净,基线语料现读复核合段155 final fam_aligned94596/94606 uncovered10四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0,族计数bcrypt 2/1/2并列最大;minim先败后过:sa_bcrypt_hash/verify两名红fam_aligned241 fam_uncovered2 uncovered_list两条func|sa_bcrypt_*|sa_bcrypt_*|false|true,shadow绿aligned243 uncovered0 span_piece2,切后verdict/ref/span_from_family243 span_piece0,C md5 85bf96741cd831206320131d4b2ad93c红shadow切三同59561B;实施shadow 6dedb79加切f7a14f9:extern core-link第二十批core_batch_refs逐臂著录bcrypt 2名(sa_bcrypt_hash sa_cx_bcrypt_hash n>=6,sa_bcrypt_verify sa_cx_bcrypt_verify n>=5;全单helper value无prelude无status臂,arity守卫镜像emit_core臂,短参无登记;两名另在core_externs与bcrypt_externs/bcrypt_present既有sa_cx_bcrypt_* helper块承载closure_extra不变1031;真bcrypt语义既有sa_cx_bcrypt_hash/verify helper不新增语义),独立标记extern_core_bcrypt_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94596->94598 uncovered10->8 named59258->59260 declared55089->55091 families5912->5914 ref_edges source457089->457106 text_sa281029->281046 span_piece2 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94598 span_piece0 verdict/ref_from_family94598;剩余8 io2/last2/unicode1/fs1/close1/sha256 1,unc_removed仅bcrypt两名unc_added空,dual差仅bcrypt一例35777ba082;pin blocklist156 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned360 uncovered1 sha256残差 named288 unnamed72 families17 declared272 closure_extra0 pieces0 ws2/1 refs SA_CORE_LINK,sa_bcrypt_*,sa_cx_bcrypt_*,sa_p0..sa_p5/sa_p4,条件声明空sha256-only短参不登记extern_core多参仍登记,2名全量合成roots2 aligned360 uncovered1 families17 declared272 ref组差0);suite分段定版2798/0/0非full基线2791加7(A450+450+450+1009=2359/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段155,A4 51cabc6e,A4首跑pt1 spawn nul file FAIL pty flake三路rc42复跑1009/0);语料478四模式1452份md5同段155 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅bcrypt一例35777ba082族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b interp C rc0 stdout同)有效口径match348/timeout7同段155,b035b476ae thr_sig interp30s仍timeout C rc8;结论:bcrypt族真登记闭合切默认,uncovered10->8 fam_aligned94598/94606,剩余小名8;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log194->195末条stream156-bcrypt-batch ruling106723 type改 entry_id-,layers不变;证据known-fork-registry-stream156-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered8,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 106723,
  "segment": "stream156-bcrypt-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "io族真实现段(muse relay107007派段157 uncovered 8分类后最大族真实现带测试shadow后cut仍不切默认先回小节名推后报号不等放行,整点催办107096/107172/107244/107340/107456/107570,watch relay107573回实况派续跑收口;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream157-io-batch-20261230.md checkpoint 2335682;基线c0105f5 tracked干净,基线语料现读复核合段156 final fam_aligned94598/94606 uncovered8四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0 dual差0,族计数io 2/2/1并列最大;minim先败后过:sa_io_read一名红fam_aligned300 fam_uncovered1 uncovered_list func|sa_io_read|sa_io_read|false|true(基线c0105f5 worktree亲核),shadow绿aligned301 uncovered0 span_piece1,切后verdict/ref/span_from_family301 span_piece0,C md5 508ef0d7d825df99700dbec925ffea2f红shadow切三同40364B;实施shadow fddb57c加切687ac8e:extern core-link第二十一批core_batch_refs逐臂著录io 1名(sa_io_read sa_cx_io_read n>=4;单helper value无prelude无status臂,arity守卫镜像emit_core臂57233,短参无登记;名另在core_externs与io/time helper名单既有sa_cx_io_read helper块承载closure_extra不变1031;真io语义既有sa_cx_io_read helper不新增语义),独立标记extern_core_io_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status,refs行字母序sa_cx_io_read在sa_io_read前;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94598->94600 uncovered8->6 named59260->59262 declared55091->55093 families5914->5916 ref_edges source457106->457120 text_sa281046->281060 span_piece2 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变 fine_anchored94606 derived0,md5 diffs0;切后span_from_family94600 span_piece0 verdict/ref_from_family94600;剩余6 last2/unicode1/fs1/close1/sha256 1,unc_removed仅sa_io_read两条unc_added空,dual差仅io两例726af4dbef/17dc9f1ff3;pin blocklist157 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned418 uncovered1 sha256残差 named290 unnamed128 families16 declared274 closure_extra0 pieces1 ws2 refs SA_CORE_LINK,sa_cx_io_read,sa_io_read,sa_p0..sa_p3,条件声明空sha256-only短参不登记extern_core多参仍登记,1名全量合成roots1 aligned418 uncovered1 families16 declared274 ref组差0;A4首跑family_covers FAIL refs序修正后复跑1016/0);suite分段定版2805/0/0非full基线2798加7(A450+450+450+1016=2366/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段156,A4 ef919981);语料478四模式1452份md5同段156 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅io两例726af4dbef/17dc9f1ff3族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b/9167d8f1f9 interp C rc0 stdout同)有效口径match348/timeout7同段156,b035b476ae thr_sig interp30s仍timeout C rc8;结论:io族真登记闭合切默认,uncovered8->6 fam_aligned94600/94606,剩余小名6;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log195->196末条stream157-io-batch ruling107007 type改 entry_id-,layers不变;证据known-fork-registry-stream157-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered6,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107007,
  "segment": "stream157-io-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "last族真实现段(muse relay107679派段158自选剩余最大族真实现带测试先回小节名推后报号流式仍shadow不切默认,整点催办107764/107840/107920/107989/108054/108129,watch relay108146回实况派续跑收口;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream158-last-batch-20261230.md f826e3a;基线c62883a tracked干净,基线语料现读复核合段157 final fam_aligned94600/94606 uncovered6四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 1452份md5 diffs0 dual差0,族计数last 2/2/1最大;minim先败后过:sa_last_errno一名红fam_aligned282 fam_uncovered1 uncovered_list func|sa_last_errno|sa_last_errno|false|true,shadow绿aligned283 uncovered0 span_piece1,切后verdict/ref/span_from_family283 span_piece0,C md5 8cc1ee39c171e05f9876b40c24f6a335红shadow切三同11066B;实施shadow 3f10418加切a7184fd:extern core-link第二十二批core_batch_refs逐臂著录last 1名(sa_last_errno sa_cx_last_errno n>=0;单helper value无prelude无status臂,守卫n>=0恒真任意参声明均登记;名另在core_externs与thr/fd/errno/signal helper名单既有sa_cx_last_errno helper块承载closure_extra不变1031;真errno语义既有sa_cx_last_errno helper不新增语义),独立标记extern_core_last_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94600->94602 uncovered6->4 named59262->59264 declared55093->55095 families5916->5918 ref_edges source457120->457126 text_sa281060->281066 span_piece2 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变,md5 diffs0;切后span_from_family94602 span_piece0 verdict/ref_from_family94602;剩余4 unicode1/fs1/close1/sha256 1,unc_removed仅sa_last_errno两条unc_added空,dual差仅last两例6bf3e9b1be/146bb75a67;pin blocklist158 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned400 uncovered1 sha256残差 named291 unnamed109 families19 declared273 closure_extra0,refs SA_CORE_LINK,sa_cx_last_errno,sa_last_errno,条件声明空sha256-only不登记extern_core本名与多参仍登记,1名全量合成ref组差0);suite分段定版2812/0/0非full基线2805加7(A450+450+450+1023=2373/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段157,A3首跑日志NUL洞复跑450/0定版,A4 6dfba4da含blocklist158 7名;test/test_sci.ml分段variant已还原纯pin版);语料478四模式1452份md5同段157 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅last两例6bf3e9b1be/146bb75a67族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段157,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:last族真登记闭合切默认,uncovered6->4 fam_aligned94602/94606,剩余小名4;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log196->197末条stream158-last-batch ruling107679 type改 entry_id-,layers不变;证据known-fork-registry-stream158-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered4,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107679,
  "segment": "stream158-last-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "unicode族真实现段(muse relay107679派uncovered最大族真实现带测试shadow后cut仍不切默认推后报号不等放行,段158完工汇报relay108171自选段159;四族并列各1按分类清单顺序unicode/fs/close/sha256取首个unicode;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream159-unicode-batch-20261230.md 88d57a3;基线09fa53c tracked干净,基线语料现读复核合段158 final fam_aligned94602/94606 uncovered4四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 dual_consistent全真,族计数unicode1/fs1/close1/sha256 1并列;minim先败后过:sa_unicode_normalize一名红fam_aligned241 fam_uncovered1 uncovered_list func|sa_unicode_normalize|sa_unicode_normalize|false|true,shadow绿aligned242 uncovered0 span_piece1,切后verdict/ref/span_from_family242 span_piece0,C md5 7a7efc1ac7e27180f66a62e5b9b1f130红shadow切三同270399B;实施shadow 1dabce5加切a958af7:extern core-link第二十三批core_batch_refs逐臂著录unicode 1名(sa_unicode_normalize sa_cx_unicode_normalize n>=5;单helper value无prelude无status臂;名另在core_externs与unicode_externs/unicode_present helper名单既有sa_cx_uni_* helper块承载closure_extra不变1031;真normalize语义既有sa_cx_unicode_normalize helper不新增语义),独立标记extern_core_unicode_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94602->94603 uncovered4->3 named59264->59265 declared55095->55096 families5918->5919 ref_edges source457126->457134 text_sa281066->281074 span_piece1 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变,md5 diffs0;切后span_from_family94603 span_piece0 verdict/ref_from_family94603;剩余3 fs1/close1/sha256 1,unc_removed仅sa_unicode_normalize一条unc_added空,dual差仅unicode一例e273d37f66;pin blocklist159 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned359 uncovered1 sha256残差 named287 unnamed72 families16 declared271 closure_extra0,refs SA_CORE_LINK,sa_cx_unicode_normalize,sa_p0..sa_p4,sa_unicode_normalize,条件声明空sha256-only与4参不登记extern_core本名5参与多参仍登记,1名全量合成ref组差0);suite分段定版2819/0/0非full基线2812加7(A450+450+450+1030=2380/0,B426/0,尾13/0,67调用恰覆盖一次;A整跑570s包装超时于A1/A2后variant自pin版还原A3/A4以SEG_ONLY复跑;A1/A2/A3/B/尾日志md5同段158,A4 88a4e64e含blocklist159 7名;test/test_sci.ml分段variant已还原纯pin版);语料478四模式1452份md5同段158 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅unicode一例e273d37f66族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段158,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:unicode族真登记闭合切默认,uncovered4->3 fam_aligned94603/94606,剩余小名3;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log197->198末条stream159-unicode-batch ruling107679 type改 entry_id-,layers不变;证据known-fork-registry-stream159-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered3,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107679,
  "segment": "stream159-unicode-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs族真实现段(muse relay107679派uncovered最大族真实现带测试shadow后cut仍不切默认推后报号不等放行,段159完工汇报relay108211自选段160;三族并列各1按分类清单顺序fs/close/sha256取首个fs;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream160-fs-batch-20261230.md 945a573;基线7908519 tracked干净,基线语料现读复核合段159 final fam_aligned94603/94606 uncovered3四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 dual_consistent全真,族计数fs1/close1/sha256 1并列;minim先败后过:sa_std_fs_canonicalize一名红fam_aligned769 fam_uncovered1 uncovered_list func|sa_std_fs_canonicalize|sa_std_fs_canonicalize|false|true,shadow绿aligned770 uncovered0 span_piece1,切后verdict/ref/span_from_family770 span_piece0,C md5 1e17ce4e6d262ef246b1007dcb87cf55红shadow切三同57593B;实施shadow 5e25a22加切98f23c9:extern core-link第二十四批core_batch_refs逐臂著录fs 1名(sa_std_fs_canonicalize sa_cx_fs_canonicalize n>=3;单helper value无prelude无status臂;名另在core_externs与fs helper名单既有sa_cx_fs_* helper块承载closure_extra不变1031;真canonicalize语义既有sa_cx_fs_canonicalize helper不新增语义),独立标记extern_core_fs_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94603->94604 uncovered3->2 named59265->59266 declared55096->55097 families5919->5920 ref_edges source457134->457140 text_sa281074->281080 span_piece1 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变,md5 diffs0;切后span_from_family94604 span_piece0 verdict/ref_from_family94604;剩余2 close1/sha256 1,unc_removed仅sa_std_fs_canonicalize一条unc_added空,dual差仅fs一例016f2b8414;pin blocklist160 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned887 uncovered1 sha256残差 named567 unnamed320 families18 declared548 closure_extra3,refs SA_CORE_LINK,sa_cx_fs_canonicalize,sa_p0..sa_p2,sa_std_fs_canonicalize,条件声明空sha256-only与2参不登记extern_core本名3参与多参仍登记,1名全量合成ref组差0);suite分段定版2826/0/0非full基线2819加7(A450+450+450+1037=2387/0,B426/0,尾13/0,67调用恰覆盖一次;A1/A2/A3/B/尾日志md5同段159,A4 2bade0a9含blocklist160 7名;test/test_sci.ml分段variant已还原纯pin版);语料478四模式1452份md5同段159 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅fs一例016f2b8414族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b interp C rc0 stdout同,9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段159,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:fs族真登记闭合切默认,uncovered3->2 fam_aligned94604/94606,剩余小名2;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log198->199末条stream160-fs-batch ruling107679 type改 entry_id-,layers不变;证据known-fork-registry-stream160-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered2,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107679,
  "segment": "stream160-fs-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "close族真实现段(muse relay107679派uncovered最大族真实现带测试shadow后cut仍不切默认推后报号不等放行,段160完工汇报relay108237自选段161;两族并列各1按分类清单顺序close/sha256取首个close;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream161-close-batch-20261230.md cc85a6a;基线956d44e tracked干净,基线语料现读复核合段160 final fam_aligned94604/94606 uncovered2四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 dual_consistent全真,1452份md5对段160 final diffs0 dual差0,族计数close1/sha256 1并列;minim先败后过:sa_std_close一名红fam_aligned769 fam_uncovered1 uncovered_list func|sa_std_close|sa_std_close|false|true,shadow绿aligned770 uncovered0 span_piece1,切后verdict/ref/span_from_family770 span_piece0,C md5 ea8d3d2896155133db64d96d750262bc红shadow切三同28083B;实施shadow 69b14c1加切43261cf:extern core-link第二十五批core_batch_refs逐臂著录close 1名(sa_std_close sa_cx_fs_std_close n>=1;单helper value无prelude无status臂;名另在core_externs与fs helper名单既有sa_cx_fs_* helper块承载closure_extra不变1031;真close语义既有sa_cx_fs_std_close helper不新增语义),独立标记extern_core_close_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94604->94605 uncovered2->1 named59266->59267 declared55097->55098 families5920->5921 ref_edges source457140->457144 text_sa281080->281084 span_piece1 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变,md5 diffs0;切后span_from_family94605 span_piece0 verdict/ref_from_family94605;剩余1 sha256 1,unc_removed仅sa_std_close一条unc_added空,dual差仅close一例281fbab89b;pin blocklist161 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned887 uncovered1 sha256残差 named567 unnamed320 families18 declared548 closure_extra3,refs SA_CORE_LINK,sa_cx_fs_std_close,sa_p0,sa_std_close,条件声明空sha256-only与0参不登记extern_core本名1参与多参仍登记,1名全量合成ref组差0);suite分段定版2833/0/0非full基线2826加7(A450+450+450+1044=2394/0,B426/0,尾13/0,67调用恰覆盖一次;A整跑570s包装超时于A1/A2后variant自git加pin还原A3/A4以SEG_ONLY复跑;A1/A2/A3/B/尾日志md5同段160,A4 4d87a90b含blocklist161 7名;test/test_sci.ml分段variant已还原纯pin版);语料478四模式1452份md5同段160 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅close一例281fbab89b族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b interp C rc0 stdout同,9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段160,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:close族真登记闭合切默认,uncovered2->1 fam_aligned94605/94606,剩余小名1;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log199->200末条stream161-close-batch ruling107679 type改 entry_id-,layers不变;证据known-fork-registry-stream161-evidence-20261230.jsonl 9行;残差:刀五仍未做,fam_uncovered1,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107679,
  "segment": "stream161-close-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sha256族真实现清零段(muse relay107679派uncovered最大族真实现带测试shadow后cut仍不切默认推后报号不等放行,段161完工汇报relay108293自选段162=sha256族清零,watch relay108296声明开工;用户2026-12-28终局令分批清零后紧随刀五,本段清零刀五留下一轮本轮不开;流式仍shadow不切默认不改cap,held/SAB/47类型差不碰):DESIGN-ruili-c-stream162-sha256-batch-20261230.md 3238a9b;基线16e0b94 tracked干净,基线语料现读复核合段161 final fam_aligned94605/94606 uncovered1四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693 dual_consistent全真,1452份md5对段161 final diffs0 dual差0,族计数sha256 1末族;minim先败后过:sa_sha256一名红fam_aligned343 fam_uncovered1 uncovered_list func|sa_sha256|sa_sha256|false|true,shadow绿aligned344 uncovered0 span_piece1,切后verdict/ref/span_from_family344 span_piece0,C md5 cd4df9388568ab3c97877909dc8e20dc红shadow切三同49979B;实施shadow 73ba633加切352e72a:extern core-link第二十六批core_batch_refs逐臂著录sha256 1名(sa_sha256 sa_cx_cr_hash n>=3;单helper value无prelude无status臂;名另在core_externs与crypto_externs名单既有sa_cx_cr_* helper块承载closure_extra不变1031;真sha256语义既有sa_cx_cr_hash(2,...) helper不新增语义),独立标记extern_core_sha256_cut shadow先行dual全零差后切,每体extern_core动态族root_names段115通道refs公式SA_CORE_LINK加自名加helper加每参sa_p加sa_fallible iff fallible-or-status加sa_fr iff status;bin/main.ml与lib/compile.ml diff0;shadow读数:语料fam_aligned94605->94606 uncovered1->0 named59267->59268 declared55098->55099 families5921->5922 ref_edges source457144->457150 text_sa281084->281090 span_piece1 fam名判定straddle declared-missing overlap ref组missing extra closure-missing decl-missing全0 ref_fallback0 closure_extra1031不变,md5 diffs0;切后span_from_family94606 span_piece0 verdict/ref_from_family94606;剩余0清零,unc_removed仅sa_sha256一条unc_added空,dual差仅sha256一例2f82dfa9f3;pin blocklist162 7名(family_covers/decl_conditional/synthetic_shadow_uncut/verdict_eq_text/accounting/escapes_independent/report_fields_byte_eq,A4含7名全ok;pin程序aligned344 uncovered0无残差 named273 unnamed71 families15 declared257 closure_extra0,refs SA_CORE_LINK,sa_cx_cr_hash,sa_p0..sa_p2,sa_sha256,条件声明空0参与2参不登记extern_core本名3参与多参仍登记,1名全量合成ref组差0;旧残差见证pin123/124/129/146-161共19块73检期望随清零更新uncovered1->0 aligned/named/families/declared/span各加1);suite分段2840非full基线2833加7通过2839失败1(A450+449+450+1051,B426/0,尾13/0,67调用恰覆盖一次;唯一失败emit_c core_http_client在A2,基线16e0b94同范围533复现同红定性环境loopback http非回归;A整跑包装570s超时于A3后variant自git还原A3/A4以SEG_ONLY复跑;A1/A3/B/尾日志md5同段161,A4 c6cbee31含blocklist162 7名;test/test_sci.ml分段variant已还原纯pin版);语料478四模式1452份md5同段161 final diffs0(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),dual差仅sha256一例2f82dfa9f3族登记变化,hello默认md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段161,b035b476ae thr_sig interp30s仍timeout C rc8 stdout同1字节;结论:sha256族真登记闭合切默认,uncovered1->0清零 fam_aligned94606/94606;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log200->201末条stream162-sha256-batch ruling107679 type改 entry_id-,layers不变;证据known-fork-registry-stream162-evidence-20261230.jsonl 9行;残差:刀五下一轮,fam_uncovered0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 107679,
  "segment": "stream162-sha256-batch",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "刀五删文本解析段(用户2026-12-28终局令分批清零后紧随刀五删文本解析BEAR读数并行不等试拼,muse relay108403段162清零记账72791c47下一轮刀五按终局令开,watch relay108406回muse开工;流式仍shadow不切默认不改cap,held/SAB/47类型差不碰,禁整env探查):DESIGN-ruili-c-stream163-knife5-20261230.md d6c3228(消费者盘点+登记缺口A piece名表/B细块refs/C未登记跨度/D空白归属+report退役口径);基线72791c4 tracked干净,基线语料现读合段162 final fam_aligned94606/94606 uncovered0四模式总量默认17616826逃生32390255 shrink_only17620004 pool_only32385693,1452份md5对段162 diffs0;minim先败后过:hello/fib/vtable/sha256默认与SA_EMIT_C_BLOCKLIST=0文本法md5全同(hello c522e7de0392ba0f47aab8e55550d8fc 35049B fib 224cd07e2d709fe59ed0e58e4bd10c53 36395B vtable e68f39e9a8ab515b269c8f2779638622 52404B sha256 cd4df9388568ab3c97877909dc8e20dc 49979B),删后默认md5三同含fam10 e4066b28ea98bd3bbdb0763228c08eac 76746B;实施checkpoint 8b6d9b0 piece名登记表98静态族2844 pieces入源码fs_piece_names plumbing旧判定仍活,刀五6a96d7b删文本chunk分类器/shrink_analyze/shrink_c/collision/SA_EMIT_C_BLOCKLIST=0逃生/dual文本侧/constpool_c粗归属(+511/-2134行),生产shrink与constpool判定只读块清单/family登记,词法字面量扫描保留,未登记跨度保守root unit(names空refs=span词法标识符扫描),无families时shrink_c_blocklist=全文本保守语义明示;emit_c.ml 71490->71146行net,登记表+1163行;bin/main.ml与lib/compile.ml diff0;语料478四模式1452份md5对基线diffs0四模式总量全同,fam_aligned94606 uncovered0 fine_anchored94606 derived0 ref_edges_source457150 cp_candidates10456=cp_fine cp_coarse0 cp_pooled53 cp_replacements267 straddle363全同,dual差仅退役/重定义字段363例:chunks97681->97314(=units,尾随ws单位退役)units97677->97314 list_keep17619633->17616949 text_keep=list_keep ref_edges_text_sa281090->0 ref_closure_extra_entry1031->0 ambig_chunks403->0 name_mismatch1->0 ws/coll/dual差字段恒0退役明示非对拍通过;pin blocklist163 7名(escape_retired_noop/verdict_registration_only/piece_names_anchored_hello/residual_conservative_root/constpool_no_coarse_delegation/report_retired_fields/accounting_identities,A4含7名全ok)77ad3ea,旧pin同步87f16ee/7f8818b(verdict/escapes/constpool/collision改登记oracle,closure_extra38+5处,span/ref guard10检,blocklist80/82/84/85/111新语义);suite分段2847非full基线2840加7全过2847/0/0(A450+450+450+1058,B426/0,尾13/0,67调用恰覆盖一次;段162唯一红emit_c core_http_client本轮A2通过环境抖动消退;A整跑570s包装超时A3孤儿跑完450/0,variant逆gate变换加HEAD main还原纯pin版后提交,A4首跑56红次跑4红全退役计数pin期望同步后1058/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 36f34653 b c6cf2b7d tail e8e34230;test/test_sci.ml已还原纯pin版tracked干净);478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段162,b035b476ae thr_sig interp30s仍timeout C rc8;结论:刀五真删落地,文本解析判定面清零,uncovered0 fam_aligned94606/94606;流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log201->202末条stream163-knife5 ruling108403 type改 entry_id-,layers不变;证据known-fork-registry-stream163-evidence-20261230.jsonl 9行;残差:细块refs仍span词法标识符派生源侧refs镜像下一刀,dyn族piece名声明标识符匹配,extern_core_*_cut标记未清fs_cut仍shadow/cut开关,sa_std_compress_supported core body无extern_core登记臂(core_batch_refs缺臂语料外形状保守root未修),report退役字段恒0保留JSON形状,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108403,
  "segment": "stream163-knife5",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "extern_core标记清+compress登记臂段(用户2026-12-30 20:40主会话放行段164,muse relay108548派单,范围段163 RESULT残留面第3/4条;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream164-cut-markers-compress-arm-20261230.md 5431d10(消费者盘点34标记逐个裁定+fs_cut保留理由+字节不变证明+pin同步面);基线3328bf4 tracked干净;红探针:minim sa_std_compress_supported基线aligned246 uncovered1 untagged列表families12 declared162 named178 ref_edges864 C36636B md5 53ddf5b4fd8d68d6140c312f003dac7b,grep let *_cut=true计数34;实施817d27b:删34个恒true *_cut标记(cond_dyn/argc_builtin/fs_nh_std/thr_fd_sig/thr_other/header/extern_weak加27个extern_core批次标记)及专属注释,emit_family_pieces/dyn_close删?cut形参构造fs_cut=true直写,core_batch_refs三元组降二元组437臂去cut元返回值只剩refs,发射循环Some refs;core_batch_refs末加sa_std_compress_supported臂(n>=1单helper sa_cx_comp_supported无prelude无status,guard镜像emit_core);lib/emit_c.ml 71146->70885行(+490/-750),bin/main.ml与lib/compile.ml diff0;绿:minim aligned247 uncovered0 families13 declared163 named179 ref_edges868,C md5同基线53ddf5b4 36636B,hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变,grep let *_cut=true与~cut:/?cut/batch_cut计数0仅fs_cut字段保留21处提及;fs_cut字段与分析uncut分支保留登记:非恒true标记而是shadow/cut语义机制本身,下一批新族仍走shadow先行dual全零后切,test116处合成uncut pin面,生产恒true不冒称全清;pin bd0af47 blocklist164 7名(compress_family_covers/compress_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),blocklist163残差pin改名residual_registered_stream164期望uncovered1->0 aligned247语义变化明示保守root转登记root字节不变;suite分段2854非full基线2847加7全过2854/0/0(A450+450+450+1065,B426/0,尾13/0;A4首跑遭runtime重启中断variant未还原,纯pin版重施插入还原提交后全段复跑;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 26017492 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段163);语料478四模式1452份md5对段163 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(acfa451075/ad9bab9cfa/e4bc24474d/29755ec96b interp C rc0 stdout同)有效口径match348/timeout7同段163,b035b476ae thr_sig interp30s仍timeout C rc8;结论:34标记真清+compress臂登记闭合,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log202->203末条stream164-cut-markers-compress-arm ruling108548 type改 entry_id-,layers不变;证据known-fork-registry-stream164-evidence-20261230.jsonl 9行;残差:fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,其余5个sa_std_compress_*名仍无core_batch_refs臂(本段口径外未测),report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108548,
  "segment": "stream164-cut-markers-compress-arm",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "其余5个sa_std_compress_*登记臂段(muse relay108687派单下一段自取残余面,watch relay108688认领段165,承段164 RESULT残留面第4条;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream165-compress-arms-20261230.md 9960163(消费者盘点5名全可登记+红探针+字节不变证明);基线876acf6 tracked干净;红探针:逐名单源minim基线aligned246 uncovered1 untagged逐名列表families12 declared162 named178 ref_edges864,C md5 encode be352b1f 41670B/decode 63cb8b25 40934B/buffer_data bed55313 20725B/buffer_len ceb9e73e 10404B/buffer_free 770f6756 10431B;5名合源aligned246 uncovered1(仅encode一条untagged,连续body细块记账不如实按5冒称)families12 declared162 named178 ref_edges864 C52779B md5 068038d51ad3005f5f28cdc9c7068c2b;实施a519f15:core_batch_refs supported臂后加5臂(encode/decode n>=4,buffer_data/buffer_len/buffer_free n>=1,单helper sa_cx_comp_*对应名无prelude无status,guard镜像emit_core),lib/emit_c.ml +19行,bin/main.ml与lib/compile.ml diff0;绿:逐名aligned247 uncovered0 families13 declared163 named179 ref_edges871/871/868/868/868 C md5逐名同基线;合源aligned251 uncovered0 families17 declared167 named183 unnamed68 ref_edges890 C md5同基线068038d5 52779B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;6个compress名至此全登记;pin 81ca854 blocklist165 7名(compress5_family_covers/compress5_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c A4跑1068过4红(family_covers/decl_conditional/verdict_registration_only/report_fields_byte_eq FAIL,3个不变式检ok)实现后绿1072/0/0;suite分段2861非full基线2854加7全过2861/0/0(A450+450+450+1072,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 bb7db337 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段164);语料478四模式1452份md5对段164 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段164,b035b476ae thr_sig interp30s仍timeout C rc8;结论:5名登记臂闭合compress全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log203->204末条stream165-compress5-arms ruling108687 type改 entry_id-,layers不变;证据known-fork-registry-stream165-evidence-20261230.jsonl 9行;残差:fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108687,
  "segment": "stream165-compress5-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_bytes_buffer_*全族7名登记臂段(muse relay108753派单下一段自取未覆盖面,watch relay108755认领段166;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream166-bytes-buffer-arms-20261230.md a9a5ad6(盘点core_externs1217名core_batch_refs登记臂443名无臂774名其中emit_core字面臂759名process_ext通用臂15名,选sa_bytes_buffer全族7名+红探针+字节不变证明);基线a0c241d tracked干净;红探针:逐名单源minim基线aligned334 uncovered1 untagged逐名列表families13 declared245 named261 unnamed73 ref_edges1345,C md5 new 3da30135 11246B/append 875dec7b 30701B/append_byte b4033b24 30782B/data af4d2c74 21488B/len e0abc51d 11150B/clear 0bf4d26b 11201B/free 847d5f71 11166B;7名合源aligned334 uncovered1(仅new一条untagged,连续body细块记账不按7冒称)families13 declared245 named261 ref_edges1345 C40894B md5 89e118f34637cd1eb385c68bd24f2080;实施6c6a031:core_batch_refs compress臂后加7臂(new n>=0,append n>=3,append_byte n>=2,data/len/clear/free n>=1,单helper sa_cx_st_bbuf_*对应名无prelude无status,guard镜像emit_core),lib/emit_c.ml +23行,bin/main.ml与lib/compile.ml diff0;绿:逐名aligned335 uncovered0 families14 declared246 named262 ref_edges1348/1351/1350/1349/1349/1349/1349 C md5逐名同基线;合源aligned341 uncovered0 families20 declared252 named268 unnamed73 ref_edges1375 C md5同基线89e118f3 40894B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;bytes_buffer全族7名至此全登记,无臂残余767名;pin 90a07b8 blocklist166 7名(bbuf7_family_covers/bbuf7_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c A4跑1074过5红(4个pin检FAIL,3个不变式检ok,另ssh server openssh pubkey interop FAIL ssh_rc=255绿跑复核清)实现后绿1079/0/0;suite分段2868非full基线2861加7全过2868/0/0(A450+450+450+1079,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 4b045fe5 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段165);语料478四模式1452份md5对段165 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段165,b035b476ae thr_sig interp30s仍timeout C rc8;结论:7名登记臂闭合bytes_buffer全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log204->205末条stream166-bbuf7-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream166-evidence-20261230.jsonl 9行;残差:core无臂767名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream166-bbuf7-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_idset_*全族7名登记臂段(muse relay108753派单下一段自取未覆盖面,watch relay108800认领段167;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream167-idset-arms-20261230.md 74e0d0c(盘点core_externs1217名core_batch_refs登记臂450名无臂767名含process_ext通用臂15名,选sa_idset全族7名+红探针+字节不变证明);基线dd68609 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,new/has/len aligned342 families15 declared248 named264 unnamed78 ref_edges1353(store_out守卫),free/add/remove/clear aligned334 families13 declared245 named261 unnamed73 ref_edges1345,C md5 new ef627041 39527B/free ec735bbb 11347B/add a39afe28 11922B/has 253c87b9 39921B/remove 0418f029 11907B/len 32ad385d 39694B/clear 8379d55a 11551B;7名合源aligned342 uncovered1(仅new一条untagged,连续body细块记账不按7冒称)families15 declared248 named264 ref_edges1353 C45642B md5 e7967cefb12f6ace7667627c1c6be148;实施2627c79:core_batch_refs bytes_buffer臂后加7臂(new/free/clear n>=1,add/remove/len n>=2,has n>=3,单helper sa_cx_st_idset_*对应名无prelude无status,guard镜像emit_core),lib/emit_c.ml +23行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned343/335 families16/14 declared249/246 named265/262 ref_edges1357/1349/1350/1359/1350/1358/1349 C md5逐名同基线;合源aligned349 uncovered0 families22 declared255 named271 unnamed78 ref_edges1386 C md5同基线e7967cef 45642B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;idset全族7名至此全登记,无臂残余760名;pin ba0c6ce blocklist167 7名(idset7_family_covers/idset7_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2108-2114跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1086/0/0;suite分段2875非full基线2868加7全过2875/0/0(A450+450+450+1086,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 c586bf1a b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段166);语料478四模式1452份md5对段166 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段166,b035b476ae thr_sig interp30s仍timeout C rc8;结论:7名登记臂闭合idset全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log205->206末条stream167-idset7-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream167-evidence-20261230.jsonl 9行;残差:core无臂760名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream167-idset7-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_hmac_*全族5名登记臂段(muse relay108753派单下一段自取未覆盖面,watch relay108859认领段168;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream168-hmac-arms-20261230.md b2c0340(盘点core_externs1217名core_batch_refs登记臂457名无臂760名含process_ext通用臂15名,选sa_hmac全族5名+红探针+字节不变证明);基线b320887 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,5名全aligned343 families14 declared256 named272 unnamed71 ref_edges1313,C md5 sha1 6de24fa7 51712B/sha256 c1f6928f 51718B/sha512 a6d50440 51719B/sha1_hex ba81eed9 52593B/sha256_hex 0a9fbd3a 52599B;5名合源aligned343 uncovered1(仅sha1一条untagged,连续body细块记账不按5冒称)families14 declared256 named272 ref_edges1313 C56154B md5 c53eca51583d154c2132cada64ed39c4;实施6cbe228:core_batch_refs idset臂后加5臂(sha1/sha256/sha512 n>=5经sa_cx_cr_hmac_entry,sha1_hex/sha256_hex n>=7经sa_cx_cr_hmac_hex,单helper无prelude无status,guard镜像emit_core),lib/emit_c.ml +19行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned344 families15 declared257 named273 unnamed71 ref_edges1321/1321/1321/1323/1323 C md5逐名同基线;合源aligned348 uncovered0 families19 declared261 named277 unnamed71 ref_edges1357 C md5同基线c53eca51 56154B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;hmac全族5名至此全登记,无臂残余755名;pin 6c5df41 blocklist168 7名(hmac5_family_covers/hmac5_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2115-2121跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1093/0/0;suite分段2882非full基线2875加7全过2882/0/0(A450+450+450+1093,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 41ca9770 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段167);语料478四模式1452份md5对段167 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(29755ec96b/cf492840ed/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段167,b035b476ae thr_sig interp30s仍timeout C rc8;结论:5名登记臂闭合hmac全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log206->207末条stream168-hmac5-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream168-evidence-20261230.jsonl 9行;残差:core无臂755名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream168-hmac5-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_mem_*全族5名登记臂段(muse relay108753派单下一段自取未覆盖面,watch本轮自选段169夜间静默未发认领;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream169-mem-arms-20261231.md e0bfb38(盘点core_externs1217名core_batch_refs登记臂462名无臂755名含process_ext通用臂15名,选sa_mem全族5名+红探针+字节不变证明);基线9a77659 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,5名全aligned286 families13 declared192 named214 unnamed72 ref_edges1066,C md5 free 5f24fa88 19589B/realloc 213ae3cb 22582B/copy 3267f576 36046B/copy_nonoverlapping 91cbd88f 36091B/set 770d3a87 28551B;5名合源aligned286 uncovered1(仅free一条untagged,连续body细块记账不按5冒称)families13 declared192 named214 ref_edges1066 C45877B md5 e2a307290b0fd96428feb1abfa2525f0;实施9585c0c:core_batch_refs hmac臂后加5臂(free n>=1经sa_cx_mem_release,realloc n>=2经sa_cx_mem_realloc,copy/copy_nonoverlapping n>=3经sa_cx_mem_copy,set n>=3经sa_cx_mem_set,单helper无prelude无status,guard镜像emit_core),lib/emit_c.ml +20行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned287 families14 declared193 named215 unnamed72 ref_edges1070/1071/1072/1072/1072 C md5逐名同基线;合源aligned291 uncovered0 families18 declared197 named219 unnamed72 ref_edges1093 C md5同基线e2a30729 45877B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;mem全族5名至此全登记,登记臂462->467,无臂残余750名;pin 62e49b7 blocklist169 7名(mem5_family_covers/mem5_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2122-2128跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1100/0/0;suite分段2889非full基线2882加7全过2889/0/0(A450+450+450+1100,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 15df7648 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段168);语料478四模式1452份md5对段168 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,cf492840ed本轮全扫已match)有效口径match348/timeout7同段168,b035b476ae thr_sig interp30s仍timeout C rc8;结论:5名登记臂闭合mem全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log207->208末条stream169-mem5-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream169-evidence-20261231.jsonl 9行;残差:core无臂750名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream169-mem5-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "npm_*全族6名登记臂段(muse relay108753派单下一段自取未覆盖面,watch本轮认领段170夜间静默未发认领;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream170-npm-arms-20261231.md 0324099(盘点core_externs1217名core_batch_refs登记臂467名无臂750名含process_ext通用臂15名,选npm全族6名+红探针+字节不变证明);基线e76befe tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,6名全aligned292 families12 declared191 named207 unnamed85 ref_edges1093,C md5 isabs aa2dfeab 30671B/iseq 7fb02107 11976B/ns_isabs ee4b0475 30680B/ns_iseq af8884cc 11985B/parallelism 7f98773f 11454B/totalmem f51dc042 11846B;6名合源aligned292 uncovered1(仅isabs一条untagged,连续body细块记账不按6冒称)families12 declared191 named207 ref_edges1093 C33972B md5 5eb29a8bdfefaa21e525bff235e7bfe8;实施c55e63f:core_batch_refs mem臂后加6臂(isabs/ns_isabs n>=2经sa_cx_npm_isabs,iseq/ns_iseq n>=4经sa_cx_npm_iseq,totalmem/parallelism n>=0经sa_cx_npm_totalmem/parallelism,单helper无prelude无status,guard镜像emit_core),lib/emit_c.ml +23行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned293 families13 declared192 named208 unnamed85 ref_edges1098/1100/1098/1100/1096/1096 C md5逐名同基线;合源aligned298 uncovered0 families18 declared197 named213 unnamed85 ref_edges1123 C md5同基线5eb29a8b 33972B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;npm全族6名至此全登记,登记臂467->473,无臂残余744名;pin 38122ab blocklist170 7名(npm6_family_covers/npm6_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2129-2135跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1107/0/0;suite分段2896非full基线2889加7全过2896/0/0(A450+450+450+1107,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 b0498af0 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段169);语料478四模式1452份md5对段169 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段169,b035b476ae thr_sig interp30s仍timeout C rc8;结论:6名登记臂闭合npm全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log208->209末条stream170-npm6-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream170-evidence-20261231.jsonl 9行;残差:core无臂744名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream170-npm6-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_term_*全族7名登记臂段(muse relay108753派单下一段自取未覆盖面,watch本轮认领段171夜间静默未发认领;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream171-term-arms-20261231.md e2da033(盘点core_externs1217名core_batch_refs登记臂473名无臂744名含process_ext通用臂15名,选sa_term全族7名+红探针+字节不变证明);基线2af834e tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,7名全aligned912 families15 declared498 named517 unnamed395 ref_edges8050,C md5 raw_enter 771ae15e 60473B/raw_leave 6ea83337 31184B/winsize 102ca153 59371B/epoll_create 89b8e980 58429B/epoll_ctl 90bc10e0 33657B/epoll_wait 55135959 60513B/epoll_close d186ef36 30888B;7名合源aligned912 uncovered1(仅raw_enter一条untagged,连续body细块记账不按7冒称)families15 declared498 named517 ref_edges8050 C70135B md5 c20238bd0cc8b5d90e0de8d2aba04ba3;实施45ff7de:core_batch_refs npm臂后加7臂(raw_enter n>=2经sa_cx_tm_raw_enter,raw_leave n>=1经sa_cx_tm_raw_leave,winsize n>=2经sa_cx_tm_winsize,epoll_create n>=2经sa_cx_tm_epoll_create,epoll_ctl n>=5经sa_cx_tm_epoll_ctl,epoll_wait n>=5经sa_cx_tm_epoll_wait,epoll_close n>=1经sa_cx_tm_epoll_close,单helper无prelude无status,guard镜像emit_core,provider override分支先行登记臂只作用默认模式),lib/emit_c.ml +25行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned913 families16 declared499 named518 unnamed395 ref_edges8055/8054/8055/8055/8058/8058/8054 C md5逐名同基线;合源aligned919 uncovered0 families22 declared505 named524 unnamed395 ref_edges8089 C md5同基线c20238bd 70135B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_term全族7名至此全登记,登记臂473->480,无臂残余737名;pin a01a1b0 blocklist171 7名(term7_family_covers/term7_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2136-2142跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1114/0/0;suite分段2903非full基线2896加7全过2903/0/0(A450+450+450+1114,B426/0,尾13/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 78a93a90 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段170);语料478四模式1452份md5对段170 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段170,b035b476ae thr_sig interp30s仍timeout C rc8;结论:7名登记臂闭合sa_term全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log209->210末条stream171-term7-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream171-evidence-20261231.jsonl 9行;残差:core无臂737名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream171-term7-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_chan_*全族8名登记臂段(muse relay108753派单下一段自取未覆盖面,watch本轮认领段172夜间静默未发认领;流式仍shadow不切默认,held/SAB/47类型差不碰):DESIGN-ruili-c-stream172-chan-arms-20261231.md 69dae43(盘点core_externs1217名core_batch_refs登记臂480名无臂737名含process_ext通用臂15名,选sa_chan全族8名+红探针+字节不变证明);基线f5877e7 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,make/send/recv/len/cap/select aligned421 families14 declared229 named273 unnamed148 ref_edges2448,destroy/close aligned413 families12 declared226 named270 unnamed143 ref_edges2440,C md5 make 340b1925 45251B/send 0f18a255 21485B/recv 8a727bf0 45304B/len 7e4d1433 44268B/cap b6413926 44283B/destroy d1e363f2 17287B/close d592a7aa 17583B/select 2f400975 47665B;8名合源aligned421 uncovered1(仅make一条untagged,连续body细块记账不按8冒称)families14 declared229 named273 ref_edges2448 C55319B md5 acd0d60c636d1934852dde855f78fa08;实施1f928b9:core_batch_refs sa_term臂后加8臂(make/send/len/cap n>=2,recv n>=3,destroy/close n>=1,select n>=8,经sa_cx_tk_chan_make/send/recv/len/cap/destroy/close/select,单helper无prelude无status,guard镜像emit_core,8名不在provider override名单),lib/emit_c.ml +26行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned422/422/422/422/422/414/414/422 families15/15/15/15/15/13/13/15 declared230/230/230/230/230/227/227/230 named274/274/274/274/274/271/271/274 ref_edges2453/2453/2454/2453/2453/2444/2444/2459 C md5逐名同基线;合源aligned429 uncovered0 families22 declared237 named281 unnamed148 ref_edges2493 C md5同基线acd0d60c 55319B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_chan全族8名至此全登记,登记臂480->488,无臂残余729名;pin 720e0d3 blocklist172 7名(chan8_family_covers/chan8_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,A4含7名全ok),红验先行:新pin对基线emit_c范围2143-2149跑3过4红(4个pin检FAIL,3个不变式检ok)实现后绿范围7/0 A4 1121/0/0;suite分段2910检非full基线2903加7,2909过1红0跳(A450+449+450+1121,B426/0,尾13/0;唯一红emit_c core_http_client在a2复跑同红,基线emit_c范围533-533复现0/1环境loopback非本段回归;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 7937f1fa b c6cf2b7d tail e8e34230,a1/a3/b/tail同段171);语料478四模式1452份md5对段171 corpus-after diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段171逐字同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段171,b035b476ae thr_sig interp30s仍timeout C rc8;结论:8名登记臂闭合sa_chan全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log210->211末条stream172-chan8-arms ruling108753 type改 entry_id-,layers不变;证据known-fork-registry-stream172-evidence-20261231.jsonl 9行;残差:core无臂729名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 108753,
  "segment": "stream172-chan8-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_idmap_*全族10名登记臂段(用户2026-12-31 18:30主会话放行段173执行,后续小族合并每段约10名一批;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream173-idmap-arms-20261231.md 33fb475(盘点core_externs1217名core_batch_refs登记臂488名无臂729名含process_ext通用臂15名,选sa_idmap全族10名+红探针+字节不变证明);基线96728b8 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,new/get/get_u64/has/len aligned342 families15 declared248 named264 unnamed78 ref_edges1353,free/set/set_u64/remove/clear aligned334 families13 declared245 named261 unnamed73 ref_edges1345,C md5 new 347e1dfd 39527B/free 2218c7a6 11347B/set fc8bf58e 31321B/set_u64 d040c3e9 31521B/get 2ac52b81 40487B/get_u64 90f674c5 39939B/has 6269449d 39921B/remove af8fad10 11907B/len 1b9848ae 39694B/clear a7ce8839 11551B;10名合源aligned342 uncovered1(仅new一条untagged,连续body细块记账不按10冒称)families15 declared248 named264 ref_edges1353 C49806B md5 8d9d3647b48c79a230489e30a9b8ec84;实施36cef23:core_batch_refs sa_chan臂后加10臂(new/free/clear n>=1,set n>=4,set_u64/get_u64/has n>=3,get n>=5,remove/len n>=2,经sa_cx_st_idmap_new/free/set/set_u64/get/get_u64/has/remove/len/clear,单helper无prelude无status,guard镜像emit_core,10名不在provider override名单),lib/emit_c.ml +30行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned343/335/335/335/343/343/343/335/343/335 families16/14/14/14/16/16/16/14/16/14 declared249/246/246/246/249/249/249/246/249/246 named265/262/262/262/265/265/265/262/265/262 ref_edges1357/1349/1352/1351/1361/1359/1359/1350/1358/1349 C md5逐名同基线;合源aligned352 uncovered0 families25 declared258 named274 unnamed78 ref_edges1408 C md5同基线8d9d3647 49806B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_idmap全族10名至此全登记,登记臂488->498,无臂残余719名;pin 37acce7 blocklist173 7名(idmap10_family_covers/idmap10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2150-2156跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2917检非full基线2910加7,2916过1红0跳(A450+450+450+1127,B426/0,尾13/0;唯一红pt1 write len bit63在a4,pty形interp/c/asm rc42 stdout不符,单跑范围1385-1385复跑1/0过,flaky非本段回归;emit_c core_http_client本轮a2过;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 0df65ba7 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段172,a2同段171);语料478四模式1452份md5对段172 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段172逐字同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段172,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合sa_idmap全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log211->212末条stream173-idmap10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream173-evidence-20261231.jsonl 9行;残差:core无臂719名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream173-idmap10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_growvec_*全族9名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段174;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream174-growvec-arms-20261231.md 129930e(盘点core_externs1217名core_batch_refs登记臂498名无臂719名含process_ext通用臂15名,选sa_growvec全族9名+红探针+字节不变证明);基线4c3c61a tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,len/reserved/capacity/is_empty/data_ptr/push/extend_from_slice aligned342 families15 declared248 named264 unnamed78 ref_edges1353,new/free aligned334 families13 declared245 named261 unnamed73 ref_edges1345,C md5 new 73d0549b 13624B/len ba92b3b0 13907B/reserved 39dbcbb7 13937B/capacity c8e64585 13937B/is_empty d27652e6 13941B/data_ptr 31960356 23733B/push 7c03a02e 15281B/extend_from_slice f644d8ea 15549B/free e0a8b430 19993B;9名合源aligned342 uncovered1(仅new一条untagged,连续body细块记账不按9冒称)families15 declared248 named264 ref_edges1353 C33643B md5 8dc02bff6eb15bc84d01f66cf7036cf1;实施fe808f6:core_batch_refs sa_idmap臂后加9臂(new n>=2,len/reserved/capacity/is_empty/data_ptr/free n>=1,push/extend_from_slice n>=3,经sa_cx_st_gv_new/len/reserved/capacity/is_empty/data_ptr/push/extend/free,单helper无prelude无status,guard镜像emit_core,9名不在provider override名单),lib/emit_c.ml +28行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned335/343/343/343/343/343/343/343/335 families14/16/16/16/16/16/16/16/14 declared246/249/249/249/249/249/249/249/246 named262/265/265/265/265/265/265/265/262 ref_edges1350/1357/1357/1357/1357/1357/1359/1359/1349 C md5逐名同基线;合源aligned351 uncovered0 families24 declared257 named273 unnamed78 ref_edges1394 C md5同基线8dc02bff 33643B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_growvec全族9名至此全登记,登记臂498->507,无臂残余710名;pin 48c60f0 blocklist174 7名(growvec9_family_covers/growvec9_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2157-2163跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2924检非full基线2917加7,2924过0红0跳(A450+450+450+1135,B426/0,尾13/0;emit_c core_http_client本轮a2过;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 aaca5d09 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段173);语料478四模式1452份md5对段173 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段173逐字同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段173,b035b476ae thr_sig interp30s仍timeout C rc8;结论:9名登记臂闭合sa_growvec全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log212->213末条stream174-growvec9-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream174-evidence-20261231.jsonl 9行;残差:core无臂710名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream174-growvec9-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_str_*全族10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段175,与sa_string_*20名另族分开不混;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream175-str-arms-20261231.md 3f0fc87(盘点core_externs1217名core_batch_refs登记臂507名无臂710名含process_ext通用臂15名,选sa_str全族10名+红探针+字节不变证明);基线c636758 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,10名同形aligned334 families13 declared245 named261 unnamed73 ref_edges1345,C md5 is_ascii 6cf80aef 29940B/eq_ignore_ascii_case c75b151b 30449B/utf8_char_count 49408aab 31126B/utf8_validate 765fd925 31093B/utf8_char_at 35aa7ed4 39475B/utf8_char_at_byte f28c2787 39650B/utf8_lossy_next bbf8257a 40050B/utf8_char_range_at 0b79e625 39728B/trim_ascii_start_index f0e6c894 30139B/trim_ascii_end_len 863c3f39 30132B;10名合源aligned334 uncovered1(仅is_ascii一条untagged,连续body细块记账不按10冒称)families13 declared245 named261 ref_edges1345 C48475B md5 032591299866b5467a209ad42b19c8d1;实施8620205:core_batch_refs sa_growvec臂后加10臂(is_ascii/utf8_char_count/utf8_validate/trim_ascii_start_index/trim_ascii_end_len n>=2,eq_ignore_ascii_case/utf8_char_at n>=4,utf8_char_at_byte/utf8_lossy_next/utf8_char_range_at n>=5,经sa_cx_st_is_ascii/eq_fold/utf8_count/utf8_validate/utf8_char_at/utf8_char_at_byte/utf8_lossy_next/utf8_char_range_at/trim_start/trim_end,单helper无prelude无status,guard镜像emit_core,10名不在provider override名单),lib/emit_c.ml +32行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned335全 families14 declared246 named262 unnamed73 ref_edges1350/1352/1350/1350/1352/1353/1353/1353/1350/1350 C md5逐名同基线;合源aligned344 uncovered0 families23 declared255 named271 unnamed73 ref_edges1408 C md5同基线03259129 48475B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_str全族10名至此全登记,登记臂507->517,无臂残余700名;pin 5d9f31b blocklist175 7名(str10_family_covers/str10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2164-2170跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2931检非full基线2924加7,2931过0红0跳(A450+450+450+1142,B426/0,尾13/0;emit_c core_http_client本轮a2过;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 c810913d b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段174);语料478四模式1452份md5对段174 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段174逐字同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段174,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合sa_str全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log213->214末条stream175-str10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream175-evidence-20261231.jsonl 9行;残差:core无臂700名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream175-str10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_thread_*全族7名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段176;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream176-thread-arms-20261231.md 9f33e07(盘点core_externs1217名core_batch_refs登记臂517名无臂700名含process_ext通用臂,选sa_thread全族7名+红探针+字节不变证明);基线2663681 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,7名同形aligned413 families12 declared226 named270 unnamed143 ref_edges2440,C md5 local_supported 23b5e7f1 42051B/local_slot 3c279a9f 17143B/current_id 5bf5d281 17088B/yield_now c32c241c 16471B/as_pthread_t 7c175519 42617B/into_pthread_t 58a42518 42623B/raw_pthread_join f5ba6dbf 44899B;7名合源aligned413 uncovered1(仅local_supported一条untagged,连续body细块记账不按7冒称)families12 declared226 named270 ref_edges2440 C48761B md5 197cd2d76cffa055566e5cff6bb55f19;实施97b1175:core_batch_refs sa_str臂后加7臂(local_supported/local_slot n>=1,current_id/yield_now n>=0,as_pthread_t/into_pthread_t/raw_pthread_join n>=2,经sa_cx_tk_local_supported/local_slot/current_id/pthread_t/raw_join,yield_now常量0空helper,单helper无prelude无status,guard镜像emit_core,yield_now共臂不拆只登记,7名不在provider override名单),lib/emit_c.ml +29行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned414全 families13 declared227 named271 unnamed143 ref_edges2444/2444/2443/2442/2445/2445/2445 C md5逐名同基线;合源aligned420 uncovered0 families19 declared233 named277 unnamed143 ref_edges2468 C md5同基线197cd2d7 48761B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_thread全族7名至此全登记,登记臂517->524,无臂残余693名;pin 3a97e35 blocklist176 7名(thread7_family_covers/thread7_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2171-2177跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2938检非full基线2931加7,2937过1红0跳(A450+449+1红+450+1149,B426/0,尾13/0;唯一红emit_c core_http_client在a2,基线emit_c范围533-533复现同FAIL环境loopback非回归;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 e2d7bc6a b c6cf2b7d tail e8e34230,a1/a3/b/tail同段175);语料478四模式1452份md5对段175 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段175逐字同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段175,b035b476ae thr_sig interp30s仍timeout C rc8;结论:7名登记臂闭合sa_thread全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log214->215末条stream176-thread7-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream176-evidence-20261231.jsonl 9行;残差:core无臂693名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream176-thread7-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_pty_*全族10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段177,sa_pty_spawn_cwd/sa_pty_master_fd为provider名不在core不混入;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream177-pty-arms-20261231.md 3e7f053(盘点core_externs1217名core_batch_refs登记臂524名无臂693名含process_ext通用臂,选sa_pty全族10名+红探针+字节不变证明);基线c772d77 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,10名同形aligned912 families15 declared498 named517 unnamed395 ref_edges8050,C md5 spawn 9bdf4fb3 62230B/read d83ae147 59156B/write 42b98f20 58602B/poll 9ef0921b 58068B/resize 0591a184 32043B/winsize 368aa561 32078B/pid 1ea74063 57478B/kill d8198e18 31308B/try_wait 462ece4e 58237B/close 279728e4 30851B;10名合源aligned912 uncovered1(仅spawn一条untagged,连续body细块记账不按10冒称)families15 declared498 named517 ref_edges8050 C72672B md5 a15f5ea01518097c5da13474a4f85cd5;实施63e6a6b:core_batch_refs sa_thread臂后加10臂(spawn n>=7,read/write n>=4,poll/resize/winsize/try_wait n>=3,pid/kill n>=2,close n>=1,经sa_cx_pty_spawn/read/write/poll/resize/winsize/pid/kill/try_wait/close,单helper无prelude无status,guard镜像emit_core,10名不在provider override名单),lib/emit_c.ml +32行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned913全 families16 declared499 named518 unnamed395 ref_edges8060/8057/8057/8056/8056/8056/8055/8055/8056/8054 C md5逐名同基线;合源aligned922 uncovered0 families25 declared508 named527 unnamed395 ref_edges8112 C md5同基线a15f5ea0 72672B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_pty全族10名至此全登记,登记臂524->534,无臂残余683名;pin 258b4fa blocklist177 7名(pty10_family_covers/pty10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2178-2184跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2945检非full基线2938加7,2945过0红0跳(A450+450+450+1156,B426/0,尾13/0;emit_c core_http_client本轮a2过,环境loopback flake段176基线复现红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 b00e165d b c6cf2b7d tail e8e34230,a1/a3/b/tail同段176,a2同段175);语料478四模式1452份md5对段176 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段176逐字同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段176,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合sa_pty全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log215->216末条stream177-pty10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream177-evidence-20261231.jsonl 9行;残差:core无臂683名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream177-pty10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_std_ws_*无臂8名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段178,ws_frame_parse及ws_client supported/connect/add_ca_file/recv/send_text/send_binary/ping/close已有臂不混入;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream178-ws-arms-20261231.md a3a5d66(盘点core_externs1217名core_batch_refs登记臂534名无臂683名含process_ext通用臂,选sa_std_ws无臂全8名+红探针+字节不变证明);基线56e6c3d tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,前四名aligned287 families11 declared195 named211 unnamed76 ref_edges1059,后四名aligned291 families13 declared202 named219 unnamed72 ref_edges1029,C md5 accept_key b65228cb 40641B/frame_build ba34ac98 38993B/frame_build_unmasked 22fb5eba 38942B/unmask 4ee398ce 28508B/client_status_json bddfec63 38982B/client_buffer_data e5a32ccc 21699B/client_buffer_len 484949b4 11370B/client_buffer_free 4618632b 18890B;8名合源aligned352 uncovered1(仅accept_key一条untagged,连续body细块记账不按8冒称)families14 declared254 named271 unnamed81 ref_edges1301 C59003B md5 1b6265d962f7e067b9b002238ee0dc16;实施fcbb652:core_batch_refs sa_pty臂后加8臂(accept_key n>=5,frame_build n>=8,frame_build_unmasked n>=7,unmask n>=3,client_status_json/buffer_data/buffer_len/buffer_free n>=1,经sa_cx_ws_accept_key/frame_build共用/unmask/probe_const/probe_data/probe_len/probe_free,单helper无prelude无status,guard镜像emit_core,8名不在provider override名单),lib/emit_c.ml +34行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0,前四aligned288 families12 declared196 named212 ref_edges1067/1070/1069/1065,后四aligned292 families14 declared203 named220 ref_edges1033全,C md5逐名同基线;合源aligned360 uncovered0 families22 declared262 named279 unnamed81 ref_edges1352 C md5同基线1b6265d9 59003B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_std_ws无臂8名至此全登记,登记臂534->542,无臂残余675名;pin bd0cac1 blocklist178 7名(ws8_family_covers/ws8_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2185-2191跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2952检非full基线2945加7,2951过1红0跳(A450+449+1红+450+1163,B426/0,尾13/0;唯一红emit_c core_http_client在a2,基线emit_c范围533-533复现同FAIL环境loopback非回归,a2日志md5 c927b9bb同段176红a2;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 812b2933 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段177);语料478四模式1452份md5对段177 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段177逐字同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段177,b035b476ae thr_sig interp30s仍timeout C rc8;结论:8名登记臂闭合sa_std_ws无臂族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log216->217末条stream178-ws8-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream178-evidence-20261231.jsonl 9行;残差:core无臂675名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream178-ws8-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_std_fd_*全7名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段179,裸名fd_close/fd_open/fd_read与sa_std_pidfd_*6名不混入;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream179-fd-arms-20261231.md 01a3dc0(盘点core_externs1217名core_batch_refs登记臂542名无臂675名含process_ext通用臂,选sa_std_fd全7名+红探针+字节不变证明);基线cc25eb9 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,7名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 as_raw 32c7bc5b 55596B/close_raw e768ce1c 26617B/dup 4140b41d 56267B/dup_raw 22d570ce 56854B/from_raw cbe39e3e 56743B/into_raw f01460c2 56273B/is_terminal 345ecbc6 54752B;7名合源aligned769 uncovered1(仅as_raw一条untagged,连续body细块记账不按7冒称)families13 declared434 named453 ref_edges6935 C63862B md5 afe4185dc4e06a884747caa092fd5acf;实施5b1e4e9:core_batch_refs sa_std_ws臂后加7臂(as_raw/close_raw/dup/dup_raw/from_raw/into_raw/is_terminal guard n>=2/1/2/2/2/2/2,经sa_cx_fd_as_raw/close_raw/dup/dup_raw/from_raw/into_raw/is_terminal,单helper无prelude无status,guard镜像emit_core,dup_raw/is_terminal在provider override名单provider模式override分支优先登记臂只作用默认记账),lib/emit_c.ml +29行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned770全 families14 declared435 named454 ref_edges6940(close_raw6939),C md5逐名同基线;合源aligned776 uncovered0 families20 declared441 named460 unnamed316 ref_edges6969 C md5同基线afe4185d 63862B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_std_fd全7名至此全登记,登记臂542->549,无臂残余668名;pin 78505be blocklist179 7名(fd7_family_covers/fd7_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2192-2198跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2959检非full基线2952加7,2959过0红0跳(A450+450+450+1170,B426/0,尾13/0;emit_c core_http_client本轮a2过,环境loopback flake段178基线复现红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 1f8452fb b c6cf2b7d tail e8e34230,a1/a3/b/tail同段178,a2同段177绿);语料478四模式1452份md5对段178 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段178逐字同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段178,b035b476ae thr_sig interp30s仍timeout C rc8;结论:7名登记臂闭合sa_std_fd全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log217->218末条stream179-fd7-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream179-evidence-20261231.jsonl 9行;残差:core无臂668名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待主会话核推",
  "ruling_relay": 0,
  "segment": "stream179-fd7-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_std_pidfd_*全6名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段180,sa_std_process_*pidfd*5名不混入;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream180-pidfd-arms-20261231.md e507f8c(盘点core_externs1217名core_batch_refs登记臂549名无臂668名含process_ext通用臂,选sa_std_pidfd全6名+红探针+字节不变证明);基线bc60d6b tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,6名同形aligned843 families14 declared458 named477 unnamed366 ref_edges7120,C md5 kill 87dcaa75 30822B/send_signal f9c302e3 30930B/wait c5d76c6e 57075B/wait_raw 72240cf2 57087B/try_wait 6d43cf62 57320B/try_wait_raw 557674ca 57332B;6名合源aligned843 uncovered1(仅kill一条untagged,连续body细块记账不按6冒称)families14 declared458 named477 ref_edges7120 C61711B md5 18d50d94e558b5d9d871a79013a42c60;实施5eb32c0:core_batch_refs sa_std_fd臂后加6臂(kill/send_signal/wait/wait_raw/try_wait/try_wait_raw guard n>=1/2/2/2/3/3,经sa_cx_proc_signal/sa_cx_proc_wait/sa_cx_proc_try_wait_arm,单helper无prelude无status,guard镜像emit_core,6名不在provider/override名单),lib/emit_c.ml +25行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned844全 families15 declared459 named478 ref_edges7124/7125/7125/7125/7126/7126,C md5逐名同基线;合源aligned849 uncovered0 families20 declared464 named483 unnamed366 ref_edges7151 C md5同基线18d50d94 61711B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;sa_std_pidfd全6名至此全登记,登记臂549->555,无臂残余662名;pin 3a63588 blocklist180 7名(pidfd6_family_covers/pidfd6_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2199-2205跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2966检非full基线2959加7,2966过0红0跳(A450+450+450+1177,B426/0,尾13/0;emit_c core_http_client本轮a2过,环境loopback flake段178基线复现红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 d1cc263f b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段179);语料478四模式1452份md5对段179 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段179逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段179,b035b476ae thr_sig interp30s仍timeout C rc8;结论:6名登记臂闭合sa_std_pidfd全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log218->219末条stream180-pidfd6-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream180-evidence-20261231.jsonl 9行;残差:core无臂662名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 0,
  "segment": "stream180-pidfd6-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_coop/deno/js/math四小族合并12名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段181合并SPEC181-184,coop_finish共臂task/thread3名不混入;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream181-coop-deno-js-math-arms-20261231.md 0e5fcdc(盘点core_externs1217名core_batch_refs登记臂555名无臂662名含process_ext通用臂,选四小族全12名+红探针+字节不变证明);基线a1d3b1a tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,coop3同形aligned413 families12 declared226 named270 unnamed143 ref_edges2440,deno/js/math_random7同形aligned256 families12 declared168 named184 unnamed72 ref_edges921,hypot/log2同形aligned227 families10 declared143 named159 unnamed68 ref_edges787,C md5 coop_finish 83cff053 16456B/take_result e7650199 42020B/run_main c1f54cc7 16791B/deno_btoa d01a94c1 30774B/deno_atob 450d54bb 31016B/deno_random_uuid b7bf8df8 29195B/js_make_callback cf9e7398 9979B/js_callback_poll 7cca4668 36639B/js_value_release 8ccb9f45 9890B/math_hypot 8d4e5851 8933B/math_log2 f79fc95c 8793B/math_random f3da5891 9778B;12名合源aligned442 uncovered1(仅coop_finish一条untagged,连续body细块记账不按12冒称)families13 declared249 named293 ref_edges2569 C54689B md5 c1a84285f45d4d025f7c4eaf2db481fd;实施16c3513:core_batch_refs sa_std_pidfd臂后加12臂(coop finish/take_result/run_main guard n>=0/1/2,deno btoa/atob/random_uuid n>=2/2/0,js make_callback/callback_poll/value_release n>=1/3/1,math hypot/log2/random n>=2/1/0;finish空引用臂Some([],false),hypot/log2 Some([sa_f64],false)规格原拟空臂实测删sa_f64定义-86B生成C仍调用sa_f64损坏故修正登记sa_f64引用,其余9名单helper无status,guard镜像emit_core,12名不在provider/override名单),lib/emit_c.ml +39行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 coop3 aligned414 families13 declared227 named271 ref_edges2442/2444/2445,deno/js/math_random7 aligned257 families13 declared169 named185 ref_edges926/926/924/925/927/925/924,hypot/log2 aligned228 families11 declared144 named160 ref_edges792/791,C md5逐名同基线;合源aligned454 uncovered0 families25 declared261 named305 unnamed149 ref_edges2619 C md5同基线c1a84285 54689B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;四小族全12名至此全登记,登记臂555->567,无臂残余650名;pin 7d76c2d blocklist181 7名(merged12_family_covers/merged12_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2206-2212跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2973检非full基线2966加7,2973过0红0跳(A450+450+450+1184,B426/0,尾13/0;emit_c core_http_client本轮a2过,环境loopback flake段178基线复现红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 df5ee12c b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段180);语料478四模式1452份md5对段180 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段180逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段180,b035b476ae thr_sig interp30s仍timeout C rc8;结论:12名登记臂闭合四小族全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log219->220合并段只进一位末条stream181-merged12-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream181-evidence-20261231.jsonl 9行;残差:core无臂650名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 0,
  "segment": "stream181-merged12-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_num/assert/b64dec/base64url/crypto五小族合并11名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段182合并SPEC185-189;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream182-num-assert-b64dec-base64url-crypto-arms-20270101.md d552024(盘点core_externs1217名core_batch_refs登记臂567名无臂650名含process_ext通用臂,选五小族全11名+红探针+字节不变证明);基线8a8ad52 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,num3同形aligned334 families13 declared245 named261 unnamed73 ref_edges1345,assert2同形aligned256 families12 declared168 named184 unnamed72 ref_edges921,b64dec/base64url4同形aligned287 families11 declared195 named211 unnamed76 ref_edges1059,crypto2同形aligned343 families14 declared256 named272 unnamed71 ref_edges1313,C md5 num_add b173abf0 13170B/num_sub b5661752 13170B/num_mul 69bab88c 13170B/assert_eq 6c12189f 11486B/assert_eq_at e26eccba 11495B/b64dec e43577bc 36897B/b64dec_simd 20e1171c 36912B/base64url_encode 2b8a2b95 40568B/base64url_decode 815fd16e 40862B/crypto_random d1d5b80e 30091B/crypto_timing b1b79c74 37109B;11名合源aligned538 uncovered1(仅num_add_checked一条untagged,连续body细块记账不按11冒称)families18 declared431 named447 ref_edges2267 C55428B md5 e391f90ae48b837452b029d73e0205ed;实施162c438:core_batch_refs sa_math臂后加11臂(num add/sub/mul guard n>=2经sa_cx_st_num_checked,assert eq/eq_at n>=3经sa_cx_js_assert_eq,b64dec/simd n>=3经sa_cx_b64dec,base64url encode/decode n>=5经sa_cx_base64url_encode/decode,crypto random n>=2经sa_cx_cr_random/timing n>=5经sa_cx_cr_timing_equal;全11名单helper无空引用臂无status,guard镜像emit_core,11名不在provider/override名单),lib/emit_c.ml +31行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 num3 aligned335 families14 declared246 named262 ref_edges1350,assert2 aligned257 families13 declared169 named185 ref_edges927,b64dec/base64url4 aligned288 families12 declared196 named212 ref_edges1065/1065/1067/1067,crypto2 aligned344 families15 declared257 named273 ref_edges1318/1321,C md5逐名同基线;合源aligned549 uncovered0 families29 declared442 named458 unnamed91 ref_edges2335 C md5同基线e391f90a 55428B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;五小族全11名至此全登记,登记臂567->578,无臂残余639名;pin 1f26cca blocklist182 7名(merged11_family_covers/merged11_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2213-2219跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2980检非full基线2973加7(A450+450+450+1191,B426/0,尾13/0;a2首跑449/1红emit_c core_pty,单检538重跑ok环境flake,core_http_client本轮a2过;日志md5 a1 9d453a81 a2 60423ba5 a3 234c347d a4 1f841e84 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段181);语料478四模式1452份md5对段181 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段181逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同,29755ec96b本轮全扫直接match)有效口径match348/timeout7同段181,b035b476ae thr_sig interp30s仍timeout C rc8;结论:11名登记臂闭合五小族全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log220->221合并段只进一位末条stream182-merged11-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream182-evidence-20270101.jsonl 9行;残差:core无臂639名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 0,
  "segment": "stream182-merged11-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "sa_hexdec/mfind/test/buf/esc/hkdf/host七小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段183合并SPEC190-196;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream183-hexdec-mfind-test-buf-esc-hkdf-host-arms-20270101.md b862117(盘点core_externs1217名core_batch_refs登记臂578名无臂639名含process_ext通用臂,选七小族全10名+红探针+字节不变证明);基线670951e tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名列表,hexdec/simd/mfind两名/esc5名同形aligned287 families11 declared195 named211 unnamed76 ref_edges1059,test两名同形aligned256 families12 declared168 named184 unnamed72 ref_edges921,buf/hkdf同形aligned343 families14 declared256 named272 unnamed71 ref_edges1313,host_is_bun aligned292 families12 declared191 named207 unnamed85 ref_edges1093,C md5 hexdec cb56b22c 36509B/hexdec_simd ebcfabf4 36524B/mfind_u8 9a065f5e 28878B/mfind_u32 4eff465a 28637B/test_debug 0ebb38be 11146B/test_fallible 7cf67595 9143B/buf_length 4b17d5ad 10069B/esc_html def12499 36884B/hkdf 4db2f2ab 53307B/host_is_bun 7cebc662 11137B;10名合源aligned496 uncovered1(仅sa_hexdec一条untagged,连续body细块记账不按10冒称)families17 declared377 named393 unnamed103 ref_edges2015 C66712B md5 b80528ea01c0b33c44732ddc0865c293;实施d779446:core_batch_refs sa_crypto臂后加10臂(hexdec/simd guard n>=3经sa_cx_hexdec,mfind_u8 n>=4经sa_cx_mfind_u8/mfind_u32 n>=3经sa_cx_mfind_u32,test_debug n>=3经sa_cx_js_test_debug,test_fallible n>=1空引用臂体p0,buf_length n>=1经sa_cx_cr_buf_length,esc_html n>=3经sa_cx_esc_html,hkdf n>=8经sa_cx_cr_hkdf,host_is_bun n>=0空引用臂常数0体无helper引用特别核;8名单helper2名空引用无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +32行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 hexdec/simd/esc aligned288 families12 declared196 named212 ref_edges1065,mfind_u8 ref_edges1066/mfind_u32 1065,test_debug aligned257 families13 declared169 named185 ref_edges927/test_fallible ref_edges924,buf aligned344 families15 declared257 named273 ref_edges1317/hkdf ref_edges1324,host aligned293 families13 declared192 named208 ref_edges1095,C md5逐名同基线;合源aligned506 uncovered0 families27 declared387 named403 unnamed103 ref_edges2072 C md5同基线b80528ea 66712B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;七小族全10名至此全登记,登记臂578->588,无臂残余629名;pin 31de224 blocklist183 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2220-2226跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2987检非full基线2980加7(A450+450+450+1198,B426/0,尾13/0;a1/a2首跑绿core_pty/core_http_client在a2过无flake,外层包装超时截断a3故a3/a4单独续跑绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 fa1e5461 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段182);语料478四模式1452份md5对段182 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段182逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段182,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合七小族全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log221->222合并段只进一位末条stream183-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream183-evidence-20270101.jsonl 9行;残差:core无臂629名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 0,
  "segment": "stream183-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "http3/last/md5/parse/pbkdf2/pem/sha/ui十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段184合并SPEC197-206;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream184-http3-last-md5-parse-pbkdf2-pem-sha-ui-arms-20270101.md 3a8786e(盘点core_externs1217名core_batch_refs登记臂588名无臂629名含process_ext通用臂,选十小族全10名+红探针+字节不变证明);基线f4e864f tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,http3 aligned291 families13 declared202 named219 unnamed72 ref_edges1029,last_error aligned300 families11 declared160 named176 unnamed124 ref_edges926,md5/pbkdf2/pem/sha1/sha384/sha512六名同形aligned343 families14 declared256 named272 unnamed71 ref_edges1313,parse_float aligned287 families11 declared195 named211 unnamed76 ref_edges1059,ui_username aligned292 families12 declared191 named207 unnamed85 ref_edges1093,C md5 http3 37aae611 39008B/last_error 6925094a 11798B/md5 e3210094 50173B/parse_float 7cd952ca 29929B/pbkdf2 d3fb1efa 53268B/pem b2c02b96 41553B/sha1 4aaaa328 50176B/sha384 b2619125 50182B/sha512 2e85b01e 50182B/ui_username dcded30f 39016B;10名合源aligned607 uncovered1(仅sa_std_http3_constants_json一条untagged,连续body细块记账不按10冒称)families20 declared430 named447 unnamed160 ref_edges2267 C76030B md5 395331a60d72a9b2579e633e8b8c5029;实施dc62a28:core_batch_refs sa_host_is_bun臂后加10臂(http3 n>=1经sa_cx_probe_const,last_error n>=0经变量sa_cx_std_last_error无调用,md5/sha1/sha384/sha512 n>=3经sa_cx_cr_hash,parse_float n>=2经sa_cx_parse_float,pbkdf2 n>=7经sa_cx_cr_pbkdf2,pem n>=7经sa_cx_cr_pem_decode,ui_username n>=4经sa_cx_ui_username;10名单helper无空引用无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +32行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 http3 aligned292 families14 declared203 named220 ref_edges1033,last_error aligned301 families12 declared161 named177 ref_edges929,md5/sha三名 aligned344 families15 declared257 named273 ref_edges1319,parse_float aligned288 families12 declared196 named212 ref_edges1064,pbkdf2/pem ref_edges1323,ui_username aligned293 families13 declared192 named208 ref_edges1100,C md5逐名同基线;合源aligned617 uncovered0 families30 declared440 named457 unnamed160 ref_edges2330 C md5同基线395331a6 76030B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;十小族全10名至此全登记,登记臂588->598,无臂残余619名;pin e620ecf blocklist184 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2227-2233跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段2994检非full基线2987加7(A450+450+450+1205,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 d6276c3f b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段183);语料478四模式1452份md5对段183 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段183逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段183,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合十小族全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log222->223合并段只进一位末条stream184-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream184-evidence-20270101.jsonl 9行;残差:core无臂619名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c,不推送不发relay不改水位/memory待watch核推",
  "ruling_relay": 0,
  "segment": "stream184-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "url/os/pthread/ee/fd十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段185合并SPEC207-216;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂不碰):DESIGN-ruili-c-stream185-url-os-pthread-ee-fd-arms-20270101.md 7dbd411(盘点core_externs1217名core_batch_refs登记臂598名无臂619名含process_ext通用臂,选十小族全10名+红探针+字节不变证明);基线2941231 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,url_parse aligned287 families11 declared195 named211 unnamed76 ref_edges1059,os_user_info aligned292 families12 declared191 named207 unnamed85 ref_edges1093,pthread_spawn_detached aligned413 families12 declared226 named270 unnamed143 ref_edges2440,ee四名同形aligned256 families12 declared168 named184 unnamed72 ref_edges921,fd三名同形aligned226 families10 declared143 named159 unnamed67 ref_edges787,C md5 url_parse 8a3d2227 42187B/os_user_info fe01bcee 12607B/pthread 601c551d 18243B/ee_emit 1560062d 13612B/ee_max_listeners b86034ec 9061B/ee_new 546b6934 10037B/ee_on 121e7a6d 13098B/fd_close 199ba55d 8465B/fd_open 124ff957 8462B/fd_read a676f98b 8462B;10名合源aligned566 uncovered1(仅sa_std_url_parse一条untagged,连续body细块记账不按10冒称)families15 declared347 named391 unnamed175 ref_edges3142 C61244B md5 4a82d8c422f2f15d15301032cab9f586;实施17b4ca0:core_batch_refs ui_username臂后加10臂(url_parse n>=12经sa_cx_url_parse,os_user_info n>=0经sa_cx_os_user_info,pthread_spawn_detached n>=2经sa_cx_tk_pthread_detached,ee_emit n>=4经sa_cx_js_ee_emit+条件sa_f64引用(参3非F64/F32时,float_p3体;SPEC210臂漏此引用照规格实测C-86B sa_f64定义被丢体仍调用致C损坏段181 hypot/log2同形,偏差明示登记),ee_max_listeners n>=0空引用常数10体,ee_new n>=0经sa_cx_js_ee_new,ee_on n>=4经sa_cx_js_ee_on,fd_close/fd_open/fd_read n>=0空引用解释器常数0/3/3体;5名单helper+1名helper条件引用+4名空引用无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +44行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 url_parse aligned288 families12 declared196 named212 ref_edges1074,os_user_info aligned293 families13 declared192 named208 ref_edges1096,pthread aligned414 families13 declared227 named271 ref_edges2445,ee四名aligned257 families13 declared169 named185 ref_edges ee_emit929/ee_max_listeners923/ee_new924/ee_on928,fd三名aligned227 families11 declared144 named160 ref_edges789,C md5逐名同基线;合源aligned576 uncovered0 families25 declared357 named401 unnamed175 ref_edges3191 C md5同基线4a82d8c4 61244B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;十小族全10名至此全登记,登记臂598->608,无臂残余609名;pin eb2c800 blocklist185 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2234-2240跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3001检非full基线2994加7(A450+450+450+1212,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 167f786d b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段184);语料478四模式1452份md5对段184 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段184逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段184,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合十小族全族登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log223->224合并段只进一位末条stream185-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream185-evidence-20270101.jsonl 9行;残差:core无臂609名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream185-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "hash/cookie十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段186,SPEC207-216已在段185用尽自盘点定族承fd_read之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream186-hash-cookie-arms-20270101.md 1b4ea52(盘点core_externs1217名core_batch_refs登记臂608名无臂609名含process_ext通用臂,选hash三名+cookie七名+红探针+字节不变证明);基线15ff0a6 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,hash三名同形aligned343 families14 declared256 named272 unnamed71 ref_edges1313,cookie七名同形aligned330 families12 declared239 named255 unnamed75 ref_edges1297,C md5 hash_digest ab442e4a 10921B/hash_new 23a2c60f 10758B/hash_update 42dc654f 13598B/clear_expiry 3e31446d 11230B/domain dd4d5c6a 50240B/domain_match e7df4b10 40439B/expires 7d5f3f8a 37967B/flags 1280f54d 37919B/free e277e00f 10859B/header_pair_at 3fb99942 34811B;10名合源aligned445 uncovered1(仅hash_digest一条untagged,连续body细块记账不按10冒称)families15 declared350 named366 unnamed79 ref_edges1818 C66207B md5 418b2cadcd5a83ddf25eb00c697ce50d;实施7971e9c:core_batch_refs fd_read臂后加10臂(hash_digest n>=1经sa_cx_cr_hash_digest,hash_new n>=0经sa_cx_cr_hash_new,hash_update n>=3经sa_cx_cr_hash_update,sa_cookie_clear_expiry n>=1经sa_cx_cookie_set_expiry,sa_cookie_domain n>=3经sa_cx_cookie_read_string,sa_cookie_domain_match n>=5经sa_cx_cookie_match,sa_cookie_expires n>=2经sa_cx_cookie_read_expiry,sa_cookie_flags n>=4经sa_cx_cookie_flags,sa_cookie_free n>=1经sa_cx_cookie_free,sa_cookie_header_pair_at n>=3经sa_cx_cookie_header_pair_at;10名单helper无空引用无条件引用(u64_p/ptr_p/int_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +35行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 hash三名aligned344 families15 declared257 named273 ref_edges digest1317/new1316/update1319,cookie七名aligned331 families13 declared240 named256 ref_edges clear_expiry1301/domain1303/domain_match1305/expires1302/flags1304/free1301/header_pair_at1303,C md5逐名同基线;合源aligned455 uncovered0 families25 declared360 named376 unnamed79 ref_edges1871 C md5同基线418b2cad 66207B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂608->618,无臂残余599名;pin bb0b334 blocklist186 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2241-2247跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3008检非full基线3001加7(A450+450+450+1219,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过,A段580s包装超时于a3后a3/a4单独续跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 8e8906fb b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段185);语料478四模式1452份md5对段185 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段185逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段185,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合hash/cookie十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log224->225合并段只进一位末条stream186-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream186-evidence-20270101.jsonl 9行;残差:core无臂599名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream186-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "cookie十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段187,自盘点定族承sa_cookie_header_pair_at之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream187-cookie-arms-20270101.md 350de0a(盘点core_externs1217名core_batch_refs登记臂618名无臂599名含process_ext通用臂,选cookie十名+红探针+字节不变证明);基线da78a7f tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned330 families12 declared239 named255 unnamed75 ref_edges1297,C md5 header_pair_count 451132bb 41534B/is_expired 5eb440ba 37663B/is_host_only 521bf57d 37644B/jar_at f2001df6 13271B/jar_clear 29db3449 10851B/jar_count 2f49376b 37720B/jar_evict_expired e24bf9f1 38345B/jar_free 454e845c 10842B/jar_header a33dc354 58604B/jar_load 173a3df6 49935B;10名合源aligned330 uncovered1(仅sa_cookie_header_pair_count一条untagged,连续body细块记账不按10冒称)families12 declared239 named255 unnamed75 ref_edges1297 C80331B md5 ae8983e0c25ff389147bd4ec32625b66;实施3adb25d:core_batch_refs sa_cookie_header_pair_at臂后加10臂(sa_cookie_header_pair_count n>=3经sa_cx_cookie_header_pair_count,sa_cookie_is_expired n>=3经sa_cx_cookie_is_expired,sa_cookie_is_host_only n>=2经sa_cx_cookie_read_flag,sa_cookie_jar_at n>=2经sa_cx_cookie_jar_at,sa_cookie_jar_clear n>=1经sa_cx_cookie_jar_clear,sa_cookie_jar_count n>=2经sa_cx_cookie_jar_count,sa_cookie_jar_evict_expired n>=3经sa_cx_cookie_jar_evict_expired,sa_cookie_jar_free n>=1经sa_cx_cookie_jar_free,sa_cookie_jar_header n>=6经sa_cx_jar_header_at,sa_cookie_jar_load n>=4经sa_cx_cookie_jar_load;10名单helper无空引用无条件引用(u64_p/ptr_p/int_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +36行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned331 families13 declared240 named256 ref_edges header_pair_count1303/is_expired1303/is_host_only1302/jar_at1302/jar_clear1301/jar_count1302/jar_evict_expired1303/jar_free1301/jar_header1306/jar_load1304,C md5逐名同基线;合源aligned340 uncovered0 families22 declared249 named265 unnamed75 ref_edges1354 C md5同基线ae8983e0 80331B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂618->628,无臂残余589名,其后首名sa_cookie_jar_new;pin 6529e93 blocklist187 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2248-2254跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3015检非full基线3008加7(A450+450+450+1226,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 fb055df5 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段186);语料478四模式1452份md5对段186 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段186逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段186,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合cookie十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log225->226合并段只进一位末条stream187-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream187-evidence-20270101.jsonl 9行;残差:core无臂589名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream187-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "cookie十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段188,自盘点定族承sa_cookie_jar_load之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream188-cookie-arms-20270101.md 799215f(盘点core_externs1217名core_batch_refs登记臂628名无臂589名含process_ext通用臂,选cookie十名+红探针+字节不变证明);基线244fda3 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned330 families12 declared239 named255 unnamed75 ref_edges1297,C md5 jar_new c24ffc3d 11267B/jar_policy 8af308b5 37435B/jar_request_header a600760a 59029B/jar_save 75690653 13802B/jar_set_policy 88a5002a 11099B/jar_store 35261a24 60090B/jar_store_response b18bf953 60459B/last_error c940aa53 45210B/max_age c8081e16 37967B/name 68a06b1e 50234B;10名合源aligned330 uncovered1(仅sa_cookie_jar_new一条untagged,连续body细块记账不按10冒称)families12 declared239 named255 unnamed75 ref_edges1297 C87077B md5 4b24fcc6f3cea5affd44e8421a09bb4d;实施e631dca:core_batch_refs sa_cookie_jar_load臂后加10臂(sa_cookie_jar_new n>=0经sa_cx_cookie_jar_new,sa_cookie_jar_policy n>=2经sa_cx_cookie_jar_policy,sa_cookie_jar_request_header n>=5经sa_cx_cookie_jar_request_header,sa_cookie_jar_save n>=3经sa_cx_cookie_jar_save,sa_cookie_jar_set_policy n>=2经sa_cx_cookie_jar_set_policy,sa_cookie_jar_store n>=7经sa_cx_jar_store_at,sa_cookie_jar_store_response n>=5经sa_cx_cookie_jar_store_response,sa_cookie_last_error n>=2经sa_cx_cookie_last_error,sa_cookie_max_age n>=2经sa_cx_cookie_read_expiry,sa_cookie_name n>=3经sa_cx_cookie_read_string;10名单helper无空引用无条件引用(u64_p/ptr_p/int_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +40行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned331 families13 declared240 named256 ref_edges jar_new1300/jar_policy1302/jar_request_header1305/jar_save1303/jar_set_policy1302/jar_store1307/jar_store_response1305/last_error1302/max_age1302/name1303,C md5逐名同基线;合源aligned340 uncovered0 families22 declared249 named265 unnamed75 ref_edges1358 C md5同基线4b24fcc6 87077B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂628->638,无臂残余579名,其后首名sa_cookie_new;pin f37e060 blocklist188 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2255-2261跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3022检非full基线3015加7(A450+450+450+1233,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 5a6a503e b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段187);语料478四模式1452份md5对段187 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段187逐字同,corpus-after.jsonl逐字节同;478全扫match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d/9167d8f1f9 interp C rc0 stdout同)有效口径match348/timeout7同段187,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合cookie十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log226->227合并段只进一位末条stream188-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream188-evidence-20270101.jsonl 9行;残差:core无臂579名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream188-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "cookie十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段189,自盘点定族承sa_cookie_name之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream189-cookie-arms-20270101.md 76f535c(盘点core_externs1217名core_batch_refs登记臂638名无臂579名含process_ext通用臂,选cookie十名+红探针+字节不变证明);基线5ff77f6 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned330 families12 declared239 named255 unnamed75 ref_edges1297,C md5 new a0e828a7 33657B/parse_set_cookie 69032d43 43765B/path 42478c16 50234B/path_match b7da5218 40433B/same_site 1585b3bd 37635B/serialize 0035b4a6 50249B/serialize_pair 6b6ef9d5 50264B/set_domain 7b30aa8d 32145B/set_expires 5713888a 11314B/set_http_only c5f0861d 11231B;10名合源aligned330 uncovered1(仅sa_cookie_new一条untagged,连续body细块记账不按10冒称)families12 declared239 named255 unnamed75 ref_edges1297 C73552B md5 d80cad9ee766e4296d344b35a9968b0f;实施70f522a:core_batch_refs sa_cookie_name臂后加10臂(sa_cookie_new n>=4经sa_cx_cookie_new,sa_cookie_parse_set_cookie n>=2经sa_cx_cookie_parse_set_cookie,sa_cookie_path n>=3经sa_cx_cookie_read_string,sa_cookie_path_match n>=5经sa_cx_cookie_match,sa_cookie_same_site n>=2经sa_cx_cookie_read_flag,sa_cookie_serialize n>=3经sa_cx_cookie_read_string,sa_cookie_serialize_pair n>=3经sa_cx_cookie_read_string,sa_cookie_set_domain n>=3经sa_cx_cookie_set_domain,sa_cookie_set_expires n>=2经sa_cx_cookie_set_expiry,sa_cookie_set_http_only n>=2经sa_cx_cookie_set_flag;10名单helper无空引用无条件引用(u64_p/ptr_p/int_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +38行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned331 families13 declared240 named256 ref_edges new1304/parse1302/path1303/path_match1305/same_site1302/serialize1303/serialize_pair1303/set_domain1303/set_expires1302/set_http_only1302,C md5逐名同基线;合源aligned340 uncovered0 families22 declared249 named265 unnamed75 ref_edges1356 C md5同基线d80cad9e 73552B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂638->648,无臂残余569名,其后首名sa_cookie_set_max_age;pin 22dcdb0 blocklist189 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2262-2268跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3029检非full基线3022加7(A450+450+450+1240,B426/0,尾13/0,全绿无flake core_pty/core_http_client均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 d4f1ede7 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段188);语料478四模式1452份md5对段188 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段188逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段188,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合cookie十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log227->228合并段只进一位末条stream189-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream189-evidence-20270101.jsonl 9行;残差:core无臂569名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream189-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "cookie/fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段190,自盘点定族承sa_cookie_set_http_only之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream190-cookie-fs-arms-20270101.md f9368c3(盘点core_externs1217名core_batch_refs登记臂648名无臂569名含process_ext通用臂,选cookie6+fs4十名+红探针+字节不变证明);基线2ffdb5f tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,cookie6名同形aligned330 families12 declared239 named255 unnamed75 ref_edges1297,fs4名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 set_max_age 99486c2d 11314B/set_partitioned ee37e83f 11237B/set_path c70abc09 31225B/set_same_site 4e252794 11076B/set_secure 2047561b 11222B/value 2ec5a8af 50237B/fs_chown f1be2ee5 47099B/dir_buffer_data ff631bbd 38763B/dir_buffer_free 52a27068 34433B/dir_buffer_len 264f8db9 28172B;10名合源aligned873 uncovered1(仅sa_cookie_set_max_age一条untagged,连续body细块记账不按10冒称)families15 declared530 named549 unnamed324 ref_edges7445 C79528B md5 200ead41905001ad3c7f027afc9bd760;实施40dea11:core_batch_refs sa_cookie_set_http_only臂后加10臂(sa_cookie_set_max_age n>=2经sa_cx_cookie_set_expiry,sa_cookie_set_partitioned n>=2经sa_cx_cookie_set_flag,sa_cookie_set_path n>=3经sa_cx_cookie_set_path,sa_cookie_set_same_site n>=2经sa_cx_cookie_set_same_site,sa_cookie_set_secure n>=2经sa_cx_cookie_set_flag,sa_cookie_value n>=3经sa_cx_cookie_read_string,sa_fs_chown n>=6经sa_cx_fs_chown,sa_fs_dir_buffer_data n>=1经sa_cx_fs_buffer_data,sa_fs_dir_buffer_free n>=1经sa_cx_fs_i63+sa_fmt_free,sa_fs_dir_buffer_len n>=1经sa_cx_fs_i63+sa_fmt_len;8名单helper+2名双helper(dir_buffer_free/len body嵌sa_cx_fs_i63于sa_fmt_free/sa_fmt_len,仿段117 read_buffer形,与段189全单helper偏差逐名现读登记)无空引用无条件引用(u64_p/ptr_p/int_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +39行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 cookie6名aligned331 families13 declared240 named256 ref_edges set_max_age1302/set_partitioned1302/set_path1303/set_same_site1302/set_secure1302/value1303,fs4名aligned770 families14 declared435 named454 ref_edges chown6944/dir_buffer_data6939/dir_buffer_free6940/dir_buffer_len6940,C md5逐名同基线;合源aligned883 uncovered0 families25 declared540 named559 unnamed324 ref_edges7500 C md5同基线200ead41 79528B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂648->658,无臂残余559名,其后首名sa_fs_dir_entries_bulk;pin 01556e7 blocklist190 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2269-2275跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3036检非full基线3029加7(A450+450+450+1247,B426/0,尾13/0;3035过1红emit_c core_http_client loopback环境红:impl单跑范围533复现FAIL且基线emit_c同范围同FAIL,基线复现判环境性,core_pty过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 7f31c99b b c6cf2b7d tail e8e34230,a1/a3/b/tail同段189);语料478四模式1452份md5对段189 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段189逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段189,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合cookie/fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log228->229合并段只进一位末条stream190-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream190-evidence-20270101.jsonl 9行;残差:core无臂559名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream190-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段191,自盘点定族承sa_fs_dir_buffer_len之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream191-fs-arms-20270101.md 86bfe06(盘点core_externs1217名core_batch_refs登记臂658名无臂559名含process_ext通用臂,选fs十名+红探针+字节不变证明);基线810e430 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 dir_entries_bulk faad2b6c 39265B/dir_entries_entry adddc9fb 62860B/dir_entries_free 4f6d4d0c 27183B/dir_entries_len db6b1fee 26969B/dir_entry_file_name_len ec95d4d0 27242B/dir_entry_file_name_ptr 78e811b0 38204B/dir_entry_free f5197907 27177B/dir_entry_ino 52c30c74 27212B/dir_entry_kind 811eb340 27215B/dir_entry_name_len 7e869e23 27227B;10名合源aligned769 uncovered1(仅sa_fs_dir_entries_bulk一条untagged,连续body细块记账不按10冒称)families13 declared434 named453 unnamed316 ref_edges6935 C68338B md5 0c13daa798858920c02bf100441e5adc;实施c85de15:core_batch_refs sa_fs_dir_buffer_len臂后加10臂(sa_fs_dir_entries_bulk n>=3经sa_cx_fs_dir_bulk,sa_fs_dir_entries_entry n>=5经sa_cx_fs_dir_entries_entry,sa_fs_dir_entries_free n>=1经sa_cx_fs_dir_free,sa_fs_dir_entries_len n>=1经sa_cx_fs_dir_entries_len,sa_fs_dir_entry_file_name_len n>=1经sa_cx_fs_dir_entry_field,sa_fs_dir_entry_file_name_ptr n>=1经sa_cx_fs_dir_entry_name_ptr,sa_fs_dir_entry_free n>=1经sa_cx_fs_dir_free,sa_fs_dir_entry_ino n>=1经sa_cx_fs_dir_entry_field,sa_fs_dir_entry_kind n>=1经sa_cx_fs_dir_entry_field,sa_fs_dir_entry_name_len n>=1经sa_cx_fs_dir_entry_field;10名单helper(6个helper,sa_cx_fs_dir_free两名共用,sa_cx_fs_dir_entry_field四名共用)无空引用无条件引用(int_p/ptr_p纯铸型无float_p)无status,guard镜像emit_core,10名不在provider/override名单),lib/emit_c.ml +39行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned770 families14 declared435 named454 ref_edges bulk6941/entry6943/余8名6939,C md5逐名同基线;合源aligned779 uncovered0 families23 declared444 named463 unnamed316 ref_edges6981 C md5同基线0c13daa7 68338B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂658->668,无臂残余549名,其后首名sa_fs_dir_entry_name_ptr;pin 7e34684 blocklist191 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2276-2282跑7/0,A4含7名全ok),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3043检非full基线3036加7(A450+450+450+1254,B426/0,尾13/0;3042过1红emit_c core_http_client_sse loopback环境红:a2范围535 FAIL,impl单跑范围535过且基线emit_c同范围同FAIL,基线复现判环境性,core_http_client/core_pty均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 2972a148 a3 234c347d a4 d66baf66 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段190);语料478四模式1452份md5对段190 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段190逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段190,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log229->230合并段只进一位末条stream191-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream191-evidence-20270101.jsonl 9行;残差:core无臂549名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream191-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,本轮只收段192,自盘点定族承sa_fs_dir_entry_name_len之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream192-fs-arms-20270101.md 2733987(盘点core_externs1217名core_batch_refs登记臂668名无臂549名含process_ext通用臂,选fs十名+红探针+字节不变证明);基线fce97e5 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 dir_entry_name_ptr f28086db 38189B/fchown 36820dd3 27945B/file_close 3dac6e9e 28131B/file_create 939c1b5e 46401B/file_flush acdfa3e0 26185B/file_open e231a993 48866B/file_read f08977d9 43558B/file_read_exact 696b2f79 43098B/file_seek c231c5db 27800B/file_sync 51ae7288 26933B;10名合源aligned769 uncovered1(仅sa_fs_dir_entry_name_ptr一条untagged,连续body细块记账不按10冒称)families13 declared434 named453 unnamed316 ref_edges6935 C67062B md5 4638ccd95e7de137c3186be4bb5697e2;实施668d3d2:core_batch_refs sa_fs_dir_entry_name_len臂后加10臂(sa_fs_dir_entry_name_ptr n>=1经sa_cx_fs_dir_entry_name_ptr,sa_fs_fchown n>=5经sa_cx_fs_fchown,sa_fs_file_close n>=1经sa_cx_fs_file_close,sa_fs_file_create n>=2经sa_cx_fs_file_create,sa_fs_file_flush n>=1空引用Some([],false)常量0体,sa_fs_file_open n>=3经sa_cx_fs_file_open,sa_fs_file_read n>=3经sa_cx_fs_file_read,sa_fs_file_read_exact n>=3经sa_cx_fs_file_read_exact,sa_fs_file_seek n>=3经sa_cx_fs_file_seek,sa_fs_file_sync n>=1经sa_cx_fs_file_sync;9名单helper(9个helper)+1名空引用(flush实测byte-identical不改Some)无条件引用(int_p/ptr_p纯铸型无float_p)无status,guard镜像emit_core,9名不在provider/override名单,file_sync在stream145 override名单登记臂只作用默认记账provider字节不变),lib/emit_c.ml +37行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned770 families14 declared435 named454 ref_edges name_ptr6939/fchown6943/close6939/create6940/flush6938/open6941/read6941/read_exact6941/seek6941/sync6939,C md5逐名同基线;合源aligned779 uncovered0 families23 declared444 named463 unnamed316 ref_edges6987 C md5同基线4638ccd9 67062B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂668->678,无臂残余539名,其后首名sa_fs_file_sync_data;pin abee810 blocklist192 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2283-2289跑7/0,A4含7名全ok)+旧pin blocklist111计数同步(file_close入登记aligned825->826 named493->494 span/fine_anchored825->826 report fam_aligned/ref_from_family825->826 uncovered仍1,a4首跑2红同步后全绿),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3050检非full基线3043加7(A450+450+450+1261,B426/0,尾13/0;3050过0红,core_http_client/core_http_client_sse/core_pty本轮均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 fb07542d b c6cf2b7d tail e8e34230,a1/a3/b/tail同段191);语料478四模式1452份md5对段191 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段191逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段191,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log230->231合并段只进一位末条stream192-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream192-evidence-20270101.jsonl 9行;残差:core无臂539名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream192-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay111464段192收到立即段193同口径续做,本轮只收段193,自盘点定族承sa_fs_file_sync之后residual字母序前10名;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream193-fs-arms-20270101.md fb200e3(盘点core_externs1217名core_batch_refs登记臂678名无臂539名含process_ext通用臂,选fs十名+红探针+字节不变证明);基线3c70a49 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 file_sync_data 3369318d 26948B/file_truncate 5d23e163 27803B/file_write 9b154b04 46685B/file_write_all b60a1950 46697B/lchown aad74bca 47102B/read_file 95ae2959 51024B/read_file_base64 59b3392b 51045B/read_file_view 68000bc1 64036B/read_to_string acaec0e0 51039B/set_times_ms 1dbe1a88 47454B;10名合源aligned769 uncovered1(仅sa_fs_file_sync_data一条untagged,连续body细块记账不按10冒称)families13 declared434 named453 unnamed316 ref_edges6935 C77582B md5 6adc9572c0d2fc468cf404c2f9792689;实施6670cfd:core_batch_refs sa_fs_file_sync臂后加10臂(sa_fs_file_sync_data n>=1经sa_cx_fs_file_sync,sa_fs_file_truncate n>=2经sa_cx_fs_file_truncate,sa_fs_file_write n>=3经sa_cx_fs_file_write,sa_fs_file_write_all n>=3经sa_cx_fs_file_write,sa_fs_lchown n>=6经sa_cx_fs_chown,sa_fs_read_file n>=3经sa_cx_fs_read_fallible status=true,sa_fs_read_file_base64 n>=3经sa_cx_fs_read_fallible status=true,sa_fs_read_file_view n>=5经sa_cx_fs_read_view,sa_fs_read_to_string n>=3经sa_cx_fs_read_fallible status=true,sa_fs_set_times_ms n>=4经sa_cx_fs_set_times;10名单helper(7个helper,write/write_all共用,read三名共用)read三名status=true(sa_fr真状态段117 metadata形)无空引用无条件引用(int_p/ptr_p纯铸型无float_p),guard镜像emit_core,9名不在provider/override名单,file_truncate在stream145 override名单登记臂只作用默认记账provider字节不变),lib/emit_c.ml +40行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned770 families14 declared435 named454 ref_edges sync_data6939/truncate6940/write6941/write_all6941/lchown6944/read_file6943/read_file_base64 6943/read_file_view6943/read_to_string6943/set_times_ms6942,C md5逐名同基线;合源aligned779 uncovered0 families23 declared444 named463 unnamed316 ref_edges7004 C md5同基线6adc9572 77582B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂678->688,无臂残余529名,其后首名sa_fs_watch_add;pin ec39b3a blocklist193 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2290-2296跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3057检非full基线3050加7(A450+450+450+1268,B426/0,尾13/0;3057过0红,core_http_client/core_http_client_sse/core_pty本轮均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 a727b201 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段192);语料478四模式1452份md5对段192 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段192逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段192,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log231->232合并段只进一位末条stream193-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream193-evidence-20270101.jsonl 9行;残差:core无臂529名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream193-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "watch/write/io十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay111464同口径续做推后报号段193已完工,本轮只收段194,自盘点定族承sa_fs_set_times_ms之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream194-watch-write-io-arms-20270101.md 575c5cd(盘点core_externs1217名core_batch_refs登记臂688名无臂529名含process_ext通用臂,选watch/write/io十名+红探针+字节不变证明);基线fde508d tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,watch/write8名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,io两名同形aligned300 families11 declared160 named176 unnamed124 ref_edges926,C md5 watch_add a1733143 26133B/watch_close 92d81d44 26139B/watch_create 5f777383 53052B/watch_next 0d0f7bec 26136B/watch_poll f33bdcc6 26136B/watch_remove cc59eeb1 26142B/write_file 78a176d7 48074B/write_file_base64 2b386f71 49725B/io_buffer_data e2047367 22755B/io_buffer_free 47202c28 19763B;10名合源aligned841 uncovered1(仅sa_fs_watch_add一条untagged,连续body细块记账不按10冒称)families13 declared449 named468 unnamed373 ref_edges7069 C72771B md5 eeb0ea1d7d0b2872c3d117d2e22b4af4;实施b73b1d7:core_batch_refs sa_fs_set_times_ms臂后加10臂(sa_fs_watch_add n>=0空引用,sa_fs_watch_close n>=0空引用,sa_fs_watch_create n>=1经sa_cx_fs_watch_create,sa_fs_watch_next n>=0空引用,sa_fs_watch_poll n>=0空引用,sa_fs_watch_remove n>=0空引用,sa_fs_write_file n>=4经sa_cx_fs_write_file,sa_fs_write_file_base64 n>=4经sa_cx_fs_write_file_b64,sa_io_buffer_data n>=1经sa_fmt_data,sa_io_buffer_free n>=1经sa_fmt_free;5名单helper+5名watch空引用Some([],false)(emit_core常量体8无guard无helper,guard n>=0仿sa_coop_finish空臂,实测byte-identical不改Some)无status无条件引用(int_p/ptr_p/p纯铸型无float_p),guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +34行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 watch/write8名aligned770 families14 declared435 named454 ref_edges watch_add/close/next/poll/remove6937 watch_create6939 write_file/write_file_base64 6942,io两名aligned301 families12 declared161 named177 ref_edges930,C md5逐名同基线;合源aligned851 uncovered0 families23 declared459 named478 unnamed373 ref_edges7105 C md5同基线eeb0ea1d 72771B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂688->698,无臂残余519名,其后首名sa_io_buffer_len;pin 200e27e blocklist194 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2297-2303跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3064检非full基线3057加7(A450+450+450+1275,B426/0,尾13/0;3064过0红,core_http_client/core_http_client_sse/core_pty本轮均过,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 c29c4810 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段193);语料478四模式1452份md5对段193 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段193逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段193,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合watch/write/io十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log232->233合并段只进一位末条stream194-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream194-evidence-20270101.jsonl 9行;残差:core无臂519名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream194-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "io十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay111464同口径续做推后报号段194已完工,本轮只收段195,自盘点定族承sa_io_buffer_free之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream195-io-arms-20270101.md 176495c(盘点core_externs1217名core_batch_refs登记臂698名无臂519名含process_ext通用臂,选io十名+红探针+字节不变证明);基线3224a8e tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned300 families11 declared160 named176 unnamed124 ref_edges926,C md5 buffer_len dd96941d 13502B/close 900285ed 12086B/flush d665f0c1 11714B/read_exact 8074bbe2 27747B/read_line b0a787e1 40684B/stderr bc3537c3 11717B/stdin d65be4eb 11714B/stdout 4c468cde 11717B/write bb668596 40582B/write_all 37fa97c1 40516B;10名合源aligned300 uncovered1(仅sa_io_buffer_len一条untagged,连续body细块记账不按10冒称)families11 declared160 named176 unnamed124 ref_edges926 C46936B md5 2052b9932beb22c8f7e9d2772e0f78ea;实施3070d75:core_batch_refs sa_io_buffer_free臂后加10臂(sa_io_buffer_len n>=1经sa_fmt_len,sa_io_close n>=1经sa_cx_io_i63,sa_io_flush n>=0空引用,sa_io_read_exact n>=3经sa_cx_io_read_exact,sa_io_read_line n>=3经sa_cx_io_read_line,sa_io_stderr n>=0空引用,sa_io_stdin n>=0空引用,sa_io_stdout n>=0空引用,sa_io_write n>=4经sa_cx_io_write,sa_io_write_all n>=3经sa_cx_io_write;6名单helper+4名空引用Some([],false)(emit_core常量体0/3/1/2 guard n>=0无helper,实测byte-identical不改Some)无status无条件引用(int_p/ptr_p/p纯铸型无float_p),guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +34行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned301 families12 declared161 named177 ref_edges buffer_len/close930 flush/stderr/stdin/stdout928 read_exact/read_line/write_all932 write933,C md5逐名同基线;合源aligned310 uncovered0 families21 declared170 named186 unnamed124 ref_edges967 C md5同基线2052b993 46936B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂698->708,无臂残余509名,其后首名sa_io_writev_all;pin 8636d9e blocklist195 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2304-2310跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3071检非full基线3064加7(A450+450+450+1282,B426/0,尾13/0;3071过0红,a2首跑emit_c core_http_client loopback红1重跑a2 450/0绿,A分段跑test变体已恢复,a1/a2/a3合并跑570s超时截断a3后恢复test变体a3单独重跑450/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 dc1bfde6 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段194);语料478四模式1452份md5对段194 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段194逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段194,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合io十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log233->234合并段只进一位末条stream195-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream195-evidence-20270101.jsonl 9行;残差:core无臂509名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream195-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "io/json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay111464同口径续做推后报号段195已完工,本轮只收段196,自盘点定族承sa_io_write_all之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream196-io-json-arms-20270101.md 1cddbe4(盘点core_externs1217名core_batch_refs登记臂708名无臂509名含process_ext通用臂,选io/json十名+红探针+字节不变证明);基线6cd2243 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,io两名同形aligned300 families11 declared160 named176 unnamed124 ref_edges926,json八名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 writev_all d6388868 32378B/writev_pairs 248ec736 32640B/array_get 4cdbcab5 40124B/push_bool 0ecede5c 34313B/push_f64 7115f2da 34394B/push_i64 223cf6ca 34310B/push_node 6ba8da94 34314B/push_null 194b6dcb 34226B/push_string 28245f91 34405B/as_bool 3f6faedb 41637B;10名合源aligned405 uncovered1(仅sa_io_writev_all一条untagged,连续body细块记账不按10冒称)families14 declared256 named273 unnamed132 ref_edges1492 C56338B md5 01a8804815bd9f06413a73b1f887ec71;实施3bba754:core_batch_refs sa_io_write_all臂后加10臂(sa_io_writev_all n>=4经sa_cx_io_writev_all,sa_io_writev_pairs n>=5经sa_cx_io_writev_pairs,sa_json_array_get n>=3经sa_cx_json_array_get,sa_json_array_push_bool n>=2经sa_cx_json_array_push,sa_json_array_push_f64 n>=2条件sa_f64引用(float_p 1,参数1非F64/F32时引,仿段185 ee_emit,省之u64参形C调用未定义sa_f64损坏)+sa_cx_json_array_push,sa_json_array_push_i64 n>=2经sa_cx_json_array_push,sa_json_array_push_node n>=2经sa_cx_json_array_push,sa_json_array_push_null n>=1经sa_cx_json_array_push,sa_json_array_push_string n>=3经sa_cx_json_array_push,sa_json_as_bool n>=2经sa_cx_json_get_bool;9名单helper+1名条件引用,无空引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +44行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 io两名aligned301 families12 declared161 named177 ref_edges933/934,json八名aligned332 families14 declared240 named257 ref_edges array_get/push_f64/push_string1359 push_bool/push_i64/push_node/as_bool1358 push_null1357,C md5逐名同基线;合源aligned415 uncovered0 families24 declared266 named283 unnamed132 ref_edges1549 C md5同基线01a88048 56338B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂708->718,无臂残余499名,其后首名sa_json_as_f64;pin a0092bc blocklist196 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2311-2317跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3078检非full基线3071加7(A450+450+450+1289,B426/0,尾13/0;3078过0红,A分段跑test变体已恢复,a2首跑服务重启截断test变体未恢复已git checkout恢复后a2重跑450/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 9914538a b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段195);语料478四模式1452份md5对段195 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段195逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段195,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合io/json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log234->235合并段只进一位末条stream196-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream196-evidence-20270101.jsonl 9行;残差:core无臂499名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream196-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay111790段196收到继续段197,本轮只收段197,自盘点定族承sa_json_as_bool之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰):DESIGN-ruili-c-stream197-json-arms-20270101.md 64bd666(盘点core_externs1217名core_batch_refs登记臂718名无臂499名含process_ext通用臂,选json十名+红探针+字节不变证明);基线7eeb761 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 as_f64 62f76ab7 42359B/as_i64 f30611ce 44493B/buffer_data dc14e666 22017B/buffer_free d5b2ccc5 11723B/buffer_len 6a7d1b4f 11696B/free e8caddaf 11560B/kind 8e0a10ed 11679B/object_get ca27493d 41489B/object_get_bool 911781bb 41834B/object_get_f64 fc8bb166 42556B;10名合源aligned331 uncovered1(仅sa_json_as_f64一条untagged,连续body细块记账不按10冒称)families13 declared239 named256 unnamed75 ref_edges1353 C59483B md5 aeaeef7c692907f11482e57d6428783f;实施e6485e2:core_batch_refs sa_json_as_bool臂后加10臂(sa_json_as_f64 n>=2经sa_cx_json_get_f64,sa_json_as_i64 n>=2经sa_cx_json_get_i64,sa_json_buffer_data n>=1经sa_cx_json_buffer_data,sa_json_buffer_free n>=1经sa_cx_json_buffer_free,sa_json_buffer_len n>=1经sa_cx_json_buffer_len,sa_json_free n>=1经sa_cx_json_free_node,sa_json_kind n>=1经sa_cx_json_kind,sa_json_object_get n>=4经sa_cx_json_object_get,sa_json_object_get_bool n>=4经sa_cx_json_get_bool,sa_json_object_get_f64 n>=4经sa_cx_json_get_f64;10名单helper,无条件引用无空引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +36行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned332 families14 declared240 named257 ref_edges as_f64/as_i64 1358 buffer_data/buffer_free/buffer_len/free/kind 1357 object_get/object_get_bool/object_get_f64 1360,C md5逐名同基线;合源aligned341 uncovered0 families23 declared249 named266 unnamed75 ref_edges1404 C md5同基线aeaeef7c 59483B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂718->728,无臂残余489名,其后首名sa_json_object_get_i64;pin bea6ec3 blocklist197 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2318-2324跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(7eeb761)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3085检非full基线3078加7(A450+450+450+1296,B426/0,尾13/0;3085过0红,A分段跑test变体已恢复,首跑560s外层超时截断a3 test变体未恢复已git checkout恢复后a3/a4分跑全绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 8fd14fe2 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段196);语料478四模式1452份md5对段196 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段196逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段196,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log235->236合并段只进一位末条stream197-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream197-evidence-20270101.jsonl 9行;残差:core无臂489名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream197-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段197已完工推回读头d92653c,本轮只收段198,自盘点定族承sa_json_object_get_i64之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream198-json-arms-20270101.md 47a1f1d(盘点core_externs1217名core_batch_refs登记臂728名无臂489名含process_ext通用臂,选json十名+红探针+字节不变证明);基线d92653c tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 object_get_i64 f35ed016 44690B/object_get_string 39ba68ee 48757B/object_key_at 97fa037e 46271B/object_remove addaf77d 32729B/object_set_bool 2c944b81 35520B/object_set_f64 4885783b 35601B/object_set_i64 0bac8459 35517B/object_set_node 79b30417 35521B/object_set_null aa0b9a15 35433B/object_set_string 47588ae3 35612B;10名合源aligned331 uncovered1(仅sa_json_object_get_i64一条untagged,连续body细块记账不按10冒称)families13 declared239 named256 unnamed75 ref_edges1353 C62207B md5 7bbef6332037494713af4f27420ae825;实施1d8da6c:core_batch_refs sa_json_object_get_f64臂后加10臂(sa_json_object_get_i64 n>=4经sa_cx_json_get_i64,sa_json_object_get_string n>=5经sa_cx_json_object_get_string,sa_json_object_key_at n>=4经sa_cx_json_object_key_at,sa_json_object_remove n>=3经sa_cx_json_object_remove,sa_json_object_set_bool n>=4经sa_cx_json_object_set,sa_json_object_set_f64 n>=4条件sa_f64引用(float_p 3,参数3非F64/F32时引,仿段185 ee_emit/段196 push_f64,省之u64参形C调用未定义sa_f64)+sa_cx_json_object_set,sa_json_object_set_i64 n>=4经sa_cx_json_object_set,sa_json_object_set_node n>=4经sa_cx_json_object_set,sa_json_object_set_null n>=3经sa_cx_json_object_set,sa_json_object_set_string n>=5经sa_cx_json_object_set;9名单helper+1名条件引用,无空引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned332 families14 declared240 named257 ref_edges get_i64/key_at/set_bool/set_i64/set_node1360 get_string/set_f64/set_string1361 remove/set_null1359,C md5逐名同基线;合源aligned341 uncovered0 families23 declared249 named266 unnamed75 ref_edges1424 C md5同基线7bbef633 62207B;set_f64 f64参形minim亦uncovered0 C md5 33f7cc0e同基线;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂728->738,无臂残余479名,其后首名sa_json_parse;pin 55a8b57 blocklist198 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2325-2331跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(d92653c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3092检非full基线3085加7(A450+450+450+1303,B426/0,尾13/0;3092过0红,A分段跑test变体已恢复,a1/a2首跑服务重启截断于a2 test变体未恢复已git checkout恢复后a2/a3/a4分跑全绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 89581340 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段197);语料478四模式1452份md5对段197 corpus-after字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段197逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b/9167d8f1f9本轮全扫已match)有效口径match348/timeout7同段197,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log236->237合并段只进一位末条stream198-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream198-evidence-20270101.jsonl 9行;残差:core无臂479名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream198-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段198已完工推回读头233c02a,本轮只收段199,自盘点定族承sa_json_parse之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream199-json-arms-20270101.md 4760a47(盘点core_externs1217名core_batch_refs登记臂738名无臂479名含process_ext通用臂,选json十名+红探针+字节不变证明);基线233c02a tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 parse 47653757 42679B/scanner_end_input 303a230d 11824B/scanner_feed ab2d78ac 32335B/scanner_free f8daf201 11851B/scanner_new 987b024a 39174B/scanner_next 251c6157 46397B/stream_free 4d854400 11844B/stream_get_slice_len 0a0da5b5 11840B/stream_get_slice_ptr 944175f9 22138B/stream_new b0db2f06 32345B;10名合源aligned331 uncovered1(仅sa_json_parse一条untagged,连续body细块记账不按10冒称)families13 declared239 named256 unnamed75 ref_edges1353 C71211B md5 f1c48192301a0e5f4cf84dcce3c447a3;实施4bcb8ad:core_batch_refs sa_json_object_set_string臂后加10臂(sa_json_parse n>=2经sa_cx_json_parse,sa_json_scanner_end_input n>=1经sa_cx_json_scanner_end_input,sa_json_scanner_feed n>=3经sa_cx_json_scanner_feed,sa_json_scanner_free n>=1三引用sa_cx_json_stream_free_in/sa_cx_json_scanners/sa_cx_json_scanners_n,sa_json_scanner_new n>=1经sa_cx_json_scanner_new,sa_json_scanner_next n>=2经sa_cx_json_scanner_next,sa_json_stream_free n>=1三引用sa_cx_json_stream_free_in/sa_cx_json_streams/sa_cx_json_streams_n,sa_json_stream_get_slice_len n>=1经sa_cx_json_stream_slice_len,sa_json_stream_get_slice_ptr n>=1经sa_cx_json_stream_slice_ptr,sa_json_stream_new n>=2经sa_cx_json_stream_new;8名单helper+2名三引用,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +53行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned332 families14 declared240 named257 ref_edges parse/scanner_next/stream_new1358 scanner_end_input/scanner_new/get_slice_len/get_slice_ptr1357 scanner_feed/scanner_free/stream_free1359,C md5逐名同基线;合源aligned341 uncovered0 families23 declared249 named266 unnamed75 ref_edges1402 C md5同基线f1c48192 71211B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂738->748(简单臂733+特殊臂10+条件臂3+三引用臂2),无臂残余469名,其后首名sa_json_stream_next;pin a86a114 blocklist199 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2332-2338跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(233c02a)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3099检非full基线3092加7(A450+450+450+1310,B426/0,尾13/0;3098过1红,红名emit_c core_http_client loopback,基线emit_c单跑533同名FAIL基线复现判环境性,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 6fc93ff1 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段198);语料478四模式1452份md5对段198 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段198逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段198,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log237->238合并段只进一位末条stream199-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream199-evidence-20270101.jsonl 9行;残差:core无臂469名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream199-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段199已完工推回读头7d867df,本轮只收段200,自盘点定族承sa_json_stream_next之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream200-json-arms-20270101.md 6521511(盘点core_externs1217名core_batch_refs登记臂748名无臂469名含process_ext通用臂,选json十名+红探针+字节不变证明);基线7d867df tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 stream_next 03467fa1 19589B/string_len ee3502f0 11735B/string_ptr 9f902ec3 22024B/stringify 6fee426f 46297B/value_count e321e109 38675B/writer_begin_array e27c9e5e 43762B/writer_begin_object 8db77158 43765B/writer_end_array a6e4c16d 13089B/writer_end_object f0cdde2b 13092B/writer_field_bool 97c9b8aa 43998B;10名合源aligned331 uncovered1(仅sa_json_stream_next一条untagged,连续body细块记账不按10冒称)families13 declared239 named256 unnamed75 ref_edges1353 C76294B md5 ebe2ca6d0b63dada4810d06291c3ae29;实施bc73bba:core_batch_refs sa_json_stream_new臂后加10臂(sa_json_stream_next n>=1经sa_cx_json_stream_next,sa_json_string_len n>=1经sa_cx_json_string_len,sa_json_string_ptr n>=1经sa_cx_json_string_ptr,sa_json_stringify n>=2经sa_cx_json_stringify_node,sa_json_value_count n>=2经sa_cx_json_value_count,sa_json_writer_begin_array n>=1经sa_cx_json_writer_write,sa_json_writer_begin_object n>=1经sa_cx_json_writer_write,sa_json_writer_end_array n>=1经sa_cx_json_writer_end,sa_json_writer_end_object n>=1经sa_cx_json_writer_end,sa_json_writer_field_bool n>=4经sa_cx_json_writer_field;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +41行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned332 families14 declared240 named257 ref_edges stringify/value_count1358 writer_field_bool1360 其余1357,C md5逐名同基线;合源aligned341 uncovered0 families23 declared249 named266 unnamed75 ref_edges1398 C md5同基线ebe2ca6d 76294B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂748->758(简单臂743+特殊臂10+条件臂3+三引用臂2),无臂残余459名,其后首名sa_json_writer_field_f64;pin 5c80ed3 blocklist200 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2339-2345跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(7d867df)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3106检非full基线3099加7(A450+450+450+1317,B426/0,尾13/0;3106全绿,段199环境红core_http_client loopback本轮a2通过,A分段跑test变体已恢复,a3首跑被runtime重启中断后单独重跑绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 3b6f93f2 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段199);语料478四模式1452份md5对段199 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段199逐字同,corpus-after.jsonl逐字节同;478全扫match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段199,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log238->239合并段只进一位末条stream200-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream200-evidence-20270101.jsonl 9行;残差:core无臂459名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream200-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段200已完工推回读头a238542,本轮只收段201,自盘点定族承sa_json_writer_field_f64之后residual字母序前10名跳过已登记特殊臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream201-json-arms-20270101.md 85f788f(盘点core_externs1217名core_batch_refs登记臂758名无臂459名含process_ext通用臂,选json十名+红探针+字节不变证明);基线a238542 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,C md5 writer_field_f64 427b9b11 44079B/writer_field_i64 ac7201ad 43995B/writer_field_node 778502b2 43999B/writer_field_null eb4761b7 43911B/writer_field_string 38b0aa4e 44090B/writer_finish 4c34f520 40323B/writer_finish_buffer bc79bf25 13469B/writer_free e949d990 11599B/writer_new f19a74ba 40225B/writer_object_field 75ee142e 37645B;10名合源aligned331 uncovered1(仅sa_json_writer_field_f64一条untagged,连续body细块记账不按10冒称)families13 declared239 named256 unnamed75 ref_edges1353 C60562B md5 451ec7b8c93d891d7dc2099b739b28c5;实施71b87b9:core_batch_refs sa_json_writer_field_bool臂后加10臂(sa_json_writer_field_f64 n>=4经sa_cx_json_writer_field且param3非F64/F32时条件引用sa_f64(float_p 3,同段185/196/198形,无之实测-86B且body调用未定义sa_f64),sa_json_writer_field_i64 n>=4经sa_cx_json_writer_field,sa_json_writer_field_node n>=4经sa_cx_json_writer_field,sa_json_writer_field_null n>=3经sa_cx_json_writer_field,sa_json_writer_field_string n>=5经sa_cx_json_writer_field,sa_json_writer_finish n>=2经sa_cx_json_writer_finish,sa_json_writer_finish_buffer n>=1经sa_cx_json_writer_finish_buffer,sa_json_writer_free n>=1经sa_cx_json_writer_free,sa_json_writer_new n>=6经sa_cx_json_writer_new,sa_json_writer_object_field n>=3经sa_cx_json_writer_object_field;9名单helper+1条件臂,无空引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned332 families14 declared240 named257 ref_edges field_f64/field_string1361 writer_new1362 field_i64/field_node1360 field_null/object_field1359 finish1358 finish_buffer/free1357,C md5逐名同基线;合源aligned341 uncovered0 families23 declared249 named266 unnamed75 ref_edges1417 C md5同基线451ec7b8 60562B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂758->768(简单臂752+特殊臂10+条件臂4+三引用臂2),无臂残余449名,其后首名sa_json_writer_write_bool;pin c33d16d blocklist201 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2346-2352跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(a238542)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3113检非full基线3106加7(A450+450+450+1324,B426/0,尾13/0;3113全绿,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 19f2c60a b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段200);语料478四模式1452份md5对段200 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段200逐字同,corpus-after.jsonl逐字节同;478全扫match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段200,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log239->240合并段只进一位末条stream201-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream201-evidence-20270101.jsonl 9行;残差:core无臂449名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream201-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "json/regex十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段201已完工推回读头3203ce0,本轮只收段202,自盘点定族承sa_json_writer_write_bool之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream202-json-regex-arms-20270101.md f96bd6d(盘点core_externs1217名core_batch_refs登记臂768名无臂449名含process_ext通用臂,选json/regex十名+红探针+字节不变证明);基线3203ce0 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,json六名同形aligned331 families13 declared239 named256 unnamed75 ref_edges1353,regex四名同形aligned319 families12 declared220 named238 unnamed81 ref_edges1699,C md5 writer_write_bool bdcda174 43846B/writer_write_f64 a9aa6344 43927B/writer_write_i64 73b3d677 43843B/writer_write_node 3eb51c82 43847B/writer_write_null 1d00733c 43759B/writer_write_string b948a575 43938B/regex_buffer_data f05fa3a3 23138B/regex_buffer_free 606fc9b4 12844B/regex_buffer_len 199c763a 12817B/regex_compile 0a8ac916 50605B;10名合源aligned422 uncovered1(仅sa_json_writer_write_bool一条untagged,连续body细块记账不按10冒称)families14 declared314 named333 unnamed89 ref_edges2260 C78052B md5 3e0125a5c0d7a7bb3dc740a6940ebeef;实施7027381:core_batch_refs sa_json_writer_object_field臂后加10臂(sa_json_writer_write_bool n>=2经sa_cx_json_writer_write,sa_json_writer_write_f64 n>=2经sa_cx_json_writer_write且param1非F64/F32时条件引用sa_f64(float_p 1,同段185/196/198/201形),sa_json_writer_write_i64 n>=2经sa_cx_json_writer_write,sa_json_writer_write_node n>=2经sa_cx_json_writer_write,sa_json_writer_write_null n>=1经sa_cx_json_writer_write,sa_json_writer_write_string n>=3经sa_cx_json_writer_write,sa_regex_buffer_data n>=1经sa_cx_rx_buffer_data,sa_regex_buffer_free n>=1经sa_cx_rx_free_buffer,sa_regex_buffer_len n>=1经sa_cx_rx_buffer_len,sa_regex_compile n>=3经sa_cx_rx_compile;9名单helper+1条件臂,无空引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 json六名aligned332 families14 declared240 named257 ref_edges write_bool/write_i64/write_node1358 write_f64/write_string1359 write_null1357,regex四名aligned320 families13 declared221 named239 ref_edges buffer_data/buffer_free/buffer_len1703 compile1705,C md5逐名同基线;合源aligned432 uncovered0 families24 declared324 named343 unnamed89 ref_edges2309 C md5同基线3e0125a5 78052B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂768->778(简单臂761+特殊臂10+条件臂5+三引用臂2),无臂残余439名,其后首名sa_regex_free;pin 67d41d9 blocklist202 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2353-2359跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(3203ce0)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3120检非full基线3113加7(A450+450+450+1331,B426/0,尾13/0;3120全绿,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 2c032ff9 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段201);语料478四模式1452份md5对段201 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段201逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b本轮全扫内已match)有效口径match348/timeout7同段201,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合json/regex十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log240->241合并段只进一位末条stream202-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream202-evidence-20270101.jsonl 9行;残差:core无臂439名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream202-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "regex十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段202已完工推回读头be1421c,本轮只收段203,自盘点定族承sa_regex_free之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream203-regex-arms-20270101.md 1c6dcaa(盘点core_externs1217名core_batch_refs登记臂778名无臂439名含process_ext通用臂,选regex十名+红探针+字节不变证明);基线be1421c tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned319 families12 declared220 named238 unnamed81 ref_edges1699,C md5 regex_free 4cb52cbd 12830B/group_count 6c75847d 12864B/group_len 36e78b49 13232B/group_ptr f2aa8ddd 23748B/group_start 69c839a8 13227B/match d2000867 40634B/match_all 7c41d16f 40828B/match_free 20b254c6 12867B/match_list_at 225f4607 14891B/match_list_count e9919622 12844B;10名合源aligned319 uncovered1(仅sa_regex_free一条untagged,连续body细块记账不按10冒称)families12 declared220 named238 unnamed81 ref_edges1699 C55253B md5 cdc8f843c9f7326e359e297306fbae46;实施165d1f4:core_batch_refs sa_regex_compile臂后加10臂(sa_regex_free n>=1经sa_cx_rx_free_prog,sa_regex_group_count n>=1经sa_cx_rx_group_count,sa_regex_group_len n>=2经sa_cx_rx_group_len,sa_regex_group_ptr n>=2经sa_cx_rx_group_ptr,sa_regex_group_start n>=2经sa_cx_rx_group_start,sa_regex_match n>=3经sa_cx_rx_do_match,sa_regex_match_all n>=3经sa_cx_rx_match_all,sa_regex_match_free n>=1经sa_cx_rx_free_match,sa_regex_match_list_at n>=2经sa_cx_rx_list_at,sa_regex_match_list_count n>=1经sa_cx_rx_list_count;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +41行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 10名aligned320 families13 declared221 named239 ref_edges free/group_count/match_free/match_list_count1703 group_len/group_ptr/group_start/match_list_at1704 match/match_all1705,C md5逐名同基线;合源aligned329 uncovered0 families22 declared230 named248 unnamed81 ref_edges1747 C md5同基线cdc8f843 55253B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂778->788(简单臂771+特殊臂10+条件臂5+三引用臂2),无臂残余429名,其后首名sa_regex_match_list_free;pin 8e13a5f blocklist203 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2360-2366跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(be1421c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3127检非full基线3120加7(A450+450+450+1338,B426/0,尾13/0;3127全绿,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 1a287701 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段202);语料478四模式1452份md5对段202 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段202逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b本轮全扫内已match)有效口径match348/timeout7同段202,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合regex十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log241->242合并段只进一位末条stream203-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream203-evidence-20270101.jsonl 9行;残差:core无臂429名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream203-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "regex/dtls十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段203已完工推回读头f4d31a8,本轮只收段204,自盘点定族承sa_regex_match_list_free之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream204-regex-dtls-arms-20270101.md 44971c2(盘点core_externs1217名core_batch_refs登记臂788名无臂429名含process_ext通用臂,选regex/dtls十名+红探针+字节不变证明);基线f4d31a8 tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,regex八名同形aligned319 families12 declared220 named238 unnamed81 ref_edges1699,dtls二名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,C md5 match_list_free 25d53db1 12863B/replace 95bf1e41 45249B/replace_all b5f97756 45261B/split 7d5e6bab 41954B/split_count d2868535 12842B/split_free d3b0d99c 12861B/split_len 4d2ec656 13235B/split_ptr aab9f601 23751B/dtls_buffer_data bbea349b 21684B/dtls_buffer_free ce0ed8d7 18875B;10名合源aligned382 uncovered1(仅sa_regex_match_list_free一条untagged,连续body细块记账不按10冒称)families14 declared277 named296 unnamed86 ref_edges1936 C64657B md5 ca18dece006ba5c3b6c19766b18ad049;实施8bf910e:core_batch_refs sa_regex_match_list_count臂后加10臂(sa_regex_match_list_free n>=1经sa_cx_rx_free_list,sa_regex_replace n>=5经sa_cx_rx_replace,sa_regex_replace_all n>=5经sa_cx_rx_replace,sa_regex_split n>=4经sa_cx_rx_do_split,sa_regex_split_count n>=1经sa_cx_rx_split_count,sa_regex_split_free n>=1经sa_cx_rx_free_split,sa_regex_split_len n>=2经sa_cx_rx_split_len,sa_regex_split_ptr n>=2经sa_cx_rx_split_ptr,sa_std_dtls_buffer_data n>=1经sa_cx_probe_data,sa_std_dtls_buffer_free n>=1经sa_cx_probe_free;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +41行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 regex八名aligned320 families13 declared221 named239 ref_edges match_list_free/split_count/split_free1703 split_len/split_ptr1704 split1706 replace/replace_all1707,dtls二名aligned292 families14 declared203 named220 ref_edges1033,C md5逐名同基线;合源aligned392 uncovered0 families24 declared287 named306 unnamed86 ref_edges1989 C md5同基线ca18dece 64657B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂788->798(简单臂781+特殊臂10+条件臂5+三引用臂2),无臂残余419名,其后首名sa_std_dtls_buffer_len;pin d0d3d8c blocklist204 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2367-2373跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(f4d31a8)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3134检非full基线3127加7(A450+450+450+1345,B426/0,尾13/0;3134全绿,A首跑运行时重启中断于a3中途test变体已恢复后a3/a4分跑,a2首跑core_http_client loopback环境红449/1重跑450/0 flake,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 be197b42 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段203);语料478四模式1452份md5对段203 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段203逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b本轮全扫内已match)有效口径match348/timeout7同段203,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合regex/dtls十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log242->243合并段只进一位末条stream204-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream204-evidence-20270101.jsonl 9行;残差:core无臂419名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream204-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "dtls/fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay112308派段205,段204已完工推回读头18750eb,本轮只收段205,自盘点定族承sa_std_dtls_buffer_len之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream205-dtls-fs-arms-20270101.md b4ab0cb(盘点core_externs1217名core_batch_refs登记臂798名无臂419名含process_ext通用臂,选dtls/fs十名+红探针+字节不变证明);基线18750eb tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,dtls二名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,fs八名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 dtls_buffer_len c35183cf 11355B/dtls_status_json b3ba7ad8 38970B/fs_dir_entries_get b83b44e0 55990B/fs_exists b8cc4c5d 55140B/fs_file_from_raw_fd 832b7a54 55528B/fs_file_read c4568818 56272B/fs_file_read_at 51cd645f 56706B/fs_file_read_exact_at 7e126376 43448B/fs_file_seek c79d7e89 54766B/fs_file_write b02bb7f0 54449B;10名合源aligned832 uncovered1(仅sa_std_dtls_buffer_len一条untagged,连续body细块记账不按10冒称)families15 declared491 named511 unnamed321 ref_edges7172 C72520B md5 c9f53c11efe0ca1f7b60c1b0b4cbbcdb;实施d2ac342:core_batch_refs sa_std_dtls_buffer_free臂后加10臂(sa_std_dtls_buffer_len n>=1经sa_cx_probe_len,sa_std_dtls_status_json n>=1经sa_cx_probe_const,sa_std_fs_dir_entries_get n>=3经sa_cx_fs_dir_get,sa_std_fs_exists n>=2经sa_cx_fs_exists,sa_std_fs_file_from_raw_fd n>=2经sa_cx_fs_from_raw_fd,sa_std_fs_file_read n>=3经sa_cx_fs_std_file_read,sa_std_fs_file_read_at n>=4经sa_cx_fs_std_file_read_at,sa_std_fs_file_read_exact_at n>=4经sa_cx_fs_std_file_read_exact_at,sa_std_fs_file_seek n>=3经sa_cx_fs_std_file_seek,sa_std_fs_file_write n>=3经sa_cx_fs_std_file_write;10名单helper,无空引用无条件引用无status,guard镜像emit_core,9名不在provider/override名单逐名带引号恰3处,sa_std_fs_file_seek在override名单(provider模式only,已有11名override名带登记臂先例)带引号5处),lib/emit_c.ml +46行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 dtls二名aligned292 families14 declared203 named220 ref_edges1033,fs八名aligned770 families14 declared435 named454 ref_edges fs_exists/fs_file_from_raw_fd6940 fs_dir_entries_get/fs_file_read/fs_file_seek/fs_file_write6941 fs_file_read_at/fs_file_read_exact_at6942,C md5逐名同基线;合源aligned842 uncovered0 families25 declared501 named521 unnamed321 ref_edges7228 C md5同基线c9f53c11 72520B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂798->808(简单臂791+特殊臂10+条件臂5+三引用臂2),无臂残余409名,其后首名sa_std_fs_file_write_all_at;pin ac1cb30 blocklist205 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2374-2380跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(18750eb)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3141检非full基线3134加7(A450+450+450+1352,B426/0,尾13/0;3141全绿,无环境红,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 aee38e31 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段204);语料478四模式1452份md5对段204 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段204逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同;29755ec96b本轮全扫内已match)有效口径match348/timeout7同段204,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合dtls/fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log243->244合并段只进一位末条stream205-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream205-evidence-20270101.jsonl 9行;残差:core无臂409名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream205-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,muse relay112425派段206,段205已完工推回读头b17542e,本轮只收段206,自盘点定族承sa_std_fs_file_write_all_at之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream206-fs-arms-20270101.md 3ddd6ca(盘点core_externs1217名core_batch_refs登记臂808名无臂409名含process_ext通用臂,选fs十名+红探针+字节不变证明);基线b17542e tracked干净;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 file_write_all_at 39101693 47248B/file_write_at 00a21880 54851B/fs_len 1c390301 54567B/fs_metadata 1bea4f2a 60718B/fs_metadata_free ef561ae9 27121B/fs_metadata_json aa092064 60733B/fs_open_create_excl 7e397b2b 57895B/fs_open_options 4ccf4653 58337B/fs_open_read 309382ad 56484B/fs_open_write 5da8c275 56688B;10名合源aligned769 uncovered1(仅sa_std_fs_file_write_all_at一条untagged,连续body细块记账不按10冒称)families13 declared434 named453 unnamed316 ref_edges6935 C74504B md5 891051fefe41602c9feb100b1632293f;实施9105c9a:core_batch_refs sa_std_fs_file_write臂后加10臂(sa_std_fs_file_write_all_at n>=4经sa_cx_fs_std_file_write_all_at,sa_std_fs_file_write_at n>=4经sa_cx_fs_std_file_write_at,sa_std_fs_len n>=3经sa_cx_fs_std_len,sa_std_fs_metadata n>=3经sa_cx_fs_std_metadata,sa_std_fs_metadata_free n>=1经sa_cx_fs_meta_free,sa_std_fs_metadata_json n>=3经sa_cx_fs_std_metadata,sa_std_fs_open_create_excl n>=3经sa_cx_fs_open_create_excl,sa_std_fs_open_options n>=6经sa_cx_fs_open_options,sa_std_fs_open_read n>=3经sa_cx_fs_open_read,sa_std_fs_open_write n>=4经sa_cx_fs_open_write;10名单helper,无空引用无条件引用无status,guard镜像emit_core,9名不在provider/override名单逐名带引号恰3处,sa_std_fs_open_options在override名单(provider模式only,已有12名override名带登记臂先例)带引号5处),lib/emit_c.ml +46行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 10名aligned770 families14 declared435 named454 unnamed316 ref_edges fs_metadata_free6939 fs_len/fs_metadata/fs_metadata_json/fs_open_create_excl/fs_open_read6941 file_write_all_at/file_write_at/fs_open_write6942 fs_open_options6944,C md5逐名同基线;合源aligned779 uncovered0 families23 declared444 named463 unnamed316 ref_edges6999 C md5同基线891051fe 74504B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂808->818(简单臂801+特殊臂10+条件臂5+三引用臂2),无臂残余399名,其后首名sa_std_fs_read_dir_entries;pin d78db3f blocklist206 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2381-2387跑7/0,A4含7名全ok,无旧pin计数同步需求;decl对照名改本批sa_std_fs_open_options 7参,初版沿用段205对照名sa_std_fs_file_read_at不在本批致decl红一检,探针定位后修正),红验:新pin对基线emit_c(b17542e)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3148检非full基线3141加7(A450+450+450+1359,B426/0,尾13/0;3148全绿,无环境红,A分段跑test变体已恢复;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 cf510775 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段205);语料478四模式1452份md5对段205 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段205逐字同,corpus-after.jsonl逐字节同;478全扫原始match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(29755ec96b/9167d8f1f9/acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段205,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合fs十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log244->245合并段只进一位末条stream206-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream206-evidence-20270101.jsonl 9行;残差:core无臂399名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream206-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "fs/http2十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段206已完工推回读头c3c93b6,本轮只收段207,自盘点定族承sa_std_fs_read_dir_entries之后residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream207-fs-http2-arms-20270101.md 22342ce(盘点core_externs1217名core_batch_refs登记臂818名无臂399名含process_ext通用臂,选fs/http2十名+红探针+字节不变证明);基线c3c93b6 tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,fs八名同形aligned769 families13 declared434 named453 unnamed316 ref_edges6935,http2二名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,C md5 fs_read_dir_entries 8ddd195b 62281B/fs_read_dir_json bcd7c544 62272B/fs_read_file 8da4df6b 60166B/fs_read_file_base64 d80b0ca3 60187B/fs_read_link 030ca519 56617B/fs_read_to_string ee3e2623 60181B/fs_remove de2a57fd 49345B/fs_try_exists 4b0c7a0e 55238B/http2_constants_json 3fec7d7f 39593B/http2_get_default_settings_json 781df2e4 39138B;10名合源aligned832 uncovered1(仅sa_std_fs_read_dir_entries一条untagged,连续body细块记账不按10冒称)families15 declared491 named511 unnamed321 ref_edges7172 C79781B md5 71e87b92ceab70928eb56684266bbbe0;实施4a9b864:core_batch_refs sa_std_fs_open_write臂后加10臂(sa_std_fs_read_dir_entries n>=4经sa_cx_fs_std_read_dir,sa_std_fs_read_dir_json n>=4经sa_cx_fs_std_read_dir,sa_std_fs_read_file n>=4经sa_cx_fs_std_read_whole,sa_std_fs_read_file_base64 n>=4经sa_cx_fs_std_read_whole,sa_std_fs_read_link n>=3经sa_cx_fs_read_link,sa_std_fs_read_to_string n>=4经sa_cx_fs_std_read_whole,sa_std_fs_remove n>=2经sa_cx_fs_path_op,sa_std_fs_try_exists n>=3经sa_cx_fs_exists,sa_std_http2_constants_json n>=1经sa_cx_probe_const,sa_std_http2_get_default_settings_json n>=1经sa_cx_probe_const;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +44行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 fs八名aligned770 families14 declared435 named454 unnamed316 ref_edges fs_remove6940 fs_read_link/fs_try_exists6941 其余五名6942,http2二名aligned292 families14 declared203 named220 unnamed72 ref_edges1033,C md5逐名同基线;合源aligned842 uncovered0 families25 declared501 named521 unnamed321 ref_edges7232 C md5同基线71e87b92 79781B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂818->828(简单臂811+特殊臂10+条件臂5+三引用臂2),无臂残余389名,其后首名sa_std_http2_nghttp2_version_json;pin 519587e blocklist207 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2388-2394跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(c3c93b6)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3155检非full基线3148加7(A450+450+450+1366,B426/0,尾13/0;3155全绿,无环境红,A分段跑test变体已恢复,A整段外层560s超时截断a3后a3/a4单跑补齐;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 2c79fa1c b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段206);语料478四模式1452份md5对段206 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段206逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(acfa451075/ad9bab9cfa/e4bc24474d interp C rc0 stdout同)有效口径match348/timeout7同段206,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合fs/http2十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log245->246合并段只进一位末条stream207-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream207-evidence-20270101.jsonl 9行;残差:core无臂389名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream207-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "http2/multipart十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,段207已完工推回读头ec86ffd,本轮只收段208,自盘点定族承sa_std_http2_nghttp2_version_json起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream208-http2-multipart-arms-20270101.md 56e7c58(盘点core_externs1217名core_batch_refs登记臂828名无臂389名含process_ext通用臂,选http2/multipart十名+红探针+字节不变证明);基线ec86ffd tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,http2三名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,multipart七名同形aligned282 families12 declared183 named199 unnamed83 ref_edges1052,C md5 nghttp2_version_json a960df29 37705B/sensitive_headers 58e2abc1 38997B/status_json e9695a8c 39173B/buffer_data 1fedb9e9 21378B/buffer_free db1af817 11084B/buffer_len 7eee64e0 11057B/builder_add_field a2ef354c 15646B/builder_add_file 02d9df7d 16552B/builder_boundary 8cb94055 39137B/builder_content_type 2848157d 39365B;10名合源aligned347 uncovered1(仅sa_std_http2_nghttp2_version_json一条untagged,连续body细块记账不按10冒称)families15 declared242 named259 unnamed88 ref_edges1294 C59355B md5 192fb66f4ccba4ac67de192994625444;实施38485c4:core_batch_refs sa_std_http2_get_default_settings_json臂后加10臂(sa_std_http2_nghttp2_version_json n>=1经sa_cx_probe_version,sa_std_http2_sensitive_headers n>=1经sa_cx_probe_const,sa_std_http2_status_json n>=1经sa_cx_probe_const,sa_std_multipart_buffer_data n>=1经sa_cx_mp_buffer_data,sa_std_multipart_buffer_free n>=1经sa_cx_mp_buffer_free,sa_std_multipart_buffer_len n>=1经sa_cx_mp_buffer_len,sa_std_multipart_builder_add_field n>=5经sa_cx_mp_add_field,sa_std_multipart_builder_add_file n>=9经sa_cx_mp_add_file,sa_std_multipart_builder_boundary n>=4经sa_cx_mp_builder_boundary,sa_std_multipart_builder_content_type n>=4经sa_cx_mp_builder_content_type;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +44行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 http2三名aligned292 families14 declared203 named220 unnamed72 ref_edges1033,multipart七名aligned283 families13 declared184 named200 unnamed83 ref_edges buffer_data/buffer_free/buffer_len1056 builder_boundary/builder_content_type1059 builder_add_field1060 builder_add_file1064,C md5逐名同基线;合源aligned357 uncovered0 families25 declared252 named269 unnamed88 ref_edges1352 C md5同基线192fb66f 59355B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂828->838(简单臂821+特殊臂10+条件臂5+三引用臂2),无臂残余379名,其后首名sa_std_multipart_builder_finish;pin 6cf4cdc blocklist208 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2395-2401跑7/0,A4含7名全ok,无旧pin计数同步需求),红验:新pin对基线emit_c(ec86ffd)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);suite分段3162检非full基线3155加7(A450+450+450+1373,B426/0,尾13/0;A2一红emit_c core_http_client loopback环境性,单独范围533-533重跑1/0绿恢复,其余分段全绿;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 3ca66229 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段207);语料478四模式1452份md5对段207 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段207逐字同,corpus-after.jsonl逐字节同;478全扫原始match343/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout12,silent0,单跑30s五例解决(29755ec96b/cf492840ed/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段207,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合http2/multipart十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log246->247合并段只进一位末条stream208-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream208-evidence-20270101.jsonl 9行;残差:core无臂379名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream208-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "multipart十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,muse relay112606派段209,段208已完工推回读头501e047,本轮只收段209,自盘点定族承sa_std_multipart_builder_finish起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream209-multipart-arms-20270101.md 720a74e(盘点core_externs1217名core_batch_refs登记臂838名无臂379名含process_ext通用臂,选multipart十名+红探针+字节不变证明);基线501e047 tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned282 families12 declared183 named199 unnamed83 ref_edges1052,C md5 builder_finish 233f92b2 39513B/builder_free 0bc3dcb4 11133B/builder_new 0eed25c3 38963B/count 96edd697 11030B/free 74bcdeda 11057B/parse a39d67af 47847B/part_body 6bdf3dd2 45408B/part_content_type e50c1df9 39989B/part_filename a95f5d97 39977B/part_header a9bb36ff 42443B;10名合源aligned282 uncovered1(仅sa_std_multipart_builder_finish一条untagged,连续body细块记账不按10冒称)families12 declared183 named199 unnamed83 ref_edges1052 C65190B md5 72f224f8d8ca41202f8a9f1ca85d5fd0;实施0563cc4:core_batch_refs sa_std_multipart_builder_content_type臂后加10臂(sa_std_multipart_builder_finish n>=2经sa_cx_mp_builder_finish,sa_std_multipart_builder_free n>=1经sa_cx_mp_builder_free,sa_std_multipart_builder_new n>=1经sa_cx_mp_builder_new,sa_std_multipart_count n>=1经sa_cx_mp_count,sa_std_multipart_free n>=1经sa_cx_mp_free_doc,sa_std_multipart_parse n>=5经sa_cx_mp_parse,sa_std_multipart_part_body n>=4经sa_cx_mp_part_body,sa_std_multipart_part_content_type n>=5经sa_cx_mp_part_field,sa_std_multipart_part_filename n>=5经sa_cx_mp_part_field,sa_std_multipart_part_header n>=7经sa_cx_mp_part_header;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +42行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned283 families13 declared184 named200 unnamed83 ref_edges builder_free/builder_new/count/free1056 builder_finish1057 part_body1059 parse/part_content_type/part_filename1060 part_header1062,C md5逐名同基线;合源aligned292 uncovered0 families22 declared193 named209 unnamed83 ref_edges1114 C md5同基线72f224f8 65190B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂838->848(简单臂831+特殊臂10+条件臂5+三引用臂2),无臂残余369名,其后首名sa_std_multipart_part_name;pin 621ffc2 blocklist209 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2402-2408跑7/0,A4含7名全ok),红验:新pin对基线emit_c(501e047)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);旧pin计数同步: blocklist111源含sa_std_multipart_free,A4首跑2红(fs_nh_std_family_covers/report_fs_nh_std_fields_byte_eq),计数826->827 uncovered1->0 named494->495 fine_derived1->0同步后A4重跑1380/0;suite分段3169检非full基线3162加7(A450+450+450+1380,B426/0,尾13/0;A2一红emit_c core_http_client_sse loopback环境性,单独范围535-535重跑1/0绿恢复,其余分段全绿;日志md5 a1 9d453a81 a2 2972a148 a3 234c347d a4 b93871d9 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段208);语料478四模式1452份md5对段208 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段208逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b/cf492840ed本轮原始即match)有效口径match348/timeout7同段208,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合multipart十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log247->248合并段只进一位末条stream209-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream209-evidence-20270101.jsonl 9行;残差:core无臂369名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream209-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "multipart/net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,muse relay112688派段210,段209已完工推回读头5a72b1c,本轮只收段210,自盘点定族承sa_std_multipart_part_name起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream210-multipart-net-arms-20270101.md 08e455d(盘点core_externs1217名core_batch_refs登记臂848名无臂369名含process_ext通用臂,选multipart/net十名+红探针+字节不变证明);基线5a72b1c tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,part_name aligned282 families12 declared183 named199 unnamed83 ref_edges1052,net九名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 part_name bcff7261 39965B/addr_format 4ac0b1c9 55974B/addr_list_free 593542f9 27336B/addr_list_next 223ef75a 56739B/addr_list_remaining d0065ed9 55084B/addr_list_reset 285afe67 27165B/addr_reverse_lookup 80888600 55265B/error_code_from_native_error a14051ed 27393B/error_code_from_posix_errno f1ed2031 27390B/error_code_from_status abc479a0 27050B;10名合源aligned833 uncovered1(仅sa_std_multipart_part_name一条untagged,连续body细块记账不按10冒称)families17 declared477 named496 unnamed337 ref_edges7208 C70406B md5 84abec698cc0f1f380398b1e484ea3c4;实施acbf56c:core_batch_refs sa_std_multipart_part_header臂后加10臂(sa_std_multipart_part_name n>=5经sa_cx_mp_part_field,sa_std_net_addr_format n>=4经sa_cx_net_addr_format,sa_std_net_addr_list_free n>=1经sa_cx_net_alist_free,sa_std_net_addr_list_next n>=3经sa_cx_net_alist_next,sa_std_net_addr_list_remaining n>=2经sa_cx_net_alist_remaining,sa_std_net_addr_list_reset n>=1经sa_cx_net_alist_reset,sa_std_net_addr_reverse_lookup n>=4经sa_cx_net_addr_reverse,sa_std_net_error_code_from_native_error n>=1经sa_cx_net_err_from_posix,sa_std_net_error_code_from_posix_errno n>=1经sa_cx_net_err_from_posix,sa_std_net_error_code_from_status n>=1经sa_cx_net_err_from_status;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +43行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 part_name aligned283 families13 declared184 named200 unnamed83 ref_edges1060,net九名aligned778 families16 declared438 named457 unnamed321 ref_edges addr_list_free/addr_list_reset/error三名6947 addr_list_remaining6948 addr_list_next6949 addr_format/addr_reverse_lookup6950,C md5逐名同基线;合源aligned843 uncovered0 families27 declared487 named506 unnamed337 ref_edges7261 C md5同基线84abec69 70406B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂848->858(简单臂841+特殊臂10+条件臂5+三引用臂2),无臂残余359名,其后首名sa_std_net_error_code_from_wsa_error;pin 8cc2fa8 blocklist210 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2409-2415跑7/0,A4含7名全ok),红验:新pin对基线emit_c(5a72b1c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4首跑1387/0全绿);suite分段3176检非full基线3169加7(A450+450+450+1387,B426/0,尾13/0;全分段全绿无loopback环境红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 2fec47f0 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段209);语料478四模式1452份md5对段209 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段209逐字同,corpus-after.jsonl逐字节同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,cf492840ed本轮原始即match)有效口径match348/timeout7同段209,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合multipart/net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log248->249合并段只进一位末条stream210-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream210-evidence-20270101.jsonl 9行;残差:core无臂359名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream210-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段210已完工推回读头b08acdf,本轮只收段211,自盘点定族承sa_std_net_error_code_from_wsa_error起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream211-net-arms-20270101.md 14b173a(盘点core_externs1217名core_batch_refs登记臂858名无臂359名含process_ext通用臂,选net十名+红探针+字节不变证明);基线b08acdf tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 error_code_from_wsa_error fdd86f59 27456B/error_code_name 4dc10a50 55313B/error_platform 46c9108b 26299B/hostname 9aecab98 55109B/ja3_hash 5740fae1 61480B/ja4_hash12 729ddd12 61486B/poll_wait 25291730 57123B/raw_socket 2948fe80 56511B/sha256_hex 038f1fea 61486B/socket_getsockopt ec52c308 55841B;10名合源aligned777 uncovered1(仅sa_std_net_error_code_from_wsa_error一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C77175B md5 6dc8193de2f6e6305bbf91515b544fa5;实施c3a3f69:core_batch_refs sa_std_net_error_code_from_status臂后加10臂(sa_std_net_error_code_from_wsa_error n>=1经sa_cx_net_err_from_wsa,sa_std_net_error_code_name n>=4经sa_cx_net_err_name,sa_std_net_error_platform n>=0空引用emit_core常量1,sa_std_net_hostname n>=3经sa_cx_net_hostname,sa_std_net_ja3_hash n>=5经sa_cx_net_digest_hex,sa_std_net_ja4_hash12 n>=5经sa_cx_net_digest_hex,sa_std_net_poll_wait n>=6经sa_cx_net_poll_wait,sa_std_net_raw_socket n>=4经sa_cx_net_raw_socket,sa_std_net_sha256_hex n>=5经sa_cx_net_digest_hex,sa_std_net_socket_getsockopt n>=6经sa_cx_net_getsockopt;9名单helper+1空引用,无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +44行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges error_platform6945 error_code_from_wsa_error6947 hostname6949 error_code_name/raw_socket6950 ja3/ja4/sha2566951 poll_wait/socket_getsockopt6952,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7011 C md5同基线6dc8193d 77175B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂858->868(简单臂851+特殊臂10+条件臂5+三引用臂2),无臂残余349名,其后首名sa_std_net_socket_getsockopt_int;pin 5e45fbd blocklist211 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2416-2422跑7/0,A4含7名全ok),红验:新pin对基线emit_c(b08acdf)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4首跑1394/0全绿);suite分段3183检非full基线3176加7(A450+450+450+1394,B426/0,尾13/0;全分段全绿无loopback环境红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 df3d80c5 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段210);语料478四模式1452份md5对段210 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段210逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b/cf492840ed本轮原始即match)有效口径match348/timeout7同段210,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log249->250合并段只进一位末条stream211-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream211-evidence-20270101.jsonl 9行;残差:core无臂349名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream211-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段211已完工推回读头acb0d1c,本轮只收段212,自盘点定族承sa_std_net_socket_getsockopt_int起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream212-net-arms-20270101.md 842af92(盘点core_externs1217名core_batch_refs登记臂868名无臂349名含process_ext通用臂,选net十名+红探针+字节不变证明);基线acb0d1c tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 socket_getsockopt_int b696cf26 55298B/socket_setsockopt 28ffa833 29578B/socket_setsockopt_int de60f6da 28383B/tcp_accept 6af3187d 58295B/tcp_accept_addr 9317103f 58396B/tcp_connect 6426fbc9 63081B/tcp_connect_timeout 8fb578c8 63861B/tcp_connect_timeout_addr 26f6f02e 58706B/tcp_connect_timeout_all 73874450 63873B/tcp_listen 372ef401 63692B;10名合源aligned777 uncovered1(仅sa_std_net_socket_getsockopt_int一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C79936B md5 cfc526878642ae8a0f0a184d5ce22b78;实施30a5e8b:core_batch_refs sa_std_net_socket_getsockopt臂后加10臂(sa_std_net_socket_getsockopt_int n>=4经sa_cx_net_getsockopt_int,sa_std_net_socket_setsockopt n>=5经sa_cx_net_setsockopt,sa_std_net_socket_setsockopt_int n>=4经sa_cx_net_setsockopt_int,sa_std_net_tcp_accept n>=2经sa_cx_net_accept,sa_std_net_tcp_accept_addr n>=3经sa_cx_net_accept,sa_std_net_tcp_connect n>=4经sa_cx_net_connect,sa_std_net_tcp_connect_timeout n>=5经sa_cx_net_connect_timeout_arm,sa_std_net_tcp_connect_timeout_addr n>=3经sa_cx_net_connect_timeout_addr_arm,sa_std_net_tcp_connect_timeout_all n>=5经sa_cx_net_connect_timeout_arm,sa_std_net_tcp_listen n>=5经sa_cx_net_listen;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +50行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges tcp_accept6948 tcp_accept_addr/tcp_connect_timeout_addr6949 socket_getsockopt_int/socket_setsockopt_int/tcp_connect6950 socket_setsockopt/tcp_connect_timeout/tcp_connect_timeout_all/tcp_listen6951,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7013 C md5同基线cfc52687 79936B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂868->878(简单臂861+特殊臂10+条件臂5+三引用臂2),无臂残余339名,其后首名sa_std_net_tcp_listener_from_raw_fd;pin 285a134 blocklist212 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2423-2429跑7/0,A4含7名全ok),红验:新pin对基线emit_c(acb0d1c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4首跑1401/0全绿);suite分段3190检非full基线3183加7(A450+450+450+1401,B426/0,尾13/0;a2首跑449/1 emit_c core_http_client loopback环境红,单独重跑a2恢复450/0全绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 b1c5eb0f b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段211);语料478四模式1452份md5对段211 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段211逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b/cf492840ed本轮原始即match)有效口径match348/timeout7同段211,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log250->251合并段只进一位末条stream212-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream212-evidence-20270101.jsonl 9行;残差:core无臂339名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream212-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段212已完工推回读头2a9314d,本轮只收段213,自盘点定族承sa_std_net_tcp_listener_from_raw_fd起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream213-net-arms-20270101.md c26f187(盘点core_externs1217名core_batch_refs登记臂878名无臂339名含process_ext通用臂,选net十名+红探针+字节不变证明);基线2a9314d tracked干净;磁盘83G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 listener_from_raw_fd 7e12d954 55758B/listener_local_addr 4481565c 57436B/listener_only_v6 2584990b 55199B/listener_set_nonblocking 9f5a3219 27741B/listener_set_only_v6 3b0668fa 28374B/listener_set_reuseaddr 2c01742b 28383B/listener_set_reuseport c39b91fe 28383B/listener_set_ttl 17c614d9 28359B/listener_take_error 49a1758c 55202B/listener_try_clone 2e07adfd 56199B;10名合源aligned777 uncovered1(仅sa_std_net_tcp_listener_from_raw_fd一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C65475B md5 a189bd1886eaafa86c9d1c61f714b69c;实施fad4437:core_batch_refs sa_std_net_tcp_listen臂后加10臂(10名guard全n>=2,sa_std_net_tcp_listener_from_raw_fd经sa_cx_net_from_raw_fd,sa_std_net_tcp_listener_local_addr经sa_cx_net_local_addr,sa_std_net_tcp_listener_only_v6经sa_cx_net_opt_get_arm,sa_std_net_tcp_listener_set_nonblocking经sa_cx_net_set_nonblocking,sa_std_net_tcp_listener_set_only_v6/set_reuseaddr/set_reuseport/set_ttl经sa_cx_net_opt_set_arm,sa_std_net_tcp_listener_take_error经sa_cx_net_take_error,sa_std_net_tcp_listener_try_clone经sa_cx_net_try_clone;10名单helper,无空引用无条件引用无status,guard镜像emit_core,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948全名,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6993 C md5同基线a189bd18 65475B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂878->888(简单臂871+特殊臂10+条件臂5+三引用臂2),无臂残余329名,其后首名sa_std_net_tcp_listener_ttl;pin 0028348 blocklist213 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2430-2436跑7/0,A4含7名全ok),红验:新pin对基线emit_c(2a9314d)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4首跑1408/0全绿);pin生成首版decl对照名误取段212名致单独跑6/1红,修正对照名为本批try_clone后7/0,未入提交;suite分段3197检非full基线3190加7(A450+450+450+1408,B426/0,尾13/0;全分段全绿无loopback环境红,a4首跑因540s外层超时杀在中途未完,单独重跑a4恢复1408/0全绿;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 017be266 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段212);语料478四模式1452份md5对段212 corpus-after逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段212逐字同,corpus-after.jsonl逐字节同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b/cf492840ed本轮原始即match)有效口径match348/timeout7同段212,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log251->252合并段只进一位末条stream213-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream213-evidence-20270101.jsonl 9行;残差:core无臂329名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream213-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段213已完工推回读头658e73a,本轮只收段214,自盘点定族承sa_std_net_tcp_listener_ttl起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream214-net-arms-20270101.md 74f7263(盘点core_externs1217名core_batch_refs登记臂888名无臂329名含process_ext通用臂,选net十名+红探针+字节不变证明);基线658e73a tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 listener_ttl 9294e584 55184B/stream_deferaccept 52d33b3f 55210B/stream_from_raw_fd fdcec1ef 55752B/stream_keepalive e2ecb06c 55202B/stream_linger c04279ae 55346B/stream_local_addr fe00b7bf 57430B/stream_nodelay b4612a8d 55194B/stream_peek e80d7664 56352B/stream_peer_addr 59474950 57530B/stream_quickack 3bb15e3c 55198B;10名合源aligned777 uncovered1(仅sa_std_net_tcp_listener_ttl一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C66309B md5 0ab71228d643f2ca771e8497f25adafc;实施ea944fc:core_batch_refs sa_std_net_tcp_listener_try_clone臂后加10臂(guard镜像emit_core:linger n>=3 peek n>=4余8名n>=2,ttl/deferaccept/keepalive/linger/nodelay/quickack经sa_cx_net_opt_get_arm,stream_from_raw_fd经sa_cx_net_from_raw_fd,stream_local_addr经sa_cx_net_local_addr,peek经sa_cx_net_stream_peek_std,peer_addr经sa_cx_net_peer_addr;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948(linger6949 peek6950),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6996 C md5同基线0ab71228 66309B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂888->898(简单臂881+特殊臂10+条件臂5+三引用臂2),无臂残余319名,其后首名sa_std_net_tcp_stream_read;pin 6f72a60 blocklist214 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2437-2443跑7/0首版即绿decl对照名本批末名quickack未误取旧段名,A4含7名全ok),红验:新pin对基线emit_c(658e73a)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1415/0全绿);suite分段3204检非full基线3197加7(A450+450+450+1415,B426/0,尾13/0;全分段全绿无loopback环境红,a1首跑被服务重启打断test文件留变体态已从HEAD恢复重跑450/0;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 5e2d16c9 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段213);语料478四模式对段213 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段213逐字同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b/cf492840ed本轮原始即match)有效口径match348/timeout7同段213,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log252->253合并段只进一位末条stream214-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream214-evidence-20270101.jsonl 9行;残差:core无臂319名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream214-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段214已完工推回读头fb5f07c,本轮只收段215,自盘点定族承sa_std_net_tcp_stream_read起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream215-net-arms-20270101.md f155d80(盘点core_externs1217名core_batch_refs登记臂898名无臂319名含process_ext通用臂,选net十名+红探针+字节不变证明);基线fb5f07c tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 stream_read 9eac9611 56749B/stream_read_timeout 8cc5e9a9 55207B/stream_read_vectored 2204637a 59803B/stream_recv_buffer_size fdf8278f 55220B/stream_send_buffer_size 518cc3c2 55220B/stream_send_file 0463f4eb 56413B/stream_set_deferaccept 631fd08c 28385B/stream_set_keepalive b05ff479 28377B/stream_set_keepalive_params 03575af0 28706B/stream_set_linger 7f7e08e9 28525B;10名合源aligned777 uncovered1(仅sa_std_net_tcp_stream_read一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C69235B md5 c016d78d1426c43dc31f3fd5eee84a89;实施d081c6f:core_batch_refs sa_std_net_tcp_stream_quickack臂后加10臂(guard镜像emit_core:read/read_vectored/set_keepalive_params n>=4 send_file n>=6 set_linger n>=3余5名n>=2,read经sa_cx_net_stream_read,read_timeout/recv_buffer_size/send_buffer_size经sa_cx_net_opt_get_arm,read_vectored经sa_cx_net_vectored,send_file经sa_cx_net_send_file,set_deferaccept/set_keepalive/set_keepalive_params/set_linger经sa_cx_net_opt_set_arm;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948(read/read_vectored/set_keepalive_params6950 send_file6952 set_linger6949),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7004 C md5同基线c016d78d 69235B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂898->908(简单臂891+特殊臂10+条件臂5+三引用臂2),无臂残余309名,其后首名sa_std_net_tcp_stream_set_nodelay;pin 81953df blocklist215 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2444-2450跑7/0,首版decl对照名误取旧段quickack致6/1红,修正为本批末名set_linger后7/0,A4含7名全ok),红验:新pin对基线emit_c(fb5f07c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1422/0全绿);suite分段3211检非full基线3204加7(A450+450+450+1422,B426/0,尾13/0;a2 core_http_client loopback红449/1两次同md5,基线单跑533同红证明环境性,其余全绿;suite a整跑被570s上限截断test文件留变体态已从HEAD恢复分跑a3/a4;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 a58ee99f b c6cf2b7d tail e8e34230,a1/a3/b/tail同段214);语料478四模式对段214 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同,corpus log除elapsed外与段214逐字同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,cf492840ed本轮原始即match)有效口径match348/timeout7同段214,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log253->254合并段只进一位末条stream215-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream215-evidence-20270101.jsonl 9行;残差:core无臂309名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream215-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段215已完工推回读头3985d3d,本轮只收段216,自盘点定族承sa_std_net_tcp_stream_set_nodelay起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream216-net-arms-20270101.md 0696302(盘点core_externs1217名core_batch_refs登记臂908名无臂309名含process_ext通用臂,选net十名+红探针+字节不变证明);基线3985d3d tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 stream_set_nodelay f5266f06 28369B/stream_set_nonblocking c832f204 27735B/stream_set_quickack da307268 28373B/stream_set_read_timeout 02b39ff8 28382B/stream_set_recv_buffer_size eb054dfa 28395B/stream_set_send_buffer_size 0ee36dd5 28395B/stream_set_ttl 1a9e48c4 28353B/stream_set_write_timeout 7dcf2787 28385B/stream_take_error 438715c3 55196B/stream_try_clone 23a1b031 56193B;10名合源aligned777 uncovered1(仅sa_std_net_tcp_stream_set_nodelay一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C62435B md5 90c04e4a4541cd28f7ad5ec98e6e7aab;实施724b493:core_batch_refs sa_std_net_tcp_stream_set_linger臂后加10臂(guard全n>=2镜像emit_core,set_nodelay/set_quickack/set_read_timeout/set_recv_buffer_size/set_send_buffer_size/set_ttl/set_write_timeout经sa_cx_net_opt_set_arm,set_nonblocking经sa_cx_net_set_nonblocking,take_error经sa_cx_net_take_error,try_clone经sa_cx_net_try_clone;10名单helper,无空引用无条件引用无status,10名均不在provider名单,9名不在override名单逐名带引号恰3处,set_nonblocking在stream145_override_externs名单带引号5处照既有override名先例登记core helper臂override形状不动),lib/emit_c.ml +55行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6993 C md5同基线90c04e4a 62435B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂908->918(简单臂901+特殊臂10+条件臂5+三引用臂2),无臂残余299名,其后首名sa_std_net_tcp_stream_ttl;pin 069ea74 blocklist216 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2451-2457跑7/0首版即绿decl对照名取本批末名try_clone,A4含7名全ok),红验:新pin对基线emit_c(3985d3d)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1429/0全绿);suite分段3218检非full基线3211加7(A450+450+450+1429,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 81f48542 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段215);语料478四模式对段215 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,cf492840ed本轮原始即match)有效口径match348/timeout7同段215,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log254->255合并段只进一位末条stream216-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream216-evidence-20270102.jsonl 9行;残差:core无臂299名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream216-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段216已完工推回读头405eb40,本轮只收段217,自盘点定族承sa_std_net_tcp_stream_ttl起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream217-net-arms-20270102.md 18364df(盘点core_externs1217名core_batch_refs登记臂918名无臂299名含process_ext通用臂,选net十名+红探针+字节不变证明);基线405eb40 tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 stream_ttl 50cdcdda 55178B/stream_write_timeout 6e4cb8e7 55210B/stream_write_vectored c1bbdf2f 59806B/to_socket_addr_list 66966d53 62037B/udp_bind 313198e9 62854B/udp_broadcast 21c21bc3 55177B/udp_connect add130c8 52818B/udp_connect_addr 798bedd8 29054B/udp_from_raw_fd 347b273d 55731B/udp_join_multicast_v4 b446aeeb 26320B;10名合源aligned777 uncovered1(仅sa_std_net_tcp_stream_ttl一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C76621B md5 dfa2cd851377d152088ec8e803062f13;实施7b999c1:core_batch_refs sa_std_net_tcp_stream_try_clone臂后加10臂(guard镜像emit_core ttl/write_timeout/udp_broadcast n>=2经sa_cx_net_opt_get_arm,write_vectored n>=4经sa_cx_net_vectored,to_socket_addr_list n>=4经sa_cx_net_to_addr_list,udp_bind n>=4经sa_cx_net_udp_bind,udp_connect n>=4经sa_cx_net_udp_connect,udp_connect_addr n>=2经sa_cx_net_udp_connect_addr,udp_from_raw_fd n>=2经sa_cx_net_from_raw_fd,udp_join_multicast_v4 n>=0空引用emit_core无guard恒0;9名单helper+1空引用,无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +53行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6945-6950随guard,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6998 C md5同基线dfa2cd85 76621B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂918->928(简单臂911+特殊臂10+条件臂5+三引用臂2),无臂残余289名,其后首名sa_std_net_udp_join_multicast_v6;pin f14f53e blocklist217 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2458-2464跑7/0首版即绿decl对照名取本批末名join_multicast_v4,A4含7名全ok),红验:新pin对基线emit_c(405eb40)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1436/0全绿);suite分段3225检非full基线3218加7(A450+450+450+1436,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 f502503a b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段216);语料478四模式对段216 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段216,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log255->256合并段只进一位末条stream217-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream217-evidence-20270102.jsonl 9行;残差:core无臂289名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream217-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段217已完工推回读头ea6d54c,本轮只收段218,自盘点定族承sa_std_net_udp_join_multicast_v6起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream218-net-arms-20270102.md 7a2181c(盘点core_externs1217名core_batch_refs登记臂928名无臂289名含process_ext通用臂,选net十名+红探针+字节不变证明);基线ea6d54c tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 join_multicast_v6 1af40a2a 26320B/leave_multicast_v4 a65dca08 26323B/leave_multicast_v6 72bdefa3 26323B/local_addr 4b23345d 57409B/multicast_hops_v6 919002b4 55202B/multicast_if_v4 fedeff69 27441B/multicast_if_v6 4dbaf3cd 55015B/multicast_loop_v4 805cd4f8 55202B/multicast_loop_v6 558b41a6 55202B/multicast_ttl_v4 24372360 55198B;10名合源aligned777 uncovered1(仅sa_std_net_udp_join_multicast_v6一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C62505B md5 bbaff7ee1019cc2c01ec0755b18718b9;实施d8acfab:core_batch_refs sa_std_net_udp_join_multicast_v4臂后加10臂(guard镜像emit_core join_multicast_v6/leave_multicast_v4/leave_multicast_v6 n>=0空引用emit_core无guard恒0,local_addr n>=2经sa_cx_net_local_addr,multicast_hops_v6/multicast_loop_v4/multicast_loop_v6/multicast_ttl_v4 n>=2经sa_cx_net_opt_get_arm,multicast_if_v4 n>=2经sa_cx_net_udp_get_mif4,multicast_if_v6 n>=2经sa_cx_net_opt_get_u32_arm;7名单helper+3空引用,无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +54行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6945-6948随guard,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6984 C md5同基线bbaff7ee 62505B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂928->938(简单臂921+特殊臂10+条件臂5+三引用臂2),无臂残余279名,其后首名sa_std_net_udp_only_v6;pin 147cc54 blocklist218 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2465-2471跑7/0首版即绿decl对照名取本批末名multicast_ttl_v4,A4含7名全ok),红验:新pin对基线emit_c(ea6d54c)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1443/0全绿);suite分段3232检非full基线3225加7(A450+449/1+450+1443,B426/0,尾13/0,唯一红a2 emit_c core_http_client loopback已基线emit_c单跑533复现0/1环境性;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 f78e6b63 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段217);语料478四模式对段217 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段217,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log256->257合并段只进一位末条stream218-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream218-evidence-20270102.jsonl 9行;残差:core无臂279名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream218-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段219(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段218已完工推回读头0f3d110登记臂938残余279,本轮只收段219,自盘点定族承sa_std_net_udp_only_v6起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream219-net-arms-20270102.md b3b51b8(盘点core_externs1217名core_batch_refs登记臂938名无臂279名含process_ext通用臂,选net十名+红探针+字节不变证明);基线0f3d110 tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 only_v6 c5f020c9 55172B/peek 36e9114e 56151B/peek_from edcd53c1 58263B/peer_addr c66d83c7 57509B/read_timeout d3b7829d 55186B/recv ecded3fc 56151B/recv_buffer_size 55fcb5a4 55199B/recv_from 37c8f4c8 58263B/recv_from_vectored 2d1cee5e 68664B/recv_msg 27d56de4 59348B;10名合源aligned777 uncovered1(仅sa_std_net_udp_only_v6一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C80278B md5 5980fbf033fdf2256493d4a92b1bfddb;实施32a2949:core_batch_refs sa_std_net_udp_multicast_ttl_v4臂后加10臂(guard镜像emit_core only_v6/read_timeout/recv_buffer_size n>=2经sa_cx_net_opt_get_arm,peek/recv n>=4经sa_cx_net_udp_recv,peek_from/recv_from n>=5经sa_cx_net_udp_recv_from,peer_addr n>=2经sa_cx_net_peer_addr,recv_from_vectored n>=5经sa_cx_net_udp_vectored,recv_msg n>=9经sa_cx_net_udp_recv_msg;10名单helper,无条件引用无status,10名均不在provider/override名单逐名带引号恰3处,sa_std_net_udp_recv_from与held recvfrom非同名),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948-6955随guard,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7013 C md5同基线5980fbf0 80278B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂938->948(简单臂931+特殊臂10+条件臂5+三引用臂2),无臂残余269名,其后首名sa_std_net_udp_recv_multi;pin 03aa1d2 blocklist219 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2472-2478跑7/0首版即绿decl对照名取本批末名recv_msg,A4含7名全ok),红验:新pin对基线emit_c(0f3d110)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1450/0全绿);suite分段3239检基线3232加7(A450+450+450+1450,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;偏差:A段首跑外层560s超时截断a3,test文件已恢复后a3/a4分跑补齐,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 0b92c309 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段217/218绿版);语料478四模式对段218 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段218,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log257->258合并段只进一位末条stream219-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream219-evidence-20270102.jsonl 9行;残差:core无臂269名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream219-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段220(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段219已完工推回读头de827f1登记臂948残余269,本轮只收段220,自盘点定族承sa_std_net_udp_recv_multi起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream220-net-arms-20270102.md 0f1a346(盘点core_externs1217名core_batch_refs登记臂948名无臂269名含process_ext通用臂,选net十名+红探针+字节不变证明);基线de827f15093f95b0e4bf544a476f352f22df56d6 tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 recv_multi 4112b6a2 59059B/send 8f0b6277 54945B/send_buffer_size cacff30c 55199B/send_to ac859250 61686B/send_to_addr 44b03075 56746B/send_to_vectored ce40a1dd 68832B/send_vectored a6de8a0d 68563B/set_broadcast fac58af7 28352B/set_multicast_hops_v6 1614ecec 28377B/set_multicast_if_v4 bfb92f7e 27820B;10名合源aligned777 uncovered1(仅sa_std_net_udp_recv_multi一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C81118B md5 9dde3721159c0ee43374112e87f55b27;实施2418bcd:core_batch_refs sa_std_net_udp_recv_msg臂后加10臂(guard镜像emit_core recv_multi n>=8经sa_cx_net_udp_recv_multi,send n>=4经sa_cx_net_udp_send,send_buffer_size n>=2经sa_cx_net_opt_get_arm,send_to n>=7经sa_cx_net_udp_send_to,send_to_addr n>=5经sa_cx_net_udp_send_to_addr,send_to_vectored n>=7/send_vectored n>=4经sa_cx_net_udp_vectored,set_broadcast/set_multicast_hops_v6 n>=2经sa_cx_net_opt_set_arm,set_multicast_if_v4 n>=2经sa_cx_net_udp_set_mif4;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948-6954随guard,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7016 C md5同基线9dde3721 81118B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂948->958(简单臂941+特殊臂10+条件臂5+三引用臂2),无臂残余259名,其后首名sa_std_net_udp_set_multicast_if_v6;pin 4ff4bb8 blocklist220 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2479-2485跑7/0首版即绿decl对照名取本批末名set_multicast_if_v4,A4含7名全ok),红验:新pin对基线emit_c(de827f1)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1457/0全绿);suite分段3246检基线3239加7(A450+450+450+1457,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A段分a1/a2同跑,a3,a4分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 d5ae69b1 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段219绿版);语料478四模式对段219 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段219,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log258->259合并段只进一位末条stream220-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream220-evidence-20270102.jsonl 9行;残差:core无臂259名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream220-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段221(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段220已完工推回读头2fc6758登记臂958残余259,本轮只收段221,自盘点定族承sa_std_net_udp_set_multicast_if_v6起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream221-net-arms-20270102.md 25e2843(盘点core_externs1217名core_batch_refs登记臂958名无臂259名含process_ext通用臂,选net十名+红探针+字节不变证明);基线2fc67583354de02aad4bd7b2327ac86b4134d57c tracked干净;磁盘82G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 set_multicast_if_v6 3b1e06a0 28369B/set_multicast_loop_v4 942d964d 28377B/set_multicast_loop_v6 73eb811f 28377B/set_multicast_ttl_v4 50e98841 28373B/set_nonblocking ea123720 27714B/set_only_v6 1d416f43 28347B/set_read_timeout d47ba0df 28361B/set_recv_buffer_size 086bb74b 28374B/set_send_buffer_size 7eaf5a89 28374B/set_ttl 4e400a46 28332B;10名合源aligned777 uncovered1(仅sa_std_net_udp_set_multicast_if_v6一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C33097B md5 de3c6ca5100d988a9af6926794397aae;实施d601d56:core_batch_refs sa_std_net_udp_set_multicast_if_v4臂后加10臂(guard镜像emit_core全n>=2,set_multicast_if_v6/set_multicast_loop_v4/set_multicast_loop_v6/set_multicast_ttl_v4/set_only_v6/set_read_timeout/set_recv_buffer_size/set_send_buffer_size/set_ttl经sa_cx_net_opt_set_arm,set_nonblocking经sa_cx_net_set_nonblocking;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948全十名,C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6993 C md5同基线de3c6ca5 33097B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂958->968(简单臂951+特殊臂10+条件臂5+三引用臂2),无臂残余249名,其后首名sa_std_net_udp_set_write_timeout;pin 9421d03 blocklist221 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2486-2492跑7/0首版即绿decl对照名取本批末名set_ttl,A4含7名全ok),红验:新pin对基线emit_c(2fc6758)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1464/0全绿);suite分段3253检基线3246加7(A450+450+450+1464,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A段分a1/a2同跑,a3,a4分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 feb84606 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段220绿版);语料478四模式对段220 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段220,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log259->260合并段只进一位末条stream221-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream221-evidence-20270102.jsonl 9行;残差:core无臂249名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream221-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段222(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段221已完工推回读头6947bd6登记臂968残余249,本轮只收段222,自盘点定族承sa_std_net_udp_set_write_timeout起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream222-net-arms-20270102.md 9e4cdcd(盘点core_externs1217名core_batch_refs登记臂968名无臂249名含process_ext通用臂,选net十名+红探针+字节不变证明);基线6947bd670b4265ca4e274605e5e55ec42c196ffb tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 set_write_timeout d5bdd4ca 28364B/take_error fd06c1fd 55175B/try_clone 86b8f9e8 56172B/ttl 1f9530f0 55157B/write_timeout a16c1bc8 55189B/unix_accept f2276620 58597B/accept_addr f7eba758 58698B/addr_from_abstract_name 81cdcb82 56661B/addr_from_pathname 52f367e6 56646B/connect_addr f90decb3 58112B;10名合源aligned777 uncovered1(仅sa_std_net_udp_set_write_timeout一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C68731B md5 63f3ab68144f667cf46a657dee91d273;实施c63c3a4:core_batch_refs sa_std_net_udp_set_ttl臂后加10臂(guard镜像emit_core set_write_timeout/take_error/try_clone/ttl/write_timeout/unix_accept/connect_addr n>=2,accept_addr/addr_from_abstract_name/addr_from_pathname n>=3;set_write_timeout经sa_cx_net_opt_set_arm,take_error经sa_cx_net_take_error,try_clone经sa_cx_net_try_clone,ttl/write_timeout经sa_cx_net_opt_get_arm,unix_accept/accept_addr经sa_cx_net_unix_accept,addr_from两名经sa_cx_net_unix_addr_from,connect_addr经sa_cx_net_unix_connect_addr;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948(n>=2名)/6949(n>=3名),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6996 C md5同基线63f3ab68 68731B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂968->978(简单臂961+特殊臂10+条件臂5+三引用臂2),无臂残余239名,其后首名sa_std_net_unix_datagram_bind;pin 6ca79c2 blocklist222 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2493-2499跑7/0首版即绿decl对照名取本批末名connect_addr,A4含7名全ok),红验:新pin对基线emit_c(6947bd6)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1471/0全绿);suite分段3260检基线3253加7(A450+450+450+1471,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A段分a1/a2同跑,a3,a4分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 0c610292 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段221绿版);语料478四模式对段221 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0,单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/timeout7同段221,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log260->261合并段只进一位末条stream222-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream222-evidence-20270102.jsonl 9行;残差:core无臂239名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream222-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段223(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段222已完工推回读头425fb8a登记臂978残余239,本轮只收段223,自盘点定族承sa_std_net_unix_datagram_bind起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream223-net-arms-20270102.md 4f160dd(盘点core_externs1217名core_batch_refs登记臂978名无臂239名含process_ext通用臂,选net十名+红探针+字节不变证明);基线425fb8a95504ef6a0ffbfb1b3094e035437fd9e9 tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 bind a6c5661e 58367B/bind_addr 82436022 58107B/connect 9c629e8d 48764B/connect_addr 2e2febf0 29805B/from_raw_fd 321436d3 55761B/local_addr 97d4c642 57645B/pair 38385413 55791B/passcred 3b43299f 55207B/peek_from 1c5bfb59 57518B/peer_addr 1d7c2b0a 57638B;10名合源aligned777 uncovered1(仅sa_std_net_unix_datagram_bind一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C71087B md5 323599ddcdfaae5958da3a4073bdf7b9;实施8b02dcf:core_batch_refs sa_std_net_unix_connect_addr臂后加10臂(guard镜像emit_core bind/connect n>=3,bind_addr/connect_addr/from_raw_fd/local_addr/pair/passcred/peer_addr n>=2,peek_from n>=5;bind经sa_cx_net_unix_datagram_bind_path,bind_addr经sa_cx_net_unix_datagram_bind_addr,connect经sa_cx_net_unix_datagram_connect,connect_addr经sa_cx_net_unix_datagram_connect_addr,from_raw_fd经sa_cx_net_from_raw_fd,local_addr经sa_cx_net_unix_local_addr,pair经sa_cx_net_unix_pair,passcred经sa_cx_net_opt_get_arm,peek_from经sa_cx_net_unix_datagram_recv_from,peer_addr经sa_cx_net_unix_peer_addr;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948(n>=2名)/6949(n>=3名)/6951(peek_from n>=5),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6998 C md5同基线323599dd 71087B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂978->988(简单臂971+特殊臂10+条件臂5+三引用臂2),无臂残余229名,其后首名sa_std_net_unix_datagram_peer_cred;pin 92f11bb blocklist223 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2500-2506跑7/0 decl对照名取本批末名peer_addr(首版误取旧名connect_addr致decl红,修正后绿),A4含7名全ok),红验:新pin对基线emit_c(425fb8a)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1478/0全绿);suite分段3267检基线3260加7(A450+450+450+1478,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A段分a1/a2同跑,a3,a4分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 e4de62c7 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段222绿版);语料478四模式对段222 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段222,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log261->262合并段只进一位末条stream223-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream223-evidence-20270102.jsonl 9行;残差:core无臂229名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream223-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段224(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段223已完工推回读头2226662登记臂988残余229,本轮只收段224,自盘点定族承sa_std_net_unix_datagram_peer_cred起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream224-net-arms-20270102.md f3a101b(盘点core_externs1217名core_batch_refs登记臂988名无臂229名含process_ext通用臂,选net十名+红探针+字节不变证明);基线2226662e731d7bf9dd4c2af1c4050ef2a4b407aa tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 peer_cred b112d4ee 54978B/recv_from bff9fb7e 57518B/send_to 25f41835 57195B/send_to_addr d2ac7488 57010B/set_mark fb73254b 28366B/set_passcred 534c21bf 28382B/shutdown eaf1907a 27577B/try_clone 77b6ba1b 56202B/unbound 4b86498d 55452B/listen_addr 95d0601e 58129B;10名合源aligned777 uncovered1(仅sa_std_net_unix_datagram_peer_cred一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C71757B md5 7b327355bba65727328cb2f08d7a1080;实施d0a6041:core_batch_refs sa_std_net_unix_datagram_peer_addr臂后加10臂(guard镜像emit_core unbound n>=1,set_mark/set_passcred/shutdown/try_clone/listen_addr n>=2,peer_cred n>=4,recv_from/send_to_addr n>=5,send_to n>=6;peer_cred经sa_cx_net_unix_peer_cred,recv_from经sa_cx_net_unix_datagram_recv_from,send_to经sa_cx_net_unix_datagram_send_to,send_to_addr经sa_cx_net_unix_datagram_send_to_addr,set_mark/set_passcred经sa_cx_net_opt_set_arm,shutdown经sa_cx_net_unix_datagram_shutdown,try_clone经sa_cx_net_try_clone,unbound经sa_cx_net_unix_datagram_unbound,listen_addr经sa_cx_net_unix_listen_addr;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6947(unbound)/6948(n>=2名)/6950(peer_cred)/6951(n>=5名)/6952(send_to),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges7004 C md5同基线7b327355 71757B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂988->998(简单臂981+特殊臂10+条件臂5+三引用臂2),无臂残余219名,其后首名sa_std_net_unix_listener_from_raw_fd;pin a751ffd blocklist224 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2507-2513跑7/0 decl对照名取本批末名listen_addr首版取对,A4含7名全ok),红验:新pin对基线emit_c(2226662)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1485/0全绿);suite分段3274检基线3267加7(A450+450+450+1485,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A段分a1/a2同跑,a3,a4分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 503325ae b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段223绿版);语料478四模式对段223 corpus-after.jsonl逐字节同字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段223,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log262->263合并段只进一位末条stream224-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream224-evidence-20270102.jsonl 9行;残差:core无臂219名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream224-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net十小族合并10名登记臂段225(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段224已完工推回读头b4ccad6登记臂998残余219,本轮只收段225,自盘点定族承sa_std_net_unix_listener_from_raw_fd起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂16名不碰,不发relay):DESIGN-ruili-c-stream225-net-arms-20270102.md 5fe20c7(盘点core_externs1217名core_batch_refs登记臂998名无臂219名含process_ext通用臂,选net十名+红探针+字节不变证明);基线b4ccad6d73816253210d393c95e3dd2a78e2771d tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,十名同形aligned777 families15 declared437 named456 unnamed321 ref_edges6943,C md5 listener_from_raw_fd 3b366c85 55761B/listener_local_addr 482905d9 57645B/listener_try_clone 3ed7dc5d 56202B/pair 2bbb2901 55764B/stream_from_raw_fd 7d7d2152 55755B/stream_local_addr d0abc970 57639B/stream_passcred cc08e727 55201B/stream_peer_addr 49f96653 57632B/stream_peer_cred 388a40f4 54972B/stream_set_mark 7f714b7f 28360B;10名合源aligned777 uncovered1(仅sa_std_net_unix_listener_from_raw_fd一条untagged,连续body细块记账不按10冒称)families15 declared437 named456 unnamed321 ref_edges6943 C66777B md5 5673183614ae6315cb4f3a7b7f754931;实施cbab01d:core_batch_refs sa_std_net_unix_listen_addr臂后加10臂(guard镜像emit_core peer_cred n>=4,其余9名n>=2;listener/stream from_raw_fd经sa_cx_net_from_raw_fd,listener/stream local_addr经sa_cx_net_unix_local_addr,listener_try_clone经sa_cx_net_try_clone,pair经sa_cx_net_unix_pair,stream_passcred经sa_cx_net_opt_get_arm,stream_peer_addr经sa_cx_net_unix_peer_addr,stream_peer_cred经sa_cx_net_unix_peer_cred,stream_set_mark经sa_cx_net_opt_set_arm;10名单helper,无空引用无条件引用无status,10名均不在provider/override名单逐名带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned778 families16 declared438 named457 unnamed321 ref_edges6948(n>=2名)/6950(peer_cred),C md5逐名同基线;合源aligned787 uncovered0 families25 declared447 named466 unnamed321 ref_edges6995 C md5同基线56731836 66777B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂998->1008(简单臂991+特殊臂10+条件臂5+三引用臂2),无臂残余209名,其后首名sa_std_net_unix_stream_set_passcred;pin 17cf479 blocklist225 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2514-2520跑7/0 decl对照名取本批末名stream_set_mark,family_covers ws_prefix=2在源序首名listener_from_raw_fd首版误置peer_cred致6/1修正后7/0,A4含7名全ok),红验:新pin对基线emit_c(b4ccad6)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1492/0全绿);suite分段3281检基线3274加7(A450+449+1红+450+1492,B426/0,尾13/0,3280过1红:a2 emit_c core_http_client loopback环境红,基线emit_c单跑范围533复现0/1同FAIL;A首跑timeout570在a3截断后a3/a4分跑补齐,a4首跑被服务重启打断后重跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 c927b9bb a3 234c347d a4 66b1d682 b c6cf2b7d tail e8e34230);语料478四模式对段224 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段224,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log263->264合并段只进一位末条stream225-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream225-evidence-20270102.jsonl 9行;残差:core无臂209名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream225-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "net/process十小族合并10名登记臂段226(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段225已完工推回读头79a6c18登记臂1008残余209,本轮只收段226,自盘点定族承sa_std_net_unix_stream_set_passcred起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂15名不碰(exec_command_ext为emit_core显式臂非通用臂),不发relay):DESIGN-ruili-c-stream226-net-process-arms-20270102.md a546841(盘点core_externs1217名core_batch_refs登记臂1008名无臂209名,选net/process十名+红探针+字节不变证明);基线79a6c1887cd7b69a1b95d1672aff82975e40660f tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,net两名aligned777 families15 declared437 named456 unnamed321 ref_edges6943,println aligned226 families10 declared143 named159 unnamed67 ref_edges787,process七名aligned843 families14 declared458 named477 unnamed366 ref_edges7120,C md5 set_passcred 4356cfa1 28376B/try_clone d69e4892 56196B/println 58c891e7 8694B/abort 2c16c393 27915B/exec_capture 0cf243ca 72718B/exec_capture_cwd 70635940 72895B/exec_command_ext 954ddce6 74202B/exit_status_code 44b8594c 28675B/exit_status_continued 37cc89b0 28690B/exit_status_core_dumped e56c4ee7 28696B;10名合源aligned851 uncovered1(仅sa_std_net_unix_stream_set_passcred一条untagged,连续body细块记账不按10冒称)families16 declared461 named480 unnamed371 ref_edges7128 C83350B md5 eba2a48cc6a96f316b93ae8abed110d8;实施737dfe0:core_batch_refs sa_std_net_unix_stream_set_mark臂后加10臂(guard镜像emit_core abort n>=0,exit_status三名n>=1,set_passcred/try_clone/println n>=2,exec_capture n>=5,exec_capture_cwd n>=7,exec_command_ext n>=21;set_passcred经sa_cx_net_opt_set_arm,try_clone经sa_cx_net_try_clone,println空引用内联fwrite/putchar/fflush,abort经sa_cx_proc_abort,exec_capture/exec_capture_cwd/exec_command_ext经sa_cx_proc_arm,exit_status三名经sa_cx_proc_status_field;9名单helper+1空引用,无条件引用无status,10名均不在provider/override名单,9名带引号恰3处println恰2处不在probe_externs),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 net aligned778 families16 declared438 named457 unnamed321 ref_edges6948,println aligned227 families11 declared144 named160 unnamed67 ref_edges791,process aligned844 families15 declared459 named478 unnamed366 ref_edges7123(abort)/7124(exit_status三名)/7128(exec_capture)/7130(exec_capture_cwd)/7144(exec_command_ext),C md5逐名同基线;合源aligned861 uncovered0 families26 declared471 named490 unnamed371 ref_edges7199 C md5同基线eba2a48c 83350B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1008->1018(简单臂1001+特殊臂10+条件臂5+三引用臂2),无臂残余199名,其后首名sa_std_process_exit_status_signal;pin d6c70cf blocklist226 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2521-2527跑7/0首版即绿 decl对照名取本批末名exit_status_core_dumped,family_covers ws_prefix=2在源序首名set_passcred,A4含7名全ok),红验:新pin对基线emit_c(79a6c18)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1499/0全绿);suite分段3288检基线3281加7(A450+450+450+1499,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 f053883d b c6cf2b7d tail e8e34230,a1/a3/b/tail同段225绿版,a2同段224绿版);语料478四模式对段225 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段225,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合net/process十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log264->265合并段只进一位末条stream226-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream226-evidence-20270102.jsonl 9行;残差:core无臂199名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream226-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "process十小族合并10名登记臂段227(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段226已完工推回读头2e286f5登记臂1018残余199,本轮只收段227,自盘点定族承sa_std_process_exit_status_signal起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差/process_ext通用臂15名不碰,不发relay):DESIGN-ruili-c-stream227-process-arms-20270102.md 3495962(盘点core_externs1217名core_batch_refs登记臂1018名无臂199名,选process十名+红探针+字节不变证明);基线2e286f513c44bd7c2300b818051d87df0525b4e4 tracked干净;磁盘81G;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned843 families14 declared458 named477 unnamed366 ref_edges7120,C md5 exit_status_signal 88ce377c 28681B/exit_status_stopped_signal ccb57d23 28705B/group_id eba5530d 27857B/into_pidfd b64aba9e 57205B/kill 32558882 30828B/kill_process_group ab09bf82 30870B/parent_id 124ae84b 27860B/pidfd 226abe4d 57190B/read_stderr 8e4e33c7 57893B/read_stdout a9d29ed9 57893B;10名合源aligned843 uncovered1(仅sa_std_process_exit_status_signal一条untagged,连续body细块记账不按10冒称)families14 declared458 named477 unnamed366 ref_edges7120 C66938B md5 6faa8bf075dadadfe0ff821c30e57519;实施57a57fe:core_batch_refs sa_std_process_exit_status_core_dumped臂后加10臂(guard镜像emit_core group_id/parent_id n>=0,exit_status两名/kill两名 n>=1,into_pidfd/pidfd n>=2,read_stderr/read_stdout n>=4;exit_status两名经sa_cx_proc_status_field,group_id/parent_id经sa_cx_proc_id_field,into_pidfd/pidfd经sa_cx_proc_pidfd,kill两名经sa_cx_proc_signal,read两名经sa_cx_proc_read_pipe;10名单helper,无条件引用无status,10名均不在provider/override名单,带引号恰3处),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned844 families15 declared459 named478 unnamed366 ref_edges7123(group_id/parent_id)/7124(exit_status两名/kill两名)/7125(into_pidfd/pidfd)/7127(read两名),C md5逐名同基线;合源aligned853 uncovered0 families24 declared468 named487 unnamed366 ref_edges7166 C md5同基线6faa8bf0 66938B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1018->1028(简单臂1011+特殊臂10+条件臂5+三引用臂2),无臂残余189名,其后首名sa_std_process_run;pin dc9faff blocklist227 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2528-2534跑7/0首版即绿 decl对照名取本批末名read_stdout,family_covers ws_prefix=2在源序首名exit_status_signal,A4含7名全ok),红验:新pin对基线emit_c(2e286f5)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1506/0全绿);suite分段3295检基线3288加7(A450+450+450+1506,B426/0,尾13/0,全绿无环境红,a2 core_http_client本轮450/0未现loopback红故无基线复现需求;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;偏差:A整跑560s外层超时截断于a3中途、a4首跑遭runtime重启中断,均恢复tracked后分跑补齐,日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 7d61664b b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段226绿版);语料478四模式对段226 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0,单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/timeout7同段226,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合process十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log265->266合并段只进一位末条stream227-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream227-evidence-20270102.jsonl 9行;残差:core无臂189名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream227-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "process十小族合并10名登记臂段228(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段227已完工推回读头0f3b2e1登记臂1028残余189,本轮只收段228,自盘点定族承sa_std_process_run起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream228-process-arms-20270102.md 2326d8f(盘点core_externs1217名core_batch_refs登记臂1028名无臂189名,选process十名+红探针+字节不变证明);基线0f3b2e1c82ee69f500de6c99ecd28921d5df01bd tracked干净;磁盘81G;特殊情形:5名run_command_ext*属process_ext通用臂15名emit_core无显式臂经proc_ext_call通用派生(58610行起63331行兜底),本段只加登记臂不改通用发射,guard由out_i+1派生;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned843 families14 declared458 named477 unnamed366 ref_edges7120,C md5 run 0c006449 72535B/run_command_ext e150d8b0 73370B/_chroot ee8d5dac 73659B/_groups 4a3a6759 73659B/_pidfd 3eaeac3d 73485B/_uid_gid e5a62c18 73768B/run_cwd 17ad11e6 72712B/send_process_group_signal ba8783cf 30978B/spawn_bidi 7651ee91 72790B/spawn_bidi_cwd 13f1b720 72967B;10名合源aligned843 uncovered1(仅sa_std_process_run一条untagged,连续body细块记账不按10冒称)families14 declared458 named477 unnamed366 ref_edges7120 C85848B md5 8e0d2e4e2a7278f7ad5130efef5e0176;实施c4706cf:core_batch_refs sa_std_process_read_stdout臂后加10臂(guard镜像emit_core/proc_ext_call run n>=3,run_command_ext n>=12,_chroot/_groups n>=15,_pidfd n>=13,_uid_gid n>=16,run_cwd n>=5,send_process_group_signal n>=2,spawn_bidi n>=6,spawn_bidi_cwd n>=8;9名经sa_cx_proc_arm,send_process_group_signal经sa_cx_proc_signal;10名单helper,无条件引用无status,10名均不在provider/override名单,显式臂5名带引号恰3处通用臂5名恰2处),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned844 families15 declared459 named478 unnamed366 ref_edges7126/7135/7138/7138/7136/7139/7128/7125/7129/7131,C md5逐名同基线;合源aligned853 uncovered0 families24 declared468 named487 unnamed366 ref_edges7245 C md5同基线8e0d2e4e 85848B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1028->1038(简单臂1021+特殊臂10+条件臂5+三引用臂2),无臂残余179名,其后首名sa_std_process_spawn_command_ext;pin 9ee1573 blocklist228 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2535-2541跑7/0首版即绿 decl对照名取本批末名spawn_bidi_cwd,family_covers ws_prefix=2在源序首名run,A4含7名全ok),红验:新pin对基线emit_c(0f3b2e1)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1513/0全绿);suite分段3302检基线3295加7,3301过1红(A450+449+450+1513,B426/0,尾13/0;唯一红a2 emit_c core_http_client,基线emit_c a2复现同449/1同名FAIL环境loopback非回归;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a3 234c347d a4 fe8bc655 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段227绿版,a2基线复现日志md5 c927b9bb);语料478四模式对段227 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch1/emit_reject115/match_stub5/stub_surface3/timeout10,silent1,mismatch例446265cfa5为共享/tmp/ocaml_sci_scanf_c_probe探针文件并行竞态,单跑3次interp/C rc0 stdout同md5 fea1f6af解决;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/mismatch0/timeout7同段227,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合process十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log266->267合并段只进一位末条stream228-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream228-evidence-20270102.jsonl 9行;残差:core无臂179名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream228-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "process十小族合并10名登记臂段229(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段228已完工推回读头eb9685b登记臂1038残余179,本轮只收段229,自盘点定族承sa_std_process_spawn_command_ext起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream229-process-arms-20270102.md a94e10f(盘点core_externs1217名core_batch_refs登记臂1038名无臂179名,选process十名+红探针+字节不变证明);基线eb9685ba40dccf74f8aa0b1f481daba43a447ffa tracked干净;磁盘80G;特殊情形:8名spawn_command_ext*/spawn_stream_command_ext*属process_ext通用臂15名emit_core无显式臂经proc_ext_call通用派生(58662行起63383行兜底,guard恒n>=out_i+1,spawn_stream kind finish2 outs三个guard公式不变),本段只加登记臂不改通用发射,guard由out_i+1派生;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned843 families14 declared458 named477 unnamed366 ref_edges7120,C md5 spawn_command_ext 3533aaf5 73376B/_chroot 3dd560bb 73665B/_groups caf12c94 73665B/_pidfd 7d3e8105 73491B/_uid_gid f1e04605 73774B/spawn_cwd e79a3958 72718B/spawn_stream 48dde59f 72718B/spawn_stream_command_ext 669f632e 73429B/_chroot 975d4697 73718B/_groups a9e7f748 73718B;10名合源aligned843 uncovered1(仅sa_std_process_spawn_command_ext一条untagged,连续body细块记账不按10冒称)families14 declared458 named477 unnamed366 ref_edges7120 C87130B md5 e7550e7f1bcce67f687a43802c034055;实施58270d2:core_batch_refs sa_std_process_spawn_bidi_cwd臂后加10臂(guard镜像emit_core/proc_ext_call spawn_command_ext n>=12,_chroot/_groups n>=15,_pidfd n>=13,_uid_gid n>=16,spawn_cwd n>=5,spawn_stream n>=5,spawn_stream_command_ext n>=12,_chroot/_groups n>=15;10名全经sa_cx_proc_arm;10名单helper,无条件引用无status,10名均不在provider/override名单,显式臂2名带引号恰3处通用臂8名恰2处),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 aligned844 families15 declared459 named478 unnamed366 ref_edges7135/7138/7138/7136/7139/7128/7128/7135/7138/7138,C md5逐名同基线;合源aligned853 uncovered0 families24 declared468 named487 unnamed366 ref_edges7273 C md5同基线e7550e7f 87130B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1038->1048(简单臂1031+特殊臂10+条件臂5+三引用臂2),无臂残余169名,其后首名sa_std_process_spawn_stream_command_ext_pidfd;pin 986cf41 blocklist229 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2542-2548跑7/0首版即绿 decl对照名取本批末名spawn_stream_command_ext_groups guard+3=18参,family_covers ws_prefix=2在源序首名spawn_command_ext,A4含7名全ok),红验:新pin对基线emit_c(eb9685b)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1520/0全绿);suite分段3309检基线3302加7,3308过1红(A450+449+450+1520,B426/0,尾13/0;唯一红a2 emit_c core_http_client,基线emit_c a2复现同449/1同名FAIL且日志md5同c927b9bb环境loopback非回归;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a3 234c347d a4 1d2c2acd b c6cf2b7d tail e8e34230,a1/a3/b/tail同段228绿版);语料478四模式对段228 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/mismatch0/timeout7同段228,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合process十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log267->268合并段只进一位末条stream229-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream229-evidence-20270102.jsonl 9行;残差:core无臂169名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream229-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "process/quic十小族合并10名登记臂段230(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段229已完工推回读头4167da6登记臂1048残余169,本轮只收段230,自盘点定族承sa_std_process_spawn_stream_command_ext_pidfd起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream230-process-quic-arms-20270102.md 55a08ce(盘点core_externs1217名core_batch_refs登记臂1048名无臂169名,选process/quic十名+红探针+字节不变证明);基线4167da60c5ad9d9c1e4bf8d417b13ba62639ee8f tracked干净;磁盘80G;特殊情形:2名spawn_stream_command_ext_pidfd/_uid_gid属process_ext通用臂15名emit_core无显式臂经proc_ext_call通用派生(58714行起,guard恒n>=out_i+1,spawn_stream kind finish2 outs三个guard公式不变),本段只加登记臂不改通用发射,guard由out_i+1派生,此二名登记后process_ext通用臂15名全部登记闭合;红探针:逐名单源minim基线uncovered1 untagged逐名,process8名同形aligned843 families14 declared458 named477 unnamed366 ref_edges7120,quic2名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,C md5 spawn_stream_command_ext_pidfd 6ea611bd 73544B/_uid_gid 0f6b4d1a 73827B/spawn_stream_cwd 8001b5cf 72895B/try_wait 0bbe32ca 57326B/try_wait_raw b43fc340 57338B/user_id 1d86874f 27854B/wait 63535bb3 57081B/wait_raw bb9d22f0 57093B/quic_buffer_data 80a287e8 21684B/quic_buffer_free 7578c239 18875B;10名合源aligned906 uncovered1(仅sa_std_process_spawn_stream_command_ext_pidfd一条untagged,连续body细块记账不按10冒称)families16 declared515 named535 unnamed371 ref_edges7357 C92673B md5 9fd4b47d1def18be458dfbd5ed6db23e;实施25b72d1:core_batch_refs sa_std_process_spawn_stream_command_ext_groups臂后加10臂(guard镜像emit_core/proc_ext_call spawn_stream_command_ext_pidfd n>=13,_uid_gid n>=16,spawn_stream_cwd n>=7,try_wait/try_wait_raw n>=3,user_id n>=0,wait/wait_raw n>=2,quic_buffer_data/free n>=1;3名经sa_cx_proc_arm,try_wait二名经sa_cx_proc_try_wait_arm,user_id经sa_cx_proc_id_field,wait二名经sa_cx_proc_wait,quic二名经sa_cx_probe_data/free;10名单helper,无条件引用无status,10名均不在provider/override名单,显式臂8名带引号恰3处通用臂2名恰2处),lib/emit_c.ml +52行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 process8名aligned844 families15 declared459 named478 unnamed366 ref_edges7136/7139/7130/7126/7126/7123/7125/7125,quic2名aligned292 families14 declared203 named220 unnamed72 ref_edges1033/1033,C md5逐名同基线;合源aligned916 uncovered0 families26 declared525 named545 unnamed371 ref_edges7435 C md5同基线9fd4b47d 92673B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1048->1058(简单臂1041+特殊臂10+条件臂5+三引用臂2),无臂残余159名,其后首名sa_std_quic_buffer_len;pin 7febc85 blocklist230 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2549-2555跑7/0 decl对照名取本批末名quic_buffer_free guard+3=4参,family_covers ws_prefix=2在源序首名spawn_stream_command_ext_pidfd,A4含7名全ok;首版pin生成名替换误伤三名致2红,修正生成后7/0,如实登记),红验:新pin对基线emit_c(4167da6)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1527/0全绿);suite分段3316检基线3309加7,3316过0红(A450+450+450+1527,B426/0,尾13/0;本轮a2 core_http_client loopback通过450/0,无红需基线复现;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 553d7756 b c6cf2b7d tail e8e34230,a1/a3/b/tail同段229绿版);语料478四模式对段229 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/mismatch0/timeout7同段229,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合process/quic十名登记,process_ext通用臂15名全部登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log268->269合并段只进一位末条stream230-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream230-evidence-20270102.jsonl 9行;残差:core无臂159名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream230-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "quic/read/tls十小族合并10名登记臂段231(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段230已完工推回读头1aa22a0登记臂1058残余159,本轮只收段231,自盘点定族承sa_std_quic_buffer_len起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream231-quic-read-tls-arms-20270102.md a586eac(盘点core_externs1217名core_batch_refs登记臂1058名无臂159名,选quic/read/tls十名+红探针+字节不变证明);基线1aa22a013b9fd18ccc771e04873e1998d5af5c54 tracked干净;磁盘80G;特殊情形:无通用臂名,10名全emit_core显式臂,带引号恰3处;红探针:逐名单源minim基线uncovered1 untagged逐名,probe9名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,read一名aligned769 families13 declared434 named453 unnamed316 ref_edges6935,C md5 quic_buffer_len 69ed23dc 11355B/quic_capabilities_json 6454794e 39155B/quic_constants_json 21a25228 39213B/read 635f8363 56293B/tls_client_config_add_ca_file 18967e4d 15210B/add_ca_memory 09f9ce83 15216B/config_free 0161d8a1 11279B/config_new 4e004024 38539B/set_insecure_no_verification 13c4f79e 11585B/set_server_name c9b4a5cf 11996B;10名合源aligned832 uncovered1(仅sa_std_quic_buffer_len一条untagged,连续body细块记账不按10冒称)families15 declared491 named511 unnamed321 ref_edges7172 C70325B md5 92c6be04681bd5d08dfc674ff0952a84;实施c5cfa7d:core_batch_refs sa_std_quic_buffer_free臂后加10臂(guard镜像emit_core quic_buffer_len n>=1,quic_capabilities_json n>=1,quic_constants_json n>=1,read n>=4,tls_client_config_add_ca_file n>=3,add_ca_memory n>=3,config_free n>=1,config_new n>=1,set_insecure_no_verification n>=2,set_server_name n>=3;quic_buffer_len经sa_cx_probe_len,capabilities/constants经sa_cx_probe_const,read经sa_cx_fs_std_read,add_ca二名经sa_cx_oc1_add_ca,config_free经sa_cx_oc1_cfg_free,config_new经sa_cx_oc1_cfg_new,set_insecure经sa_cx_oc1_set_flag,set_server_name经sa_cx_oc1_set_name;10名单helper,无条件引用无status,10名均不在provider/override名单),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 probe9名aligned292 families14 declared203 named220 unnamed72 ref_edges1033/1033/1033/1035/1035/1033/1033/1034/1035,read aligned770 families14 declared435 named454 unnamed316 ref_edges6942,C md5逐名同基线;合源aligned842 uncovered0 families25 declared501 named521 unnamed321 ref_edges7222 C md5同基线92c6be04 70325B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1058->1068(简单臂1051+特殊臂10+条件臂5+三引用臂2),无臂残余149名,其后首名sa_std_tls_client_config_set_verify_self_signed;pin 7e2db30 blocklist231 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2556-2562跑7/0 decl对照名取本批末名tls_client_config_set_server_name guard+3=6参,family_covers ws_prefix=2在源序首名quic_buffer_len,A4含7名全ok;首版pin生成对照名误留旧名quic_buffer_free致decl_conditional 1红,修正生成后7/0,如实登记),红验:新pin对基线emit_c(1aa22a0)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1534/0全绿);suite分段3323检基线3316加7,3323过0红(A450+450+450+1534,B426/0,尾13/0;本轮a2 core_http_client loopback通过450/0,无红需基线复现;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;a1/a2分跑中途runtime重启中断a2一次,test_sci.ml variant残留已git checkout恢复后a2重跑450/0,如实登记;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 4a43b750 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段230绿版);语料478四模式对段230 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/mismatch0/timeout7同段230,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合quic/read/tls十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log269->270合并段只进一位末条stream231-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream231-evidence-20270102.jsonl 9行;残差:core无臂149名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream231-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "tls/tui十小族合并10名登记臂段232(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段231已完工推回读头8cb4d1a登记臂1068残余149,本轮只收段232,自盘点定族承sa_std_tls_client_config_set_verify_self_signed起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream232-tls-tui-arms-20270102.md 3f63dfb(盘点core_externs1217名core_batch_refs登记臂1068名无臂149名,选tls/tui十名+红探针+字节不变证明);基线8cb4d1a3994e18393b39dd292f4f203c7d01a491 tracked干净;磁盘80G;特殊情形:无通用臂名,10名全emit_core显式臂(client_supported与server/shaped_supported同臂只登记本批名),带引号恰3处;红探针:逐名单源minim基线uncovered1 untagged逐名,tls5名同形aligned291 families13 declared202 named219 unnamed72 ref_edges1029,tui5名同形aligned912 families15 declared498 named517 unnamed395 ref_edges8050,C md5 set_verify_self_signed 1951c31c 11567B/peer_cert_json f3b8b727 37809B/client_supported 9d537f34 37398B/server_buffer_data 4a7616ef 21702B/shaped_connect 904b78e2 40114B/tui_clear 9d02632d 31254B/tui_create 3a336315 58880B/tui_destroy 7790f3fc 31709B/tui_enter 696c7d75 32716B/tui_feed 273a5d0f 31854B;10名合源aligned975 uncovered1(仅sa_std_tls_client_config_set_verify_self_signed一条untagged,连续body细块记账不按10冒称)families17 declared555 named575 unnamed400 ref_edges8287 C79249B md5 1c9de831f1c7c2d8b4784b6edbca40e4;实施adbba36:core_batch_refs sa_std_tls_client_config_set_server_name臂后加10臂(guard镜像emit_core set_verify_self_signed n>=2,peer_cert_json n>=2,client_supported n>=1,server_buffer_data n>=1,shaped_connect n>=6,tui_clear n>=1,tui_create n>=3,tui_destroy n>=1,tui_enter n>=1,tui_feed n>=3;set_verify经sa_cx_oc1_set_flag,peer_cert经sa_cx_oe1_peer,client_supported经sa_cx_oc1_supported,server_buffer_data经sa_cx_probe_data,shaped_connect经sa_cx_of1_connect,tui五名经sa_cx_tui_clear/create/destroy/enter/feed;10名单helper,无条件引用无status,10名均不在provider/override名单),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 tls5名aligned292 families14 declared203 named220 unnamed72 ref_edges1034/1034/1033/1033/1038,tui5名aligned913 families16 declared499 named518 unnamed395 ref_edges8054/8056/8054/8054/8056,C md5逐名同基线;合源aligned985 uncovered0 families27 declared565 named585 unnamed400 ref_edges8338 C md5同基线1c9de831 79249B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1068->1078(简单臂1061+特殊臂10+条件臂5+三引用臂2),无臂残余139名,其后首名sa_std_tui_flush;pin f652e77 blocklist232 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2563-2569跑7/0首版即绿 decl对照名取本批末名tui_feed guard+3=6参,family_covers ws_prefix=2在源序首名set_verify_self_signed,A4含7名全ok),红验:新pin对基线emit_c(8cb4d1a)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1541/0全绿);suite分段3330检基线3323加7,3330过0红(A450+450+450+1541,B426/0,尾13/0;本轮a2 core_http_client loopback通过450/0,无红需基线复现;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 a69724ce b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段231绿版);语料478四模式对段231 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b原始已match)有效口径match348/mismatch0/timeout7同段231,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合tls/tui十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log270->271合并段只进一位末条stream232-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream232-evidence-20270102.jsonl 9行;残差:core无臂139名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream232-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "tui十小族合并10名登记臂段233(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段232已完工推回读头ac5af1f登记臂1078残余139,本轮只收段233,自盘点定族承sa_std_tui_flush起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream233-tui-arms-20270102.md 705ad30(盘点core_externs1217名core_batch_refs登记臂1078名无臂139名,选tui十名+红探针+字节不变证明);基线ac5af1f067ca07e3a0474d0908ed38373106db28 tracked干净;磁盘80G;特殊情形:无通用臂名,10名全emit_core显式臂(render经sa_cx_tui_render_arm只登记本批名),带引号恰3处;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned912 families15 declared498 named517 unnamed395 ref_edges8050,C md5 tui_flush 0c41ebf9 34354B/tui_invalidate 22495d70 31280B/tui_leave 8e9cb0fb 31648B/tui_poll_event 1f3b74ac 40465B/tui_render 7eb4439b 61812B/tui_resize 440a2dc5 32222B/tui_set_cell c38bcc60 32496B/tui_size ce94381e 57958B/tui_supported 124485d8 56680B/tui_write_text 1946ed3a 61547B;10名合源aligned912 uncovered1(仅sa_std_tui_flush一条untagged,连续body细块记账不按10冒称)families15 declared498 named517 unnamed395 ref_edges8050 C81915B md5 fb2479108a0f80c403e9f30b5c62f8c0;实施502ab4e:core_batch_refs sa_std_tui_feed臂后加10臂(guard镜像emit_core flush n>=1,invalidate n>=1,leave n>=1,poll_event n>=3,render n>=4,resize n>=3,set_cell n>=7,size n>=3,supported n>=1,write_text n>=9;flush经sa_cx_tui_flush,invalidate经sa_cx_tui_invalidate,leave经sa_cx_tui_leave,poll_event经sa_cx_tui_poll_event,render经sa_cx_tui_render_arm,resize经sa_cx_tui_resize,set_cell经sa_cx_tui_set_cell,size经sa_cx_tui_size,supported经sa_cx_tui_supported,write_text经sa_cx_tui_write_text;10名单helper,无条件引用无status,10名均不在provider/override名单),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 10名aligned913 families16 declared499 named518 unnamed395 ref_edges8054/8054/8054/8056/8057/8056/8060/8056/8054/8062,C md5逐名同基线;合源aligned922 uncovered0 families25 declared508 named527 unnamed395 ref_edges8113 C md5同基线fb247910 81915B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1078->1088(简单臂1071+特殊臂10+条件臂5+三引用臂2),无臂残余129名,其后首名sa_string_code_point_at;pin a3e8389 blocklist233 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2570-2576跑7/0首版即绿 decl对照名取本批末名tui_write_text guard+3=12参,family_covers ws_prefix=2在源序首名tui_flush,A4含7名全ok),红验:新pin对基线emit_c(ac5af1f)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1548/0全绿);suite分段3337检基线3330加7,3337过0红(A450+450+450+1548,B426/0,尾13/0;本轮a2 core_http_client loopback通过450/0,无红需基线复现;A分a1/a2,a3,a4分跑,B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 c37bf128 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段232绿版);语料478四模式对段232 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match344/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout11,silent0;单跑30s四例解决(29755ec96b/e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同)有效口径match348/mismatch0/timeout7同段232,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合tui十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log271->272合并段只进一位末条stream233-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream233-evidence-20270102.jsonl 9行;残差:core无臂129名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream233-merged10-arms",
  "type": "改"
}
```

```json
{
  "entry_id": "-",
  "note": "string十小族合并10名登记臂段234(用户2026-12-31 18:30主会话放行段173执行后续小族合并每段约10名一批,2027-01-01 18:37主会话确认维持约10名/段,段233已完工推回读头aff9ab4登记臂1088残余129,本轮只收段234,自盘点定族承sa_string_code_point_at起residual字母序前10名跳过已登记特殊/条件/三引用臂;流式仍shadow不切默认,held/SAB/47类型差不碰,不发relay):DESIGN-ruili-c-stream234-string-arms-20270102.md a0be7c4(盘点core_externs1217名core_batch_refs登记臂1088名无臂129名,选string十名+红探针+字节不变证明);基线aff9ab4df7f5f37d01e6e810d9aafb2ae7a4c522 tracked干净;磁盘80G;特殊情形:无通用臂名,10名全emit_core显式臂(index_of/index_of_fold共用sa_cx_st_index_of只登记本批名),带引号恰3处;红探针:逐名单源minim基线uncovered1 untagged逐名,10名同形aligned334 families13 declared245 named261 unnamed73 ref_edges1345,C md5 code_point_at aedbce73 30130B/concat c043a23b 31214B/ends_with 6bd9b249 30323B/from_bytes f045ab1d 30832B/from_char_code 7ee97127 30139B/from_code_point 740c80a2 30978B/index_byte 7786ca4e 30357B/index_of 9f4df104 31245B/index_of_fold 2877bc8e 31260B/index_rel 8ed0ab94 31441B;10名合源aligned334 uncovered1(仅sa_string_code_point_at一条untagged,连续body细块记账不按10冒称)families13 declared245 named261 unnamed73 ref_edges1345 C40316B md5 486e4ce876979342ddc0720f2c8c7842;实施b4a5686:core_batch_refs sa_std_tui_write_text臂后加10臂(guard镜像emit_core code_point_at n>=3,concat n>=4,ends_with n>=4,from_bytes n>=2,from_char_code n>=1,from_code_point n>=1,index_byte n>=4,index_of n>=5,index_of_fold n>=5,index_rel n>=6;code_point_at经sa_cx_st_code_point_at,concat经sa_cx_st_concat,ends_with经sa_cx_st_ends_with,from_bytes经sa_cx_st_from_bytes,from_char_code经sa_cx_st_from_char_code,from_code_point经sa_cx_st_from_code_point,index_byte经sa_cx_st_index_byte,index_of经sa_cx_st_index_of,index_of_fold经sa_cx_st_index_of,index_rel经sa_cx_st_index_rel;10名单helper,无条件引用无status,10名均不在provider/override名单),lib/emit_c.ml +51行,bin/main.ml与lib/compile.ml diff0;绿:逐名uncovered0 10名aligned335 families14 declared246 named262 unnamed73 ref_edges1351/1352/1352/1350/1349/1349/1352/1353/1353/1354,C md5逐名同基线;合源aligned344 uncovered0 families23 declared255 named271 unnamed73 ref_edges1410 C md5同基线486e4ce8 40316B;hello md5 c522e7de0392ba0f47aab8e55550d8fc 35049B不变;登记臂1088->1098(简单臂1081+特殊臂10+条件臂5+三引用臂2),无臂残余119名,其后首名sa_string_index_stat;pin 196dc08 blocklist234 7名(merged10_family_covers/merged10_decl_conditional/synthetic_shadow_uncut/verdict_registration_only/accounting_identities/escapes_independent/report_fields_byte_eq,pin单独范围2577-2583跑7/0首版即绿 decl对照名取本批末名index_rel guard+3=9参,family_covers ws_prefix=2在源序首名code_point_at,A4含7名全ok),红验:新pin对基线emit_c(aff9ab4)同范围跑3过4红(4个pin检FAIL,3个不变式检ok);无旧pin计数同步需求(A4 1555/0全绿);suite分段3344检基线3337加7,3344过0红(A450+450+450+1555,B426/0,尾13/0;本轮a2 core_http_client loopback通过450/0,无红需基线复现;A分a1/a2,a3,a4分跑(a3首跑被外层timeout560截断后单独重跑450/0),B与tail分跑,每单次测试仍在10分钟上限内;日志md5 a1 9d453a81 a2 1ffaca1d a3 234c347d a4 fb199750 b c6cf2b7d tail e8e34230,a1/a2/a3/b/tail同段233绿版);语料478四模式对段233 corpus-after.jsonl逐字节同(md5 9650b539)字段diffs0 dual差0四模式总量全同(默认17616826逃生32390255 shrink_only17620004 pool_only32385693),fam_aligned94606 uncovered0 families5922 declared55099 ref_edges457150 cp_candidates10456 cp_coarse0 cp_pooled53 straddle363全同;478全扫原始match345/mismatch0/emit_reject115/match_stub5/stub_surface3/timeout10,silent0;单跑30s三例解决(e4bc24474d/acfa451075/ad9bab9cfa interp C rc0 stdout同,29755ec96b本轮原始即match)有效口径match348/mismatch0/timeout7同段233,b035b476ae thr_sig interp30s仍timeout C rc8;结论:10名登记臂闭合string十名登记,流式仍shadow未切默认;登记表entries/candidates/tombstones23/0/18不变,change_log272->273合并段只进一位末条stream234-merged10-arms ruling_relay0(用户主会话放行无relay号) type改 entry_id-,layers不变;证据known-fork-registry-stream234-evidence-20270102.jsonl 9行;残差:core无臂119名语料外uncovered形仍在,fs_cut字段保留shadow机制,细块refs仍span词法派生,dyn族piece名声明标识符匹配,report退役字段恒0,47类型差待BEAR;held与SAB未动,不合并ruili-c",
  "ruling_relay": 0,
  "segment": "stream234-merged10-arms",
  "type": "改"
}
```

