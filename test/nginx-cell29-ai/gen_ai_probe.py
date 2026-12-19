#!/usr/bin/env python3
import os
OUT = os.path.dirname(os.path.abspath(__file__))

CASES = [
    # name, path, method, timeout, status, is_stream, total, sum, final_rc, body_len
    ("cl", "/cl", 1, 5000, 200, 1, 100000, 12492401, 0, -1),
    ("chunked", "/chunked", 1, 5000, 200, 1, 10000, 1252836, 0, -1),
    ("close", "/close", 1, 5000, 200, 1, 5000, 623383, 0, -1),
    ("premeof", "/premeof", 1, 5000, 200, 1, 3000, 374761, 1, -1),
    ("stall", "/stall", 1, 1000, 200, 1, 3000, 375717, 2, -1),
    ("chunkpremeof", "/chunkpremeof", 1, 5000, 200, 1, 1500, 188193, 1, -1),
    ("head", "/head", 5, 5000, 200, 1, 0, 0, 0, -1),
    ("clbig", "/clbig", 1, 30000, 200, 1, 40000000, 4999992203, 0, -1),
    ("chunk64", "/chunk64", 1, 5000, 200, 1, 262144, 33423360, 0, -1),
    ("raw", "/raw", 1, 5000, 0, 0, 0, 0, 0, 16),
    ("interim", "/interim", 1, 5000, 100, 0, 0, 0, 0, 62),
]

