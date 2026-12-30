# bfs: keep the rest of an attribute that is written in pieces
Owner: perf-scaling (4b00da). Branch `bfs-attr-partial-write`, head 8caeb5f2f2, on main 3a66aabdb9. Draft PR #2527. Related: #2458 (panic in the same function).

- Wrong data without any error when an attribute is written in pieces, see PR.md. Reproduced on hrev60072+4281 (with #2458, so that it doesn't panic): the new test fails in 9 of its 11 cases and in 100 of 100 random rounds.
- Duplicate check 2026-12-30: no RenkuOS PR or issue. Haiku and R5OS have the same code; air/OS fixed it (73e2afbcce), ported from there with credit.
- Reviews (own, do not count as approvals): review agent 2026-12-30, no code blockers. Its notes on the PR text, the commit message, the Ported-from lines and the comment in Attribute::_Truncate() are applied. /code-review of 8caeb5f2f2 2026-12-30: two notes. (1) The page writer can wait for the new attribute's lock while the second write waits for its page: possible before this change too, and #2458 ends it, as it gives the lock up during the write (checked by reading). (2) O_TRUNC of a small attribute: described in PR.md, a proper fix needs the index too, see IN-PROGRESS.md.
- The tested builds are from before the last comment change; the code is the same.
- Tests done on x86_64 (VM 108) and x86_gcc2h (VM 109), with #2458 in the build: cases, random, four programs, full volume, low memory, stress, all without bad data, checkfs errors or panics; table in PR.md, logs in evidence. "could be freed" grows by 49153 blocks per run, also without the fix: that is the test image (96 MiB), deleted before a restart; the scripts empty it first now.
- With the fix but without #2458 (x86_64): the known read-lock panic in the first part of the test, as expected. x86_gcc2h of that build still running.
- Laptop: queued.
