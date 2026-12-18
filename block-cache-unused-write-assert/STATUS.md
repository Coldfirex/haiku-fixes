# block_cache: ASSERT block->CanBeWritten() when an unused dirty block is reused (32-bit, FAT)

Status (2026-12-18): seen once, not analysed to the end, not fixed.

## Seen
VM 109 x86_gcc2 (spinning disk), control build of the FAT soak of vfs-notifier-vnode-free: main 1bc93cc89c +
#1615 + #1657 (kernel_x86 defa9e75, fat d6c6fd38; the notifier fix is NOT in it; #1592 block-cache-failed-read
is NOT in it). At the very start of the soak (stress-ng making its temp dir on the 4 GiB FAT scratch disk):
PANIC: ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten()
stress-ng mkdir -> dir_create -> dosfs_walk -> msdosfs_lookup_ino -> bread -> getblkx ->
block_cache_get_writable -> get_cached_block -> NewBlock -> _GetUnusedBlock -> BlockWriter::WriteBlock ->
BlockWriter::Add -> ASSERT. evidence/panic-109-x86_gcc2-2026-12-18.txt

## What it means
_GetUnusedBlock() writes a dirty block it takes from the unused list ("can only happen if no transactions are
used", as with FAT) if it is not busy_writing and not discard. CanBeWritten() also wants !busy_reading and, without
transactions, !is_writing. So an unused, dirty block was busy_reading or is_writing. is_writing is set in
get_writable_cached_block() and cleared when the last reference goes (put_cached_block slow path); the lock-free
put/get paths (put_cached_block under the read lock, block_cache_get_etc) look consistent on reading. Not found yet.
Candidates to check: a block whose read failed (busy_reading left set: #1592 fixes such a case), and the
"cleared" path of get_writable_cached_block() (busy_reading set and the lock dropped while zeroing).

## Duplicate check (2026-12-18)
RenkuOS PRs "CanBeWritten": none. hf: not seen before. Upstream Haiku master block_cache.cpp: no newer commit
than the ones RenkuOS has (38f6c0f8d1).

## Next
Try to reproduce (32-bit FAT, the soak's first phase) with and without #1592; KDL: the block (cached_block
fields) before the reset.
