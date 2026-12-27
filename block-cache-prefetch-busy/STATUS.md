# block_cache: a block recycled into the same prefetch (branch block-cache-prefetch-busy, DRAFT #2287)

- Fix: blocks are marked busy in Allocate(); the prefetch ends early when memory is low.
- x86_64 (VBox), test kernel that always recycles 512-byte blocks: 512 bad prefetches without the fix, 0 with it, 309,651 calls each (evidence/). Only the busy
  marking was in that build. Contents compared for the four large files only (names with spaces broke the check).
- Reviews: code reviewer no blockers, its two notes are in (early end, commit text); /code-review: nothing in this change.
- Dupcheck: no open PR touches the prefetcher; #2054 changes the same file elsewhere. Haiku has the same code.
- To do: memory really low (bcy-vbox.sh, queued), x86_gcc2h, a failing read, REVIEW.md pass, CI.
- Separate, seen by reading: mmc_disk refuses I/O without finishing the request (#1892 covers usb_disk); the prefetcher leaks if IORequest::Init() fails.
