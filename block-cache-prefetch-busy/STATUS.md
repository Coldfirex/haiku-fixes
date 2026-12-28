# block_cache: a block recycled into the same prefetch (branch block-cache-prefetch-busy, DRAFT #2287)

- Fix: blocks are marked busy in Allocate(); the prefetch ends early when memory is low.
- x86_64 (VBox), test kernel that always recycles 512-byte blocks: 512 bad prefetches without the fix, 0 with it, 309,651 calls each (evidence/). Only the busy
  marking was in that build. Contents compared for the four large files only (names with spaces broke the check).
- Reviews: code reviewer no blockers, its two notes are in (early end, commit text); /code-review: nothing in this change.
- Dupcheck: no open PR touches the prefetcher; #2054 changes the same file elsewhere. Haiku has the same code.
- To do: memory really low (bcy-vbox.sh, queued), x86_gcc2h, a failing read, REVIEW.md pass, CI.
- Separate, seen by reading: mmc_disk refuses I/O without finishing the request (#1892 covers usb_disk); the prefetcher leaks if IORequest::Init() fails.

## 2026-12-27: with memory really low (x86_64, VBox, 1 to 2 MB free, six rounds; evidence/low-memory-*)
- Without the fix 718 bad prefetches, with it 0. All 2,404 files right after every mount in both builds. The early end ran at least 512 times, only after memory was low.
- An earlier try (21:00, 2026-12-26) filled memory with stress-ng, which was too slow on this VM: memory never got low. Two of its three runs (one without this change,
  one with the hash table change) stopped answering with the screen clock standing still. Not seen again in the later runs, cause unknown, no debugger output.
- To do: x86_gcc2h, real hardware (USB stick), a failing read.
- x86_gcc2h (VM 109, 2026-12-27 02:46-03:13), same test: without the fix 3,584 bad prefetches in 514,563 calls, with it 0 in 491,351; all files right in both. The early end ran at least 256 times.
  To do: real hardware (USB stick, needs the user), a failing read.

## Laptop run (2026-12-27), result in the PR
- XPS 15 9560, main 215231864f with #2249, #2271, #2272, #2273, #2287, #2351: all passed, no panics, `checkfs -c /boot` clean. No test-only change in the kernel and no run without the fixes,
  so it only shows no harm. Left: the last reviews.