TEMPLATE = r'''@const URL = utf8:"http://127.0.0.1:18221__PATH__"
@const OK_MSG = utf8:"ok\n"
@const ERR_MSG = utf8:"err\n"
@const NL = utf8:"\n"
@const SP = utf8:" "
@extern sa_http_client_new_v2(use_tls: u8, &ca_bundle_path: ptr, ca_bundle_path_len: u64, &out_client: ptr) -> u32
@extern sa_http_client_req_new_v2(client: ptr, method: u8, &url: ptr, url_len: u64, &out_req: ptr) -> u32
@extern sa_http_client_req_set_timeout_v2(req: ptr, timeout_ms: u32) -> u32
@extern sa_http_client_req_send_stream_v2(req: ptr, &out_resp: ptr) -> u32
@extern sa_http_client_resp_status(resp: ptr) -> u16
@extern sa_http_client_resp_is_stream_v2(resp: ptr) -> u32
@extern sa_http_client_resp_stream_read_v2(resp: ptr, &buf: ptr, cap: u64, &out_len: ptr) -> u32
@extern sa_http_client_resp_body_len(resp: ptr) -> u64
@extern sa_http_client_resp_free(resp: ptr) -> u32
@extern sa_print_bytes(&msg: ptr, len: u64) -> void
@chk(v: i64, want: i64) -> i64:
L_ENTRY:
    c = eq v, want
    br c -> L_Y, L_N
L_Y:
    !c
    return 1
L_N:
    !c
    return 0
@print_u64(v: i64) -> i64:
L_ENTRY:
    c = lt v, 10
    br c -> L_ONE, L_REC
L_ONE:
    !c
    d = add v, 48
    slot = alloc 8
    store slot+0, d as u8
    call @sa_print_bytes(&slot, 1)
    !slot
    return 0
L_REC:
    !c
    q = div v, 10
    r = rem v, 10
    t = call @print_u64(q)
    !t
    d = add r, 48
    slot = alloc 8
    store slot+0, d as u8
    call @sa_print_bytes(&slot, 1)
    !slot
    return 0
@ffi_wrapper main() -> i32:
L_ENTRY:
    cnt = 0
    cslot = alloc 8
    qslot = alloc 8
    rslot = alloc 8
    lslot = alloc 8
    buf = alloc 8192
    r = call @sa_http_client_new_v2(0, &URL, 0, &cslot)
    c = call @chk(r, 0)
    cnt = add cnt, c
    !c
    client = load cslot+0 as i64
    r = call @sa_http_client_req_new_v2(client, __METHOD__, &URL, __URLLEN__, &qslot)
    c = call @chk(r, 0)
    cnt = add cnt, c
    !c
    req = load qslot+0 as i64
    r = call @sa_http_client_req_set_timeout_v2(req, __TMO__)
    c = call @chk(r, 0)
    cnt = add cnt, c
    !c
    r = call @sa_http_client_req_send_stream_v2(req, &rslot)
    c = call @chk(r, 0)
    cnt = add cnt, c
    !c
    resp = load rslot+0 as i64
    st = call @sa_http_client_resp_status(resp)
    c = call @chk(st, __STATUS__)
    cnt = add cnt, c
    !c
    isv = call @sa_http_client_resp_is_stream_v2(resp)
    c = call @chk(isv, __ISSTREAM__)
    cnt = add cnt, c
    !c
    total = 0
    sum = 0
    frc = 0
    isone = eq isv, 1
    br isone -> L_LOOP, L_BUF
L_LOOP:
    !isone
    r = call @sa_http_client_resp_stream_read_v2(resp, &buf, 8192, &lslot)
    n = load lslot+0 as i64
    frc = or r, 0
    i = 0
    jmp L_SUM
L_SUM:
    c2 = lt i, n
    br c2 -> L_SUMB, L_SUMDONE
L_SUMB:
    !c2
    bp = add buf, i
    b = load bp+0 as u8
    sum = add sum, b
    i = add i, 1
    !bp
    !b
    jmp L_SUM
L_SUMDONE:
    !c2
    total = add total, n
    r0 = eq r, 0
    br r0 -> L_MAYBE, L_DONE
L_MAYBE:
    n0 = eq n, 0
    br n0 -> L_DONE2, L_LOOP2
L_DONE2:
    !n0
    jmp L_DONE
L_LOOP2:
    !n0
    !r0
    isone = eq isv, 1
    jmp L_LOOP
L_DONE:
    !r0
    c = call @chk(total, __TOTAL__)
    cnt = add cnt, c
    !c
    c = call @chk(sum, __SUM__)
    cnt = add cnt, c
    !c
    c = call @chk(frc, __FRC__)
    cnt = add cnt, c
    !c
    jmp L_TAIL
L_BUF:
    !isone
    bl = call @sa_http_client_resp_body_len(resp)
    c = call @chk(bl, __BODYLEN__)
    cnt = add cnt, c
    !c
    total = or bl, 0
    jmp L_TAIL
L_TAIL:
    t = call @print_u64(total)
    !t
    call @sa_print_bytes(&SP, 1)
    t = call @print_u64(sum)
    !t
    call @sa_print_bytes(&SP, 1)
    t = call @print_u64(frc)
    !t
    call @sa_print_bytes(&SP, 1)
    t = call @print_u64(cnt)
    !t
    call @sa_print_bytes(&NL, 1)
    r = call @sa_http_client_resp_free(resp)
    !cslot
    !qslot
    !rslot
    !lslot
    !buf
    done = eq cnt, __NCHK__
    !cnt
    br done -> L_OK, L_BAD
L_OK:
    !done
    call @sa_print_bytes(&OK_MSG, 3)
    return 0
L_BAD:
    !done
    call @sa_print_bytes(&ERR_MSG, 4)
    return 1
'''

for (name, path, method, tmo, status, is_stream, total, total_sum, frc, body_len) in CASES:
    url = "http://127.0.0.1:18221" + path
    nchk = 9 if is_stream else 7
    src = (TEMPLATE
           .replace("__PATH__", path)
           .replace("__URLLEN__", str(len(url)))
           .replace("__METHOD__", str(method))
           .replace("__TMO__", str(tmo))
           .replace("__STATUS__", str(status))
           .replace("__ISSTREAM__", str(is_stream))
           .replace("__TOTAL__", str(total))
           .replace("__SUM__", str(total_sum))
           .replace("__FRC__", str(frc))
           .replace("__BODYLEN__", str(max(body_len, 0)))
           .replace("__NCHK__", str(nchk)))
    with open(os.path.join(OUT, "ai_probe_%s.sa" % name), "w") as f:
        f.write(src)
    print("wrote", name)
