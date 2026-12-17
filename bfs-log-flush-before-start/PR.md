Title: bfs: flush the drive cache before moving the log start
Branch: bfs-log-flush-before-start

When the block cache reports a transaction as written, its blocks may still be in the drive's write cache. BFS then moved the log start past the transaction's log entry without flushing that cache. If the power fails before the drive has written the blocks, the transaction is neither complete on the disk nor replayed at the next mount.

`ReplayLog()` had the same gap: it wrote the replayed blocks and then marked the log as empty.

Now the drive cache is flushed before the superblock is written in both places. This costs one more flush each time the log start moves, and one per replay.

## Found by / Other systems

- **Found by:** reading the journal code while working on the BFS stalls in Haiku ticket #15585.
- **Other systems:** Haiku master, air/OS and R5OS have no flush in `_TransactionWritten()` either (checked 2026-12-16).

## Revert plan

Revert the commit. The on-disk format does not change, so volumes need no repair or conversion.

## How this was tested

- Hard resets on current main (f64d4b9480), with the other journal fix applied too: 12 VM resets in a row under stress-ng load (filerace, rename, dentry, metamix), volume never repaired in between. The volume mounted after every reset and checkfs found no used block marked as free. Some file names could not be read afterwards, with and without the changes, so **these two fixes do not stop that loss**; it has a different cause (freed blocks are used again too early) and gets its own PR:

| names that could not be read after 12 resets | before | both journal fixes |
|---|---|---|
| x86 gcc2, series 1 | 669 of 10516 | 946 of 8539 |
| x86 gcc2, series 2 | 4 of 7925 | 501 of 11490 |
| x86_64, series 1 | 284 of 8669 | 249 of 9773 |
| x86_64, series 2 | 932 of 16032 | not run |

The moment of the reset is random and the counts vary a lot between runs of the same build, so they show no difference in either direction.

- stress-ng without resets, both journal fixes plus #1511 and #1532: filerace, dir, rename, dentry and metamix, 2 runs of 1 minute each, on x86 gcc2 and x86_64. All completed, and checkfs was clean after each one. An earlier run without #1511 ended in the checkfs panic that #1511 fixes.
- Speed on real hardware (Dell XPS 15 9560, x86_64, USB hard disk Seagate 2 TB), 50000 small files, median of 3 runs, measured without the flush in `ReplayLog()`, which only runs when a volume is mounted after a crash:

| | before | this change | with the journal races fix too |
|---|---|---|---|
| 100 folders, create | 42.7 s | 43.5 s | 43.5 s |
| 100 folders, delete | 22.2 s | 23.9 s | 23.9 s |
| 1 folder, create | 33.8 s | not measured | 36.8 s |
| 1 folder, delete | 18.5 s | not measured | 19.8 s |
| 1 folder, longest single delete | 2.8 s | not measured | 4.4 s |

`checkfs` was clean after every run.

## Known limits

- There is no test that shows the bug itself: it needs a drive that loses its cache when the power fails, and a VM reset does not do that.
- Not changed here: the superblock with the new log start is not flushed before the freed part of the log is used again. A power failure could matter there when the log is almost full.
- SSDs were not measured.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
