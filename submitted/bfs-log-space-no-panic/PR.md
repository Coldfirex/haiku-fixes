When the BFS log is full and the disk no longer takes writes, for example because a USB stick was pulled, the kernel panics with "no space in log after sync". With this change the volume becomes read-only instead.

**Draft: this waits for #1855**, because it uses `_Fail()` from there. The branch is based on #1855's current head (81aeb14752), so until that is merged, the diff here also shows #1855's two commits. Only the last commit is this PR (1 file, +8 −3). It was split off from #1962, as @KevinAdams05 asked there.

## What is wrong

When the log has no room for a transaction, `_WriteLogEntry()` calls `cache_sync_transaction()` to write back the blocks of earlier transactions, which frees their log space. If these blocks cannot be written, the space stays in use, and BFS panics. The result of the sync was ignored.

## What changes

`_WriteLogEntry()` fails the journal with #1855's `_Fail()`, as it does after other log write errors. The transaction is aborted, and the volume becomes read-only. The message stays in the syslog.

Nothing changes while the sync frees enough space.

## Found by

Removing a USB disk while files were copied to it (#1448): `rm -> bfs_unlink -> Journal::Unlock`.

## Related

#2401 handles another panic after pulling a disk, in `block_cache_discard()`. Neither PR needs the other to build, but it takes both to stop the panics in the test below.

## Revert plan

Revert the last commit. The format on the disk does not change.

## How this was tested

Change class: high-risk path (file system, journal). It needs two approvals and a run on real hardware.

**This branch was not built or tested yet.** Tests on x86_64 and x86_gcc2h are still to come, and this stays a draft until they are done.

@KevinAdams05 tested the same code change, as commit 6aa15ce099e from #1962, by pulling a USB stick during `cp -r` in QEMU (x86_64, `main` 76ed459aa5c with #1855 and #1916, eight boots per image with up to five pulls each):

| Added to #1855 and #1916 | Boots that panicked |
|---|---|
| nothing | 7 of 8 |
| only this change | 8 of 8, all in `block_cache_discard()` |
| only #2401 | 3 of 8, all "no space in log after sync" |
| both | 0 of 8 |

The images with #2401 also had #2458, #2508 and #2226. The numbers are from [the comment on #1962](https://github.com/RenkuOS/Source/pull/1962).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
