Title: bfs: flush the drive cache before moving the log start
Branch: bfs-log-flush-before-start

DRAFT, not ready: lines marked OPEN need results.

When the block cache reports a transaction as written, its blocks may still be in the drive's write cache. BFS then moved the log start past the transaction's log entry without flushing that cache. If the power fails before the drive has written the blocks, the transaction is neither complete on the disk nor replayed at the next mount.

`ReplayLog()` had the same gap: it wrote the replayed blocks and then marked the log as empty.

Now the drive cache is flushed before the superblock is written in both places. This costs one more flush each time the log start moves, and one per replay.

## Found by / Other systems

- **Found by:** reading the journal code while working on the BFS stalls in Haiku ticket #15585.
- **Other systems:** Haiku master, air/OS and R5OS have no flush in `_TransactionWritten()` either (checked 2026-12-16).

## Revert plan

Revert the commit. The on-disk format does not change, so volumes need no repair or conversion.

## How this was tested

- Crash tests from 2026-12-01 on both VMs, without the flush in `ReplayLog()`: 20 of 20 crashes left a clean volume with and without the change. On a nearly full volume BFS was damaged within two crashes, with and without the change; that is a separate bug.
- OPEN: hard resets and stress-ng file system stressors on current main, x86 gcc2 and x86_64, with "bfs: fix journal races that can make replay skip or misread a log entry" applied too. This covers the flush in `ReplayLog()`.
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
