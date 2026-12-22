# bfs: don't keep the new size of a growing write that fell short (nvmm-audit)

Reported privately to the user by Akakor (GitHub 12akakor) while reviewing #1658; the user approved a public PR and
wants Akakor credited (Reported-by trailer with their public noreply address, thanks in the PR text).
Commit 8eb2fb19bd on main 88374a7ef7, local branch bfs-short-growing-write, not pushed.

Bugs (all checked on main 88374a7ef7):
1. Inode::WriteAt() sets the new size (SetFileSize + WriteBack) before file_cache_write(); a short copy (unmapped part of
   the user buffer, or a signal in the modified-page quota wait) returns B_OK with fewer bytes, and the transaction
   commits the full size: the unwritten tail reads old block contents (deleted files). Any user, no race needed.
2. On a failed copy WriteAt() releases fGapLock before the caller aborts the transaction: readers can see the new size
   meanwhile.
3. bfs_write_stat() ignores FillGapWithZeros() when ftruncate() grows a file.
Fix: after the copy, a growing write sets the size back to max(oldSize, pos + written) (oldSize on an error) in the same
transaction, under fLock, while fGapLock is still held exclusively; bfs_write_stat() returns the fill's error (the abort
reverts the size: TransactionDone(false) -> UpdateNodeFromDisk() also resets the file cache and map sizes).

## Duplicate search 2026-12-22
- RenkuOS: none of #1658 (readers vs unfilled blocks), #1681, #1718 (ENOSPC retry), #1788, #1572 covers it; #1772 (mine,
  file_cache + fat) names the BFS write_stat case in its text but changes only file_cache and FAT; it also shows a
  second trigger for 1 (signal during the quota wait cuts a buffer write short).
- Haiku master: WriteAt ignores the short count and even FillGapWithZeros()'s result; write_stat ignores the fill.
- AirOS: fixed inside the larger #225 rework, 909f62ea84 (ends the size transaction before the copy, then takes the size
  back in a new transaction to pos + written, or old size on error); write_stat checks the fill since 82f23060e2.
  Not ported (the rework changes journal locking); same rule for the size.
- R5OS main: same as Haiku.
- Merges cleanly with #1658, #1680, #1681, #1788, #1495, #1772; #1718 conflicts with main itself (rebase pending).

## Tests (plan)
bfsleak.c (this folder): fill free space with 0x02, delete; A) 20 x 512 KiB write with the second half unmapped,
B) 10 x ftruncate grow to 256 MiB under a 20 ms timer, C) 10 x 256 MiB write under the timer; each: size == what the call
reported, no 0x02 byte, other bytes as written. A/B stock vs fix: x86_64 VM 108 (b254, VBox build), 32-bit VM 109,
laptop USB; heavy stress (stress-ng filerace/hdd/iomix/revio soak, power cuts), full checkfs.
