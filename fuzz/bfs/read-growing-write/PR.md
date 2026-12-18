<!-- DRAFT, not posted. Branch bfs-read-growing-write-main: 850a43dd05 +
0b0a53a002 on main 76688df9fd (same patch-id c2fec66887a7 as the tested
363db6bf8a + 582d0c0136). Open before posting: the 32-bit ftg run (t129,
the user's OK. -->
bfs: don't let reads see a file's new blocks before they are filled

When a BFS file grows, `read()` can return the old contents of the new blocks: data from a file that was deleted earlier, possibly another user's. When the growth is an `ftruncate()`, a concurrent `write()` into the new range can also be lost.

Both come from the same gap. The file's size is raised and the new blocks are allocated first (in `Inode::SetFileSize()`, inside a transaction). Only after that are they filled: with the written data for a growing `write()`, with zeros for `ftruncate()`/`write_stat`. A read in between finds the range not cached and reads the blocks from the disk.

`Inode::WriteAt()` already has `fGapLock` for this between writers: a growing write holds it exclusively until its data is in the file cache, and other writes take it shared. Two paths did not take it:

1. **`bfs_read()`** now takes it shared, through the new `Inode::ReadFileAt()`. `Inode::ReadAt()` stays as it is for the internal reads of attributes and links, some of which run inside a transaction while the lock may be held.
2. **`bfs_write_stat()`** grows a file and then zeroes the new range after it has unlocked the inode. A write that saw the new size landed in the range and was then overwritten by the zeros. It now holds the gap lock exclusively for a size change, taken before the transaction, in the same order as `Inode::WriteAt()` (gap lock, transaction, inode lock).

## Found by / Standard / Other systems

- **Found by:** `file_cache_truncated_read_test` (from the file cache work) after filling the volume's free space with a known byte. That byte came back in reads of a range a growing `pwrite()` was filling, on the nightly's kernel as well. The `ftruncate()` half was found by reading the code; the test below then showed it.
- **Standard:**
  - POSIX XSH 2.9.7 (Thread Interactions with Regular File Operations): `read()` and `write()` on a regular file are atomic with respect to each other, so a read sees all of a write or none of it.
  - XSH `ftruncate()`: when a file is extended, the new part reads as zeros.
  - Neither allows the old contents of reused blocks to come back.
- **Other systems:**
  - Linux raises `i_size` only after the data is in the page cache (`generic_perform_write()`), and its file systems don't expose unwritten blocks: ext4 marks them unwritten, and XFS converts them only after the data is written. An extending `truncate()` makes a hole that reads as zeros, under `i_rwsem`.
  - Haiku has the same code as RenkuOS here and has no `fGapLock` at all.
  - The AirOS fork (airos-works/haiku 82f23060e2) holds the gap lock in `bfs_write_stat()` in the same way as the second commit, but its `bfs_read()` takes no lock either.

## Revert plan

Revert both commits; nothing depends on them and nothing on disk changes. The second commit can also be reverted alone: reads during a growing `write()` stay correct, and only `ftruncate()` growth loses writes and shows old data again.

## How this was tested

The kernel and BFS were built from the same tree for each variant, and the md5 of the loaded kernel and BFS add-on was checked after each restart.

Unless noted, the runs below had the file cache fix "don't let a truncate make a read return stale data" (not merged) stacked in both the before and the after build. The soak ran without it, on main.

- **Growing writes (`ftr`):** a scratch volume's free space was filled with 0x02 and the file deleted; then one process grew a file with `pwrite()` while 3 others read it, 45 s per round, 3 rounds.
  - Laptop (x86_64, real hardware, USB disk): before, 9 / 10 / 9 wrong reads, every one 0x02. After: 0 / 0 / 0.
  - x86 gcc2 VM: before, 1 / 3 / 7. After: 0 / 0 / 0.
- **Growing with `ftruncate()` (`ftg`, x86_64 VM):** a file holding 128 MiB of 0x02 is truncated to 0 and grown back to 128 MiB with `ftruncate()`. While it grows, 3 threads read random 64 KiB ranges below the new size, and one writes 4 KiB of 0x55 at random places once `fstat()` shows the new size, checking them after `ftruncate()` has returned. 3 x 60 s.
  - Before: 6783 / 7620 / 7819 reads returned 0x02, and 2808 / 3125 / 3245 writes were lost.
  - After: 0 and 0 in each round. The readers and the writer now wait for each growth, so there are fewer operations per growth, all issued while it ran.
  - x86 gcc2 VM: before, 22509 / 24805 / 19341 wrong reads and 8336 / 8694 / 7392 lost writes; after, 0 and 0.
- **Cost:** 4000 appends of 64 KiB while `cat` reads the file in a loop for 20 s. x86_64 VM: 11 s with 469 reads before, 12 s with 514 after (8 s and 7 s without the reader). x86 gcc2 VM: 12 s / 341 before, 11 s / 350 after. Laptop: 13 s after.
- **`stress-ng` (hdd, iomix, filerace, mmap, seek, 60 s each, laptop and x86 gcc2 VM):** 0 failures before and after.
- **Soak (x86_64 VM):** both commits on main with #1657 (vfs: free a removed node's pages before the file system removes it, which main needs for this soak to run past 5 minutes). 6 x 300 s of `stress-ng` (revio, filerace, hdd, dentry/rename/unlink/dir/link, mmap, vm) on a 4 GiB scratch disk and /boot together, with copies checked by md5.
  - 1300 copies, 0 bad, no panic, contents the same after a remount.
  - `checkfs -c` of both without an error; /boot had the same counters before, after and after a restart.
  - One revio worker failed once with `ENOSPC` on the 4 GiB disk, as it does in the same soak without this change.
- `checkfs -c` after every test volume above: 0 not allocated, 0 already set, 0 could be freed.

## Known limits

- Reads through `mmap()` go to the file cache without `bfs_read()` and are not covered.
- Attributes can grow through `WriteAttribute()`, and `Attribute::Read()` takes no gap lock. That is left for a follow-up with its own test.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
