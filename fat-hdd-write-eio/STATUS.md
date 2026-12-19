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
