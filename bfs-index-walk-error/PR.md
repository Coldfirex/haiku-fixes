bfs: do not fail an index update when the stale entry walk fails

Follow-up to #1614, from 12akakor's review there. #1614 walks a `size` or `last_modified` index to remove an entry that a crash left behind. If the walk itself fails, for example in a damaged index, `Index::_RemoveByValue()` returned that error, and the index update failed with it, and so did the `close()` or `ftruncate()` that made it. Before #1614 the update went on.

Now a failed walk is logged ("Could not walk the index to remove inode ...") and the update goes on as before, with the stale entry left behind. Only a failed `Remove()` still fails the update, since it can change the tree.

## Revert plan

Revert the commit; nothing depends on it, and nothing on disk changes. An error while walking a damaged index then fails the update again, as with #1614 alone.

## How this was tested

The #1614 crash test builds already had this commit: 300000 small files, a hard reset with no sync, then append + close. Results on a laptop with a USB hard disk (x86_64), an x86 gcc2 VM and an x86_64 VM: the stale entry is removed, the first update after the crash walks the index once (4.25 s, 2.4 s, 1.8 s), and `checkfs -c` is clean every time. The walk-error path itself is not reached by these tests, because the index was not damaged.

Soak on the x86_64 VM: main 41e3a916cf plus #1495, #1657 and #1772 plus this change, `stress-ng` filerace, hdd, metadata and mmap loads, 4 x 5 minutes on a BFS scratch disk and the boot volume at once. The second run ran to the end, every stressor passed, no panic, and `checkfs -c` was clean on both volumes. The first run hung in a known deadlock between the I/O notifier and the BFS journal, outside the index code: it is fixed separately and that fix was not in this build.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
