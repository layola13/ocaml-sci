# Segment AA verify3 (watch, 2026-12-19 09:2x CST)

Binary: test/nginx-cell21/slanginx-AA md5 1e231285db85ccc91dc1bef0948eb030 (built 09:22:25 CST, emit_asm.ml 09:21:41), server pid 19147 port 18093.
Probe: probe_aa2.py 7 cases -> aa_ours_watch3.json md5 9fb75baa3deea30dc3f6076c3aae0af1, aav3_probe.log md5 d348fab6f3039f49f0b295fcf43a08bc, aav3_compare.txt md5 ead7120ddc6a9df17d6e5ec4389a599b (vs aa_gt2_watch.json).

Verdict vs verify2 (binary 4449891e):
- Framing FIXED on all 7: Content-Length now equals GT, no chunked. small_multi 411/411 full MATCH (was chunked DIFF).
- huge_single MATCH, huge_head_multi MATCH.
- Remaining DIFF x4 (huge_multi, huge_multi3, edge_16mb, over_16mb): body truncated at exactly 581727 bytes against declared CL 16.7-20.0MB. Declen framing landed; multipart full-flush still stops at 581727 (same truncation point as verify2).

Landing HELD. Main session sole writer on the flush fix; watch re-runs probe_aa2 + test_sci gates on the next binary.
Residuals after AA: proxy 405 body, assets fixture-config.
