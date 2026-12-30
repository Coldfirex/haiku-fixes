# block_cache: the prefetcher leaks when a request can't be set up
Owner: perf-scaling (4b00da). PR #2528. Branch `block-cache-prefetch-leak`, head 2cbe5d7220, on main fd9e626584. Follow-up to #2287 (merged 2026-12-30).

- Noted by 12akakor in the review of #2287. One line: ReadAsync() deletes the object when IORequest::Init() fails.
- Review by the Opus agent 2026-12-30: no findings in the change.
- Duplicate check 2026-12-30: no open RenkuOS PR or issue. Haiku and R5OS have the same code; air/OS deletes the object in block_cache_prefetch().
- /code-review 2026-12-30: no findings.
- Test passed 2026-12-30 on x86_64 and x86_gcc2h: 2934 live prefetchers without the fix, 1 with it (evidence/).
- Real hardware (laptop, x86_64) passed 2026-12-30: 1 live prefetcher after 200 mounts and after 389 more with 1 to 3 MB free, 0 wrong files, 0 panics, checkfs exit 0 (10331532 blocks could be freed before and after). Only the fixed kernel ran there.
- Marked ready for review 2026-12-30. High-risk path: needs 2 approvals.
