# block_cache: count detached transactions correctly, and let block_cache_discard() fail

**High-risk change:** block cache and BFS allocation.

## Summary

Two related problems in the block cache, one commit each:

- **Wrong block counts after `cache_detach_sub_transaction()`.** Its counters could be wrong if blocks had been discarded or were empty before the transaction. If the count of the old transaction was too high, it never reached zero: the transaction was never reported as written, and its space in the log was never freed. A transaction without any blocks left was never reported either. The blocks that really go to each transaction are now counted, and a transaction without blocks is reported as written at once.
- **`block_cache_discard()` could not fail.** It writes blocks of a previous transaction first, but ignored errors, so a block that could not be written ran into an `ASSERT`. BFS calls it for every allocation, so one failing write could stop the system. It also panicked if a block had been changed both in the current sub transaction and in its parent, which can happen on a volume with a damaged block bitmap. It now returns an error in both cases, before it discards the block, and BFS aborts the transaction. A block that could not be written stays in its previous transaction and is written later.

#2402 calls `block_cache_discard()` for each allocation in ext2, and needs this change.

air/OS has already fixed the counts and the transaction without blocks in its commit 636cf4a76034, as part of a larger change that also makes sub transactions faster. This is a separate, smaller fix; I plan to port the faster sub transactions in another pull request.

## What to know for the review

- `block_cache_discard()` now returns a `status_t` instead of nothing. FAT ignores the result, as before, and so does BFS when it resizes a volume.
- ABI: only the return value is new; the name and the arguments stay the same. Add-ons that were built before keep working, because they ignore the result. The new `bfs` add-on needs the kernel from the same build, because an older kernel returns no value for it to check.
- The error is always `B_IO_ERROR` if the write failed, because `B_DEVICE_FULL` has a special meaning when BFS allocates blocks.
- Not changed: if a block was changed in the main transaction and discarded in the sub transaction, the change is never written. If the system crashes before the sub transaction is in the log, it can be lost.
- The block cache of the fs_shell also returns the errors, but still counts the blocks in the old way.

## Revert plan

Revert both commits. The on-disk format does not change. #2402 has to be reverted first, if it is merged.

## How this was tested

`block_cache_test` has nine new cases. Each was also run on its own, as the test stops at the first error. Five runs each on an x86_64 VM ([results](https://github.com/Coldfirex/haiku-fixes/blob/main/submitted/block-cache-discard/evidence/block_cache_test-x86_64.txt)):

| Cases | Old code | With this change |
|---|---|---|
| All | hangs, 5 of 5 | passes, 5 of 5 |
| 1: empty block in main | hangs, 5 of 5 | passes, 5 of 5 |
| 2: empty block in main, changed in sub | passes, 5 of 5 | passes, 5 of 5 |
| 3 to 7: wrong counts, or transaction never finished | each fails, 5 of 5 | each passes, 5 of 5 |
| 8 and 9: the two errors of `block_cache_discard()` | not run | each passes, 5 of 5 |

The old code has no return value to test in cases 8 and 9, so its two panics were found by reading and not reproduced.

This test is not built for x86_gcc2h.

**BFS with forced detaching:** a normal stress run never reached the code that detaches sub transactions. For this test, both builds (`main` at 7be645aa65) have [a small patch](https://github.com/Coldfirex/haiku-fixes/blob/main/submitted/block-cache-discard/bfs-forced-detach.diff) that makes BFS detach a sub transaction as soon as a transaction has 24 blocks, and that counts how often the old counts would be wrong. `stress-ng` ran 16 times on BFS volumes of 40 MB and 1 GB (`filerace`, `dir`, `rename`, `dentry`, `metamix`, 50 seconds each). After each run the volume was mounted again, 200 files were compared, and `checkfs -c` ran.

| BFS with forced detaching | x86_64 | x86_gcc2h |
|---|---|---|
| Without this change | panic in the first run, "no space in log after sync" | the same |
| With this change | 48 of 48 checks right, no panic | 48 of 48, no panic |

In the runs with this change, the old counts would have been wrong for about two thirds of the first 32768 detached sub transactions (21437 on x86_64, 22301 on x86_gcc2h).

**BFS and ext2 without forced detaching:** the same BFS stress run, with the build for #2402 (`main` at 7be645aa65 with this change, #2375, #2396 and #2402): 48 of 48 checks right on x86_64 and x86_gcc2h in VMs, and on a laptop (x86_64, real hardware). The ext2 tests of #2402 also ran with this build on all three. There was no panic. All volumes were image files. The checksums of the loaded files were compared with the build before each run.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


