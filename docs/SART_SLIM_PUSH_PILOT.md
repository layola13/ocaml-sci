# sart slim-push + tag pilot (2027-01-01, round14 line7)

Pilot only: branch `bear-sart-slim-pilot` off remote `sart` head
`4c7741e`; `sart` itself is untouched. Revert = delete this pilot
branch and its tag.

## Why not push local sart directly

- Remote `sart` = `4c7741e`, local `sart` = `e42f228`: 5 commits
  ahead, +9,996,612 lines / 7,420 files in total.
- Tree size: remote 321,123,038 B (2,626 files) vs local
  585,661,372 B (9,936 files); `sart/` alone is 303 MB remote /
  568 MB local, mostly `converted*/thread*/` copies and committed
  `build/` artifacts (`*/build/*`: 46 files, 27,114,111 B remote).
- Helper `push-branch` accepts exactly one fast-forward commit, so
  the 5-commit stack cannot go up as-is, and each commit is far
  over a 1,000-line small batch (smallest: round12 +42,632 lines).

## Pilot batch (this commit)

- Add this note; delete 7 small generated files under
  `sart/converted7/thread3/build/` (3,036 B, 14 lines) to prove the
  deletion path through the helper's tree API.
- Tag the pushed head `sart-slim-pilot-20270101` and read both the
  branch and the tag back from the remote.

## Slim rules for the real push (proposed, not done here)

1. Never commit `*/build/*` artifacts (`.export/.bodies/.rtc/.rti`
   outputs); regenerate or fetch them instead.
2. Dedupe `converted*/thread*/` copies: keep one canonical tree,
   drop per-thread duplicates.
3. Push in one-commit, <=1,000-line batches via the helper;
   tag each landed milestone and verify by remote read-back.
