# fat: stress-ng --hdd writes fail with EIO, page writer "Failed to write page: General system error"

Status: open, found 2026-12-18, not investigated yet.

## Seen
- VM 108 x86_64, STOCK 2732 (kernel d4292f36, fat 46de2b16), fresh 4 GiB FAT32 volume (mkfs -t fat),
  `stress-ng --hdd 2 --hdd-bytes 256m --timeout 300s --verify` plus 32 MiB copies alongside: both hdd
  stressors "write failed, errno=-2147483647 (I/O error)", "passed: 0; failed: 2". Syslog: many
  "PageWriteWrapper: Failed to write page 0x...: General system error". Volume 3.9 of 4.0 GiB free, so not
  ENOSPC.
- Same with all our FAT fixes (gap-fill, fsync, extendfile flush, rename, dir buf merge) in the light soak's
  hdd and mmapmix phases, while filerace/meta/mmap passed.
- The same stress-ng hdd settings pass on BFS (/boot) in the same runs.

## Next
Find which FAT path returns B_ERROR to the page writer (dosfs_io / get_file_map for a range past the
cluster chain, e.g. after ftruncate or a sparse write - stress-ng hdd uses seeks, truncates, fsync,
readahead). Then fix, A/B on both architectures. Ties in with page-writer-failed-writes (how the VM handles
the failed writes).

## 2026-12-19
- 32-bit (VM 109, spinning disk), same fixes: hdd PASSED on FAT in both hdd phases. So far x86_64-only (VM
  108 = SSD), or timing-dependent.
- Debug round 1 (VM 108, branch fat-dbg-filemap e7e171baa1, not for submission): no error from any
  dosfs_get_file_map() return and no failed file_cache_write() status, yet hdd writes still got EIO. So the
  EIO is dosfs_write()'s "*length == 0 after file_cache_write() returned B_OK" case, and the page writer's
  "General system error" is either a short transfer (PageWriteTransfer::SetStatus: file map gave no vecs,
  i.e. map size below the page) or a page removed from its cache (file shrank). Round 2 (f4dc305398)
  prints which, and the zero-length writes, running on VM 108.

## Cause found (2026-12-19): negative ftruncate -> see vfs-truncate-negative
Debug round 2: the EIO writes had de_FileSize = (u_long)-1. stress-ng --hdd calls ftruncate(fd, -1) on an
empty file; nothing rejected the negative size and FAT set the size to ULONG_MAX without clusters, so every
later write wrote nothing. Page writer messages were "short transfer 0 of N pages" for the same files.
32-bit passes stress-ng hdd, but has the same bug: there the size becomes 4294967295 and later
writes still work (corrected 2026-12-19 after the VM 109 run; the earlier guess was wrong).

## Resolved 2026-12-19: fixed by #1686 (submitted/vfs-truncate-negative), tested both archs + laptop.
