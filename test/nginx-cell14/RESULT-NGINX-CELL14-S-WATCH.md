# Segment S watch verification (muse 64640, watch round 2026-12-18 23:46 CST)

Binary under test: slanginx-S md5 5acd04006572bab07e4f591f55185f67 (slanginx 950357d chain d1406f3/5587e10/950357d, built by main session 23:37 CST).
GT arm: cell8-run/slanginx-gt-baseline9 md5 18d02f7f99722c062d11ea4d02cdcfac (pre-S slanginx: no ETag/Last-Modified, conditionals ignored; parity judged against nginx semantics).

## Expanded conditional differential (probe_cond2.py, 29 cases)
Evidence: s_probe_ours.json md5 519a07f9f24e00dee5d79c9c9e31ecdf, s_probe_gt.json md5 e2438d71f42c4d24f77b87947bef6bca, s_probe.log.

Correct vs nginx semantics: plain 200 with ETag "6b252f5f-6" + Last-Modified; IMS future/exact 304 (304 carries ETag+LM, content-length 0); IMS past/invalid 200; INM star/match/weak/list 304; INM nomatch 200; INM precedence over IMS 200; HEAD IMS/INM 304; If-Match match/star 200, nomatch 412; IUMS past 412, future 200; missing-file conditionals 404; POST INM 405.

Counterexamples (hold landing):
1. HEAD 412 carries a body: head_im_nomatch and head_iums_past return content-length 20 with 20 body bytes. HEAD responses must not carry a body.
2. If-Range ignored: ifrange_etag_nomatch and ifrange_date_past return 206 bytes 0-2/6; nginx parity requires 200 full body when the If-Range validator does not match. If-Range match cases return 206 correctly.

Note (pre-existing, GT-equal style): status lines read "HTTP/1.1 304 OK" / "412 OK" / "206 OK"; GT arm shows the same "405 OK" style.

## Regression gates on slanginx-S
- acceptance 49/0 (s_acceptance.log md5 fe8c2eb7d095722568f8835f1a613247)
- gtdiff 10/0 (s_gtdiff.log md5 8fcc2d496137efc4bec405ccfae82953)
- silent 20/20 both arms (s_silent.log md5 0bee6b3c65bd3b43cf0de33b34aebe66)
- counter GT-equal classes (s_counter_ours.log md5 d53dc80b967948ae39848dd62405607c, s_counter_gt.log)
- test_sci not rerun: ocaml-sci tree unchanged since 758645d (S changed slanginx .sla only); R round test_sci 456/0 stands.

## Observation
cell8-run/slanginx-ours-cell8 held md5 5589d79ef3d2d4a77f97fda5574d71f9 (the Q-sweep allocbuf defect binary) before this round; restored as found after gates. R gates log claimed restore to Q 62199440; current content differs.

## State
Landing held on the two counterexamples. Next: fix HEAD 412 body suppression + If-Range validator gate in slanginx, rebuild, rerun probe_cond2 + gates, then land.
