#!/usr/bin/env python3
"""Generate wsv2c..wsv2o counterexample servers for cell6.

Each server: start on 18094, accept one ws req, upgrade, run the
scenario ops, then accept a report req and emit statuses as
X-Sn x-run headers (value+1), opcodes as X-On, events as X-En.
req_free(ws req) happens after the report (GT crashes in
req_free after ws free; report must land first).
"""
import os

HDR = '''@import "sa_std/io/print.sai"

@extern sa_http_server_new(&out_server: ptr) -> u32
@extern sa_http_server_start(server: ptr, &host: ptr, host_len: u64, port: u16) -> u32
@extern sa_http_server_accept(server: ptr, &out_req: ptr) -> u32
@extern sa_http_server_resp_new_v2(req: ptr, status: u16, &out_resp: ptr) -> u32
@extern sa_http_server_resp_add_header_v2(resp: ptr, &name: ptr, name_len: u64, &value: ptr, value_len: u64) -> u32
@extern sa_http_server_resp_send_v2(resp: ptr, &body: ptr, body_len: u64, timeout_ms: u32) -> u32
@extern sa_http_server_resp_free_v2(resp: ptr) -> u32
@extern sa_http_server_req_free(^req: ptr) -> u32
@extern sa_http_server_free(^server: ptr) -> u32
@extern sa_http_server_websocket_upgrade_v2(req: ptr, &out_ws: ptr) -> u32
@extern sa_http_server_websocket_poll_v2(ws: ptr, interests: u32, timeout_ms: u32, &out_events: ptr) -> u32
@extern sa_http_server_websocket_read_v2(ws: ptr, max_len: u64, &out_opcode: ptr, &out_data: ptr, &out_len: ptr) -> u32
@extern sa_http_server_websocket_write_v2(ws: ptr, opcode: u8, &data: ptr, data_len: u64, &out_written: ptr) -> u32
@extern sa_http_server_websocket_close_v2(ws: ptr, code: u16, &reason: ptr, reason_len: u64) -> u32
@extern sa_http_server_websocket_free_v2(ws: ptr) -> u32

@const HOST = utf8:"127.0.0.1"
@const OKB = utf8:"ok"
@const XS = utf8:"xxxxxxxxxxxxxxxxxxxx"
@const BIG = utf8:"''' + "y" * 126 + '''"
'''
for i in range(1, 11):
    HDR += f'@const XS{i} = utf8:"X-S{i}"\n'
for i in range(1, 5):
    HDR += f'@const XO{i} = utf8:"X-O{i}"\n'
for i in range(1, 5):
    HDR += f'@const XE{i} = utf8:"X-E{i}"\n'
HDR += '''
#def HOST_LEN = 9

@main() -> i32!:
L_ENTRY:
    server_slot = stack_alloc 8
    server_status = call @sa_http_server_new(&server_slot)
    server = load server_slot+0 as ptr
    start_status = call @sa_http_server_start(server, &HOST, HOST_LEN, 18094)
    req_slot = stack_alloc 8
    resp_slot = stack_alloc 8
    ws_slot = stack_alloc 8
    ev_slot = stack_alloc 8
    op_slot = stack_alloc 8
    dptr_slot = stack_alloc 8
    dlen_slot = stack_alloc 8
    wr_slot = stack_alloc 8
    a2 = call @sa_http_server_accept(server, &req_slot)
    req2 = load req_slot+0 as ptr
    up2 = call @sa_http_server_websocket_upgrade_v2(req2, &ws_slot)
    up2 = and up2, 255
    ws = load ws_slot+0 as ptr
'''

def report(vals):
    """vals: list of (kind, var) kind in S/O/E -> header index by kind count"""
    out = []
    out.append('    a3 = call @sa_http_server_accept(server, &req_slot)')
    out.append('    req3 = load req_slot+0 as ptr')
    out.append('    r3 = call @sa_http_server_resp_new_v2(req3, 200, &resp_slot)')
    out.append('    resp3 = load resp_slot+0 as ptr')
    counts = {'S': 0, 'O': 0, 'E': 0}
    names = []
    for kind, var in vals:
        counts[kind] += 1
        n = counts[kind]
        name = f'X{kind}{n}'
        names.append(name.lower())
        out.append(f'    lt_{kind}{n} = add {var}, 1')
        out.append(f'    hh = call @sa_http_server_resp_add_header_v2(resp3, &{name}, {3 + len(str(n))}, &XS, lt_{kind}{n})')
        out.append(f'    !lt_{kind}{n}')
    out.append('    s3 = call @sa_http_server_resp_send_v2(resp3, &OKB, 2, 5000)')
    out.append('    f3 = call @sa_http_server_resp_free_v2(resp3)')
    out.append('    rf3 = call @sa_http_server_req_free(^req3)')
    out.append('    rf2 = call @sa_http_server_req_free(^req2)')
    out.append('    fs = call @sa_http_server_free(^server)')
    out.append('    return 0')
    return '\n'.join(out) + '\n', names

