# bfs-short-write: STATUS

## Problem
Inode::WriteAt() grows a file (SetFileSize + WriteBack in the transaction) before file_cache_write(). A short write
(partly mapped buffer, signal half way) kept the full new size: the end read old disk data. A write the file cache
stopped part way with an error failed although data was written. bfs_write_stat() ignored a failed
FillGapWithZeros() and returned 0 with old data in the file.
Found by the fatwr test written for the #1772 review (dcbeckman's cases): VM 110 x86_64 2026-12-21, BFS B 3/3 wrong
(write returned 1 MiB, size 2 MiB, 1 MiB of 0xAA), A 2-3 of 5 rounds wrong.
Standard: POSIX write(): the file offset and size advance by the bytes actually written; ftruncate(): the extended
part reads as zeros. Linux (generic_perform_write + ext4) trims blocks allocated past i_size after a short write
(ext4_truncate_failed_write); FreeBSD UFS ffs_write truncates back on error (IO_UNIT) / keeps only written bytes.

## Fix (c9130eda65, on main 4e920a21cf)
- WriteAt: if file_cache_write() wrote part and returned an error, return the part (B_OK); a short write that grew
  the file cuts it back with SetFileSize() to max(old size, end of what was written) (old size if nothing).
- A failed write needs nothing: bfs_write() does not finish the transaction, its abort runs
  Inode::TransactionDone(false) -> UpdateNodeFromDisk(), which also resets the file cache and map size.
- bfs_write_stat: return FillGapWithZeros()'s error; the transaction aborts and restores the old size.
Duplicate check: see IN-PROGRESS.md (none).

## Tests (running)
VBox build (kernel + bfs + fat from main and main + fix), VM 110 x86_64 bsw-110.sh: BFS scratch, fatgap 10 + fatow 3
+ fatwr, 2 runs each, nohup + poll + KDL capture, full serial log kept. VM 109 x86_gcc2 bsw-109.sh: the same, once each.
