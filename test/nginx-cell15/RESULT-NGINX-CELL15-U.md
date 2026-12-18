# Segment U — T4 residuals closed (muse 65147/65164/65171)

Date: 2026-12-19. Ground truth: real nginx 1.24 on 25027
(/media/vdb/xiaohuoji-work/nginx-cell15-gt, now with an
equivalent /assets alias location per muse 65164).
Ours binary slanginx-U md5 35acdb0354006537e890f115770912d9,
built from ocaml-sci b13566b emit_asm + slanginx 5a8760f
(remote 775f902, same tree).

## What changed

Runtime (ocaml-sci lib/emit_asm.ml):
- Host header validation to nginx classes: tab anywhere in
  the raw value -> 400 (space OWS stays legal), empty host
  part before the first colon -> 400, lone-dot host part ->
  400, any ".." in the value -> 400. Bare IPv6-shaped names
  (1::2, 1:2:3:4:5:6:7:8) stay legal with the host part
  taken before the first colon, per GT probes.
- Absolute-form authority validation (stricter URI classes):
  no percent and no ".." anywhere; bracket form needs the
  closing bracket and an optional digits-or-empty port;
  name form allows alnum/hyphen/dot, at most one colon,
  digits-or-empty port, non-empty host part, lone dot -> 400.
- Absolute-form authority is the effective Host for
  req_get_header("host") (abshost store/get), so the 301
  Location uses the authority over the Host header.
- Fix: the abshost store clobbered rax (slot offset) used
  by the pipelined carry record; recomputed from r11.
  Without it the T5 build segfaulted on the first request.

slanginx (src/main.sla):
- Location host normalization: lowercase, strip trailing
  dots, drop any Host port and always append :server_port
  (matches the GT fixture's port_in_redirect-off form),
  bracket form kept through the closing bracket, unclosed
  bracket kept whole. The old 512-byte host cap is gone;
  the copy is bounded only by the 8320-byte tbuf guard, so
  4000/8000-byte hosts reach the Location in full.

GT fixture (25027 nginx.conf): location /assets alias to
www-assets (index.html + a.txt), closing the three t3
assets_root diffs (GET/HEAD/POST /assets -> 301,
/assets/ -> 200, query preserved).

## Differential (ours vs real nginx, status + Location
port-normalized)

- t 41/41, t2 52/52, t3 41/41, t4 27/27, t5 43/43,
  t5b 25/25: 0 diffs (u_*_ours.json vs *_gt_nginx.json,
  t3/t5b GT rerun after the fixture change).
- U probe set (~130 cases: colon forms, dot forms,
  bracket forms, tab/OWS, absolute-form authority charset
  and port forms, bare-IPv6 shapes): every case matches
  the GT reading taken on 27 the same round.
- All five T4 residual classes closed: Host 400 x14,
  Location normalization, abs-form authority x6,
  long-host truncation, bracket parse x2.

## Gates (ours U)

- acceptance 49/0, test_sci 456/0, gtdiff 10 PASS,
  churn 0/4000 x2 (fds flat 6; RSS slope 0.282 KB/req,
  identical to T4's 0.281, pre-existing heap-arena
  behavior), slowhead 6/6 eof + normal 20/20,
  silent 20/20 both arms, stallrepro rc0 errs 0,
  counter classes GT-equal (oversized_head ours 400 vs
  GT-arm closed-reset is the registered pre-T gap).
- Range regression 0/22 vs GT Q readings; conditional
  probes identical to the S-era ours readings.

## Evidence

test/nginx-cell15/: u_t*_ours.json, u_t3_gt.json,
u_t5b_gt.json, u_verify.log, uv_*.log, u_build2.log,
probe_range_U.json, u_cond_ours.json, u_cond2_ours.json.
GT rule probes: /tmp/probe_u_gt*.py on 25027 (readings in
the watch round report, sent ids 65202+).