def poll(var, interests, timeout, evvar):
    return (f'    {var} = call @sa_http_server_websocket_poll_v2(ws, {interests}, {timeout}, &ev_slot)\n'
            f'    {var} = and {var}, 255\n'
            f'    {evvar} = load ev_slot+0 as u32\n'
            f'    {evvar} = and {evvar}, 15\n')

def read(var, opvar, maxlen=4096):
    return (f'    {var} = call @sa_http_server_websocket_read_v2(ws, {maxlen}, &op_slot, &dptr_slot, &dlen_slot)\n'
            f'    {var} = and {var}, 255\n'
            f'    {opvar} = load op_slot+0 as u32\n'
            f'    {opvar} = and {opvar}, 15\n'
            f'    dptr_{var} = load dptr_slot+0 as ptr\n'
            f'    dlen_{var} = load dlen_slot+0 as u64\n')

def write(var, opcode, data, dlen):
    return (f'    {var} = call @sa_http_server_websocket_write_v2(ws, {opcode}, &{data}, {dlen}, &wr_slot)\n'
            f'    {var} = and {var}, 255\n')

def close(var, code, reason, rlen):
    return (f'    {var} = call @sa_http_server_websocket_close_v2(ws, {code}, &{reason}, {rlen})\n'
            f'    {var} = and {var}, 255\n')

def free(var):
    return (f'    {var} = call @sa_http_server_websocket_free_v2(ws)\n'
            f'    {var} = and {var}, 255\n')

SCEN = {}

# c: would_block / timeout / unmasked invalid / after-peer_closed statuses
body = poll('rd0p', 1, 0, 'ev0')  # placeholder replaced below
body = ''
body += read('rd0', 'op0')
body += poll('p1', 1, 0, 'ev1')
body += poll('p2', 1, 300, 'ev2')
body += poll('p25', 1, 3000, 'ev25')
body += read('rd1', 'op1')
body += read('rd2', 'op2')
body += write('wr1', 1, 'OKB', 2)
body += poll('p3', 1, 0, 'ev3')
body += close('cl1', 1000, 'OKB', 2)
body += free('fw')
SCEN['c'] = (body, [('S', 'rd0'), ('S', 'p1'), ('S', 'p2'), ('S', 'p25'), ('S', 'rd1'),
                    ('S', 'rd2'), ('S', 'wr1'), ('S', 'p3'), ('S', 'cl1'), ('S', 'fw'),
                    ('E', 'ev1'), ('E', 'ev2'), ('E', 'ev3')])

# d: fragmented text echo, then RSV frame invalid
body = ''
body += poll('p0', 1, 3000, 'ev0')
body += read('rd1', 'op1')
body += write('wr1', 1, 'dptr_rd1', 'dlen_rd1')
body += poll('p1', 1, 3000, 'ev1')
body += read('rd2', 'op2')
body += free('fw')
SCEN['d'] = (body, [('S', 'rd1'), ('O', 'op1'), ('S', 'wr1'), ('S', 'rd2'), ('S', 'fw')])

# e: write/close validations (invalid-utf8 payload arrives as binary)
body = ''
body += poll('p0', 1, 3000, 'ev0')
body += read('rd0', 'op0')
body += write('wu', 1, 'dptr_rd0', 'dlen_rd0')
body += write('wp', 9, 'BIG', 126)
body += write('wo', 8, 'OKB', 2)
body += close('c1', 1015, 'OKB', 0)
body += close('c2', 2000, 'OKB', 2)
body += write('wa', 1, 'OKB', 2)
body += poll('p1', 1, 3000, 'ev1')
body += read('rd1', 'op1')
body += close('c3', 1000, 'OKB', 0)
body += free('fw')
SCEN['e'] = (body, [('S', 'wu'), ('S', 'wp'), ('S', 'wo'), ('S', 'c1'), ('S', 'c2'),
                    ('S', 'wa'), ('S', 'p1'), ('S', 'rd1'), ('O', 'op1'), ('S', 'c3'), ('S', 'fw')])

