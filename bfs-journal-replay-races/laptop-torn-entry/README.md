# A torn journal entry damaged the laptop's indices (2026-12-15/16)

NVMe boot volume, 2 KB blocks, log 4096 blocks. The machine crashed at about
21:47 (test package; nightly's bfs e4be21fa, so unchanged stock bfs), was found
with a black screen and switched off and on by the user. Since then the indices
"size" (34723) and "name" (34624) are damaged and creating files fails.

Read from the disk, read-only, 2026-12-16 06:22:
- 9 blocks of the two index streams hold inodes of other files: 35875431 to
  35875439, one after the other, in ascending order of the overwritten blocks
  (40257 40692 41426 41527 42187 42302 42303 42304 43977).
- The log still has the entry: run array at log block 447, 107 blocks, naming
  all 9. For exactly these 9 its data area (log blocks 463-471) holds these 9
  inodes. Log block 472, for block 44037 of the name index, holds the run array
  of another entry, so that one was overwritten with a run array.
- So the run array of entry 447 was on disk, but at least 463-472 of its data
  were not: they hold an older entry. The replay at the next boot copied them.
Explanation that fits: the log end covered the entry before its data had been
flushed from the drive's cache. That is the first point of
bfs-journal-replay-races.patch (flush before the superblock gets the new log
end). Not shown: that nothing else can tear an entry, e.g. the drive itself.

Extent: of the 107 blocks, all that carry their own number (inodes) and are
outside the two indices are in their right place, and checkfs -c finds no wrong
bitmap bits. A wrong tree node in the right tree could not be told apart.

Not caused by the image-file fix as far as visible: the log is written and
replayed by bfs directly. The crash itself is still unexplained.
Raw data (log, both index streams) is kept on the PC only: it has file names.
BFS has no checksum over a log entry, so replay cannot notice this by itself:
possible later hardening.
