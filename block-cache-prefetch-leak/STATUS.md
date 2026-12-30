# block_cache: the prefetcher leaks when a request can't be set up
Owner: perf-scaling (4b00da). Draft PR #2528. Branch `block-cache-prefetch-leak`, head 2cbe5d7220, on main fd9e626584. Follow-up to #2287 (merged 2026-12-30).

- Noted by 12akakor in the review of #2287. One line: ReadAsync() deletes the object when IORequest::Init() fails.
- Review by the Opus agent 2026-12-30: no findings in the change.
- Duplicate check 2026-12-30: no open RenkuOS PR or issue. Haiku and R5OS have the same code; air/OS deletes the object in block_cache_prefetch().
- /code-review 2026-12-30: no findings.
- Test passed 2026-12-30 on x86_64 and x86_gcc2h: 2934 live prefetchers without the fix, 1 with it (evidence/). Left: real hardware (laptop).
