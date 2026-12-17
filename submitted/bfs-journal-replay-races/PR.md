Title: bfs: fix journal races that can make replay skip or misread a log entry
Branch: bfs-journal-replay-races

After a crash, BFS replays the log entries between the log start and the log end in the superblock. Two ordering mistakes can make that go wrong:

- The log end was written to the superblock before the new log entry itself was flushed to the disk. A crash in between can leave a log end that covers blocks which were never written, and replay then works with whatever was there before. Now the drive cache is flushed first.
- A new entry was added to the list of entries only after the log end included it, with a drive cache flush in between. If the previous entry finished writing back in that window, `_TransactionWritten()` found no next entry and moved the log start to the log end, past the new entry. After a crash that entry was not replayed. Now the entry and the log end are published together under `fEntriesLock`, and `_TransactionWritten()` writes the superblock under the same lock.

This costs one more drive cache flush per log write; see the numbers below.

## Found by / Other systems

- **Found by:** crash tests while working on the BFS stalls in Haiku ticket #15585.
- **Other systems:** Haiku master, air/OS and R5OS have the same order as RenkuOS (checked 2026-12-16).

## Revert plan

Revert the commit. The on-disk format does not change, so volumes need no repair or conversion.

## How this was tested

- Race, x86_64 VM: a debug build reports when the log start moves past an entry that is neither in the list nor written back, with a 300 ms pause to widen the window. 4 workers, 13 runs of 120 s each: 7 hits before, 0 after. On the x86 gcc2 VM neither build hit it in 13 runs each.
- Hard resets on current main (f64d4b9480), together with a second journal fix that is not submitted yet ("bfs: flush the drive cache before moving the log start"): 12 VM resets in a row under stress-ng load (filerace, rename, dentry, metamix), volume never repaired in between. The volume mounted after every reset and checkfs found no used block marked as free. Some file names could not be read afterwards, with and without the changes, so **these two fixes do not stop that loss**; it has a different cause (freed blocks are used again too early) and gets its own PR:

| names that could not be read after 12 resets | before | both journal fixes |
|---|---|---|
| x86 gcc2, series 1 | 669 of 10516 | 946 of 8539 |
| x86 gcc2, series 2 | 4 of 7925 | 501 of 11490 |
| x86_64, series 1 | 284 of 8669 | 249 of 9773 |
| x86_64, series 2 | 932 of 16032 | not run |

The moment of the reset is random and the counts vary a lot between runs of the same build, so they show no difference in either direction.

- stress-ng without resets, both journal fixes plus #1511 and #1532: filerace, dir, rename, dentry and metamix, 2 runs of 1 minute each, on x86 gcc2 and x86_64. All completed, and checkfs was clean after each one. An earlier run without #1511 ended in the checkfs panic that #1511 fixes.
- Speed on real hardware (Dell XPS 15 9560, x86_64, USB hard disk Seagate 2 TB), 50000 small files in 100 folders, median of 3 runs: create 42.7 s before, 42.1 s after; delete 22.2 s before, 22.5 s after. `checkfs` clean after every run.

## Known limits

- The effect of the first change, a drive losing its cache, was not reproduced: a VM reset does not lose what the virtual disk has already accepted.
- SSDs were not measured.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
