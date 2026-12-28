## Problem

BFS and FAT have no holes in files. When a file grows by `ftruncate()` or by a write past its end, the file system fills the new part with zeros through `file_cache_write()` with a NULL buffer. If the disk's modified-page quota is full, the fill waits in `ModifiedPageQueue::WaitIfOverQuota()` with `B_CAN_INTERRUPT`, so any caught signal (an interval timer, stress-ng's run timer) ends it half way. By then the file already has its new size, and the part not yet filled shows whatever the disk held there, for example the data of deleted files:

- BFS: `bfs_write_stat()` ignores the fill's error, so `ftruncate()` returns 0 with old data in the file.
- FAT: `ftruncate()` returns `EINTR` but keeps the new size; a write past the end only logs the failed fill and succeeds, with old data in the gap.

A test program that fills 1 GiB with 0xAA, deletes it, and then grows a file to 512 MiB under a 20 ms interval timer (empty handler, no `SA_RESTART`) saw this in every run: on FAT up to 20 of 20 calls left old data (4 to 456 MB of 0xAA each), on BFS 1 or 2 of 20, one of them with no error at all.

## Fix

Two commits.

`file_cache`: a fill without a buffer waits for the quota with `B_KILL_CAN_INTERRUPT`, so only a kill ends it, and then the process is gone. It also waits at most one second: the file system may hold a lock (the BFS journal, in `bfs_write_stat()`) that the page writers need before the queue can get under its quota. After the timeout the fill goes on over the quota for the rest of that call; the quota is best effort already, as the comment above the wait says. Writes from a buffer are unchanged: any signal still ends them, and they return what they wrote.

`fat`: when a fill fails anyway (a kill, an I/O error), `dosfs_wstat()` and `dosfs_write()` give the file its old size back (`_dosfs_undo_grow()`, which truncates with `detrunc()`), so no old data stays readable. `dosfs_write()` now fills the gap before it writes the data, and does not write the data if the fill failed.

`fat` also checks the result of `file_cache_write()` in `dosfs_write()` (found by @dcbeckman in review). Before, a write that a signal stopped before it wrote anything reported the whole request as written, and after a short write the file kept the full grown size with old data at its end. Now a write that wrote nothing fails and gives the file its old size back; a short write returns what it wrote and cuts the file back to the end of it, not below its old size.

## Depends on

#1593 and #1657. Without them, main hangs under the stress test below, with
or without this change: a writer holds the BFS journal in `WaitIfOverQuota()`, the vnode undertaker waits for the journal, and the page writers loop on the removed file's busy vnode. On main a signal sometimes breaks that cycle, at the price of the bug above. Without its one-second limit, an earlier version of this change made the cycle permanent through the zero fill (a laptop hung that way); with the limit, a fill cannot hold it for long, but other writers still can until #1593 and #1657 are in.

## Found by

stress-ng 0.21.04 `--revio 2 --verify` on a FAT disk failed in every run with "revio: ftruncate failed ... Interrupted system call", and the test program above showed what the failed calls leave behind.

## Standard

POSIX `ftruncate()`: "If the file previously was smaller than this size, ftruncate() shall increase the size of the file and the extended area shall appear as if it were zero-filled." POSIX `lseek()`: after data is written past the end, "subsequent reads of data in the gap shall return bytes with the value 0 until data is actually written into the gap." POSIX lists `EINTR` for `ftruncate()`; my reading is that a call that fails must still not leave other files' data in the file.

## Other systems

