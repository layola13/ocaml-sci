# Segment AA: large multipart framed by Content-Length

Binary: slanginx-AA md5 d1f263d28aebfdfa297f07f0f1da9190,
.sa md5 09594effb198b78bed28c72514e82932 (slanginx c69e42c).
GT: real nginx 1.24.0 (Ubuntu), aa_gt.json, fixture
huge.bin 20,000,000 bytes md5 50c4f208.

## Change

- Runtime: new sa_http_server_resp_stream_setlen_v2(resp,
  total). Declared total lives in side table
  sa_hs_resp_declen[resp_idx] (resp+88 is the header-bag
  length, not free); setlen also clears the chunked flag
  so resp_headers frames Content-Length. stream_write
  auto-flushes raw past 64KB buffered; flush/end send
  raw with a POLLOUT-waiting send loop. Flush body
  checks declared-length before the chunked flag.
- slanginx: multipart GET always streams with
  setlen(rng_total); the 16MB flush_mode branch is gone.

## Defects caught on the way

- resp+88 first used for the declared length: it is the
  extra-headers length; overwriting it segfaulted.
- Auto-flush first landed in resp_add_header (wrong
  append_blob site) and flush skipped the body when the
  chunked flag was clear: buffered body grew
  quadratically against the bump arena and truncated
  deterministically at 581727 bytes.
- GT verifier resolves std sigs from sci-gtbuild/sa_std,
  not SA_STD_PATH: the setlen extern had to be declared
  there (and in sci sa_std) plus a C stub ar-added to
  libsa_std_x.a. GT arm keeps chunked framing for huge
  multipart (stub is a no-op); registered GT-arm-only
  residual, acceptance unaffected.

## Differential vs real nginx

probe_aa: huge_multi (19,000,226), huge_multi3
(20,000,328), huge_single, huge_head_multi: status,
Content-Length, no Transfer-Encoding, body length all
equal; single and HEAD bodies md5-equal; multipart
bodies differ only in the boundary counter value.

## Gates

acceptance 49/0 (ours and GT arm), test_sci 456/0,
gtdiff PASS, silent 20/20, counter GT-equal, churn
0/4000 x2, slowhead 6/6 eof, t/t2/t4/t5 0 code diffs
(t3 only the 3 assets fixture cases), cond2/sfix 0.

Residuals: proxy 405, assets fixture-config case.