# g: oversized vs max_len=10
body = poll('p0', 1, 3000, 'ev0') + read('rd1', 'op1', 10) + free('fw')
SCEN['g'] = (body, [('S', 'rd1'), ('S', 'fw')])
# h: close payload len 1
body = poll('p0', 1, 3000, 'ev0') + read('rd1', 'op1') + free('fw')
SCEN['h'] = (body, [('S', 'rd1'), ('S', 'fw')])
# i: non-minimal length
SCEN['i'] = (body, [('S', 'rd1'), ('S', 'fw')])
# j: text invalid utf8
SCEN['j'] = (body, [('S', 'rd1'), ('S', 'fw')])
# k: close code 1006 on wire
SCEN['k'] = (body, [('S', 'rd1'), ('S', 'fw')])
# l: fragmented ping
SCEN['l'] = (body, [('S', 'rd1'), ('S', 'fw')])
# m: continuation first
SCEN['m'] = (body, [('S', 'rd1'), ('S', 'fw')])

# n: 70000-byte binary echo (127-form)
body = ''
body += poll('p0', 1, 3000, 'ev0')
body += read('rd1', 'op1', 100000)
body += write('wr1', 2, 'dptr_rd1', 'dlen_rd1')
body += close('cl1', 1000, 'OKB', 2)
body += free('fw')
SCEN['n'] = (body, [('S', 'rd1'), ('O', 'op1'), ('S', 'wr1'), ('S', 'cl1'), ('S', 'fw')])

# o: poll writable, close_sent poll, close_received poll
body = ''
body += poll('p1', 2, 0, 'ev1')
body += close('cl1', 1000, 'OKB', 2)
body += poll('p2', 1, 3000, 'ev2')
body += read('rd1', 'op1')
body += poll('p3', 1, 0, 'ev3')
body += free('fw')
SCEN['o'] = (body, [('S', 'p1'), ('E', 'ev1'), ('S', 'cl1'), ('S', 'p2'), ('E', 'ev2'),
                    ('S', 'rd1'), ('O', 'op1'), ('S', 'p3'), ('E', 'ev3'), ('S', 'fw')])

# f: upgrade rejections x5 (special server)
F_BODY = '''    a2 = call @sa_http_server_accept(server, &req_slot)
    req2 = load req_slot+0 as ptr
    up2 = call @sa_http_server_websocket_upgrade_v2(req2, &ws_slot)
    up2 = and up2, 255
    c_up = eq up2, 0
    br c_up -> L_F_OK, L_F_FAIL
L_F_OK:
    !c_up
    ws = load ws_slot+0 as ptr
    cl1 = call @sa_http_server_websocket_close_v2(ws, 1000, &OKB, 0)
    fw = call @sa_http_server_websocket_free_v2(ws)
    rf2 = call @sa_http_server_req_free(^req2)
    jmp L_F_NEXT
L_F_FAIL:
    !c_up
    r1 = call @sa_http_server_resp_new_v2(req2, 200, &resp_slot)
    resp1 = load resp_slot+0 as ptr
    lup = add up2, 1
    h1 = call @sa_http_server_resp_add_header_v2(resp1, &XS1, 4, &XS, lup)
    !lup
    s1 = call @sa_http_server_resp_send_v2(resp1, &OKB, 2, 5000)
    f1 = call @sa_http_server_resp_free_v2(resp1)
    rf2 = call @sa_http_server_req_free(^req2)
L_F_NEXT:
'''
f_src = HDR.replace('''    a2 = call @sa_http_server_accept(server, &req_slot)
    req2 = load req_slot+0 as ptr
    up2 = call @sa_http_server_websocket_upgrade_v2(req2, &ws_slot)
    up2 = and up2, 255
    ws = load ws_slot+0 as ptr
''', '')
for i in range(5):
    f_src += F_BODY.replace('L_F_OK', f'L_F_OK{i}').replace('L_F_FAIL', f'L_F_FAIL{i}').replace('L_F_NEXT', f'L_F_NEXT{i}')
f_src += '    fs = call @sa_http_server_free(^server)\n    return 0\n'

here = os.path.dirname(os.path.abspath(__file__))
manifest = {}
for name, (body, vals) in SCEN.items():
    rep, names = report(vals)
    src = HDR + body + rep
    path = os.path.join(here, f'wsv2{name}.sa')
    open(path, 'w').write(src)
    manifest[name] = names
    print(f'wrote wsv2{name}.sa headers={names}')
open(os.path.join(here, 'wsv2f.sa'), 'w').write(f_src)
print('wrote wsv2f.sa')
import json
open(os.path.join(here, 'wsv2c-manifest.json'), 'w').write(json.dumps(manifest, indent=1))