- Haiku master has the same file cache wait and the same FAT code.
- air/OS waits for the quota for at most 10 s, with `B_CAN_INTERRUPT`, for all writes (from the commit that is in part #1593 here); a signal still ends a zero fill there, and its FAT code is the same as here.
- R5OS has the same code as Haiku.
- Linux: `cont_expand_zero()` stops only on `fatal_signal_pending()`, and `balance_dirty_pages()` sleeps `TASK_KILLABLE`: only a kill ends a fill.
- FreeBSD msdosfs: `deextend()` zeroes the new clusters (`extendfile()` with `DE_CLEAR`) before it sets the new size.

## Revert plan

Revert the two commits (or only the `file_cache` one; the FAT commit is safe on its own). No on-disk format, ABI or API change. After a revert, a signal can again leave old data in a file that grows.

## How this was tested

Kernel, bfs and fat built from the same tree for base and fix, installed as the haiku package; the md5 of each file in /boot/system was checked against the build before every run. Test program: 10 rounds of `ftruncate()` to 512 MiB and 10 of a 1-byte write at 512 MiB, each followed by a scan for non-zero bytes, after 1 GiB of 0xAA was written and freed. Soak: stress-ng `--revio 2` 10 minutes on a 4 GiB FAT disk alone, then 10 minutes on it and on /boot together.

Base = main d0cd3af7f9 + #1593 + #1657, fix = base + this change:

- VM, x86_64 (SSD): test program base: FAT 2 of 20 calls with old data, BFS 1 of 20 (no error returned); fix 0 and 0, no `EINTR`. Soak: base FAT revio failed 4 of 4 (`EINTR`, `ENOSPC`), fix passed 4 of 4; /boot passed in both; no hang; `checkfs -c /boot` 0/0 before and after.
- Laptop, x86_64 (NVMe /boot, FAT32 partition on a USB disk), stock build vs fix: test program stock: FAT 20 of 20 calls with old data, /boot 1 of 20; fix 0 and 0. Soak with the fix: all passed, no hang, no panic; `checkfs -c /boot` 0/0 at every stage.
- VM, x86_gcc2 (spinning disk): on this base, every run (base and fix) panicked within a minute in `block_cache::_GetUnusedBlock()` (`ASSERT FAILED ... block->CanBeWritten()`, or a page fault at 0x8), an unrelated block cache bug I will send separately. With a fix for that added to both: soak, 2 runs each, base FAT revio failed 4 of 8 (`EINTR`), fix 0 of 8; /boot passed in both; no panic, no hang; `checkfs -c /boot` 0/0 before every run.

Review fix (base = main d0cd3af7f9 + #1593 + #1657 + this change as first posted, fix = with the review fix; only the fat binary differs). Test program: fill and free 1 GiB of 0xAA; append 2 MiB 3 times from a buffer whose second MiB is unmapped; then 5 rounds of 40 appends of 16 MiB under a 20 ms timer, comparing the sum of the returned sizes with the file size and scanning every byte:

- VM, x86_64: first version: FAT 3 of 3 unmapped-buffer appends left 1 MiB of old data; 5 of 5 timer rounds wrong (reported total below the file size, 159 to 478 MB of wrong bytes, no `EINTR` ever returned). Review fix: 3 of 3 and 5 of 5 right; rounds 3 to 5 got 31 `EINTR` and 25 short writes, and the file size always matched the returned total.
- VM, x86_gcc2 (with the block cache fix, as above): first version: FAT 3 of 3 and 3 of 5 wrong; review fix: 3 of 3 and 5 of 5 right (11 `EINTR`, 25 short writes). `checkfs -c /boot` 0/0 before and after.
- Overwrites that end before the end of the file must not run the undo: 20000 random 4 KiB overwrites and 20000 1-byte overwrites at offset 0 of a 64 MiB FAT file, 3 rounds, before (an earlier push of the review fix that undid on every such write) and after: x86_64 0.093-0.129 s and 0.075-0.099 s before, 0.023-0.037 s and 0.012-0.014 s after; x86_gcc2 0.100-0.132 s and 0.087-0.106 s before, 0.033-0.038 s and 0.018-0.022 s after. The size stayed 64 MiB in every round.

Earlier, on main + #1593 + #1615 + a block cache change, with the first version of this change (no one-second limit): VM x86_64 soak base 4 of 8 FAT instances failed, fix 0 of 8; VM x86_gcc2 base 7 of 8, fix 0 of 8; test program on both architectures 0 calls with old data with the fix.

## Known limits

- A zero fill that waits while the page writers make no progress goes on over the quota after one second, so it can dirty more memory than the quota allows. Writes from a buffer still wait without a limit (#1593 covers the case seen here).
- If the file's size was changed by someone else while the fill ran, the FAT undo leaves the file alone.
- BFS still ignores a failed fill in `bfs_write_stat()` (an I/O error, a kill); that is for a separate change.
- BFS has the same short-write problem in `Inode::WriteAt()` (the test above shows it with and without this change); that is for the same separate change.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)



