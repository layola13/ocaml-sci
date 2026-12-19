# AA verify2 (watch, 2026-12-19 09:21 CST)

Binary under test: test/nginx-cell21/slanginx-AA md5 4449891e4c1dca59791e8865b0dcf43c (built 09:17:53, emit_asm side-table sa_hs_resp_declen landed 09:17).
Method: watch probe_aa2.py against running fix server pid 18587 port 18093, output aa_ours_watch2.json md5 1a72a821b7bbfc3a8913541f200f7a7f; compare vs aa_gt2_watch.json in aav2_compare.txt md5 35b2ed7d9f503e97c98b91f3396fa047.

Result: segfault FIXED (all 7 respond, server alive after probe). huge_single MATCH, huge_head_multi MATCH. GET multipart 5 cases DIFF:
- framing: ours chunked, GT Content-Length (small_multi body md5_norm matches GT 9f59c8f8, framing only)
- large bodies truncated at 581727 bytes (huge_multi/huge_multi3/edge_16mb/over_16mb identical length; edge vs over identical md5_norm b063c4ea, tail never sent)

Landing remains HELD. Next: fix GET multipart stream path to frame by declen side table and flush full body; watch re-runs probe_aa2 7 cases + test_sci gates on next binary.
