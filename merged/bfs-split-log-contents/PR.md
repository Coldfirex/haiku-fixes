**High-risk change:** BFS journal.

## Summary

When a transaction is too large for the log, BFS splits it: the main part is logged, and the last sub-transaction is kept for the next log entry. The list of logged blocks was right, but their contents came from `block_cache_get()`, which returns the newest ones. For a block that both parts changed, the log entry also got the changes of the sub-transaction.

This does no harm as long as the system keeps running, because the blocks are later written in place with the right contents. After a crash or power loss before the next log entry is complete, replaying the log restores only a part of the sub-transaction.

The contents now come from `cache_next_block_in_transaction()`, which already returns those of the main part when the transaction is split. `RunArrays` keeps them in the same order as the blocks.

This is ported from R5OS, which found and fixed the problem (their issue 5862, commit f02d74ba273b). Their commit changes more than this; only the part for this problem is ported, and R5OS is the author of the commit here.

## What to know for the review

- `_WriteLogEntry()` no longer takes references to the blocks while it writes them. They belong to the open transaction, so the block cache keeps them, and their contents do not change while the journal is locked.
- The inner loop over the length of a run is gone. `_AddRun()` only accepts runs with a length of 1.
- #1855 and #2535 change the same loop. Whichever is merged later has a small conflict there; I will resolve it.
- ext2 has similar code. This does not change it.

## Revert plan

Revert the commit. The on-disk format does not change, and nothing else depends on it.

## How this was tested

On 2026-12-30, on x86_64 and x86_gcc2h VMs and on a laptop (x86_64). The checksums of the loaded kernel and `bfs` were compared with the build before each run. A normal stress run rarely splits a transaction, so all test builds have a small patch that forces it on the test volumes, and a counter that compares each logged block with the contents of the main part. BFS was on image files.

**Stress run** (`stress-ng` filerace, dir, rename, dentry and metamix on volumes with a small and a large log; after each run unmount, mount, compare 200 older files, `checkfs`). The builds are `main` (710fed69985) with #2401, without and with this change:

| | without this change | with this change |
|---|---|---|
| x86_64 VM: blocks in split entries with contents of the next entry | 76859 of 942921 | 0 of 1001782 |
| x86_gcc2h VM: the same | 81645 of 998442 | 0 of 1106694 |
| Laptop: the same | not run | 0 of 1654603 |
| Checks right | 48 of 48 on both VMs | 48 of 48 on both VMs and the laptop |

There were no panics. The checks also pass without this change, because the wrong contents only matter when the log is replayed.

After two small review notes were fixed (`!=` with an ASSERT in the search for the run, and both lists kept in step when memory runs out), the stress run was repeated with the current version on both VMs on 2026-12-31: 48 of 48 checks right on each, no panics, and 0 of 1087143 (x86_64) and 0 of 1158279 (x86_gcc2h) blocks in split entries with contents of the next entry. The case where memory runs out was checked by reading only. The laptop run and the 40 rounds below are from before these two changes.

**Log failure and replay:** 40 short rounds in which the log runs out of space, so the volume becomes read-only; then unmount, mount (which replays the log) and `checkfs`. These builds have #1855 and #2535, without which this case panics:

| Rounds in which `checkfs` stopped with an error | without this change | with this change |
|---|---|---|
| x86_64 VM | 24 of 40 | 0 of 40 |
| x86_gcc2h VM | 26 of 38 | 0 of 40 |

In most of the damaged rounds, `checkfs` could not open an inode. The older files were right in all rounds. With this change, `checkfs` only found blocks that could be freed. The x86_gcc2h run without this change was on a slightly older `main` (fdd082bfba9), and ended in round 39 with the ASSERT in `cache_detach_sub_transaction()` that #2401 is about; #2401 was not in these builds.

**Not tested:** a real power loss, and the replay on the laptop.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

