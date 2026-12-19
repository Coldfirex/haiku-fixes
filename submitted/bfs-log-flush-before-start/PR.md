Title: bfs: flush the drive cache before moving the log start
Branch: bfs-log-flush-before-start (6391125047 on main 76688df9fd)

When the block cache reports a transaction as written, its blocks may still be in the drive's write cache. BFS then moved the log start past the transaction's log entry without flushing that cache. If the power fails before the drive has written the blocks, the transaction is neither complete on the disk nor replayed at the next mount.

`ReplayLog()` had the same gap: it wrote the replayed blocks and then marked the log as empty.

Now `_TransactionWritten()` flushes the drive cache first, before it takes `fEntriesLock`, so that a slow flush does not hold up new log entries. It flushes every time it is called: if the entry is not the first one in the log, the log start does not move yet, and the flush for the first entry covers these blocks again. `ReplayLog()` flushes before it marks the log as empty. This costs one more flush per written transaction, and one per replay.

## Found by / Other systems

- **Found by:** reading the journal code while working on the BFS stalls in Haiku ticket #15585.
- **Other systems:** Haiku master, air/OS and R5OS have no flush in `_TransactionWritten()` either (checked 2026-12-16).

## Revert plan

Revert the commit. The on-disk format does not change, so volumes need no repair or conversion.

## How this was tested

The hard resets and the speed runs were done on main f64d4b9480 (before #965) and build 3092, the soak on main 76688df9fd; #1563 was applied in all of them. This change and #1563 merge without conflicts in either order.

- Hard resets: 12 VM resets in a row under stress-ng load (filerace, rename, dentry, metamix), volume never repaired in between. The volume mounted after every reset, and `checkfs` found no used block marked as free and no block marked twice, in every round:

| names that could not be read after the resets | before | this change |
|---|---|---|
| x86 gcc2, 12 resets | 941 of 10070 | 1103 of 10043 |
| x86_64, 12 resets | 1910 of 13291 | 1564 of 16831 (first version) |
| x86_64, two runs of this version | | 5 of 2137 after 1 reset; 731 of 15346 after 10 resets |

Some names could not be read after a reset with and without the change, so **this change does not stop that loss**. It has a different cause (freed blocks are used again too early) and gets its own PR. The moment of each reset is random, and the counts vary a lot between runs of the same build. Both x86_64 runs of this version were stopped by the virtio network deadlock that #1529 fixes, not by BFS: the kernel debugger showed `net_server`'s SLAAC thread holding the `/dev/net/virtio/0` lock while waiting in `register_device_handler()`.

- stress-ng without resets on main 76688df9fd with #1563: filerace, dir, rename, xattr, dentry and metamix, 2 runs of 1 minute each, on x86 gcc2 and x86_64. All completed, and `checkfs` was clean after each run. On x86_64 #1511 and #1532 were applied too: without #1511 the first try ended in the `checkfs` panic that #1511 fixes.
- Speed on real hardware (Dell XPS 15 9560, x86_64, Seagate 2 TB USB hard disk): 50000 small files in 1 folder, median of 3 runs in rotating order, BFS add-ons renamed and mounted side by side on build 3092:

| | before | first version (flush under the lock) | this version |
|---|---|---|---|
| create | 32.2 s | 35.0 s | 33.0 s |
| delete | 17.3 s | 19.1 s | 19.7 s |
| longest single delete | 4.5 s | 4.2 s | 5.0 s |

`checkfs` was clean after all 9 runs. The flush costs about 10 % when deleting many files. Taking it out of the lock made no difference that could be measured; it is kept that way because it does no harm and does not block other writers while the drive flushes.

## Known limits

- There is no test that shows the bug itself: it needs a drive that loses its cache when the power fails, and a VM reset does not do that.
- Not changed here: the superblock with the new log start is not flushed before the freed part of the log is used again. A power failure could matter there when the log is almost full.
- SSDs were not measured.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
