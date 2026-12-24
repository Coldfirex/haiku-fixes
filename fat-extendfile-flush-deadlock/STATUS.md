# FAT: extendfile() flushes the file's own cache with the node lock held (deadlock)

Status (2026-12-18): found, not fixed. Stock code (also upstream Haiku, R5OS, air/OS: same vn_fsync_buf()).

## Found by
The FAT soak of vfs-notifier-vnode-free (perf-scaling), VM 108 x86_64 (SSD), control build = main 1bc93cc89c +
#1615 + #1657 (kernel 72171e5a, fat d9ca9897; the notifier fix is NOT in it). Phase 1 (stress-ng --revio 2 on a
4 GiB FAT scratch disk and on /boot, plus 32 MiB cp copies) stopped about 1 minute in; still stuck 34 min later,
ssh fine, no "is busy" lines. KDL (evidence/kdl-108-x86_64-2026-12-18.txt):
- cp (479): dosfs_write() -> deextend() -> extendfile() -> vn_fsync_buf(MNT_WAIT) -> file_cache_disable() ->
  VMCache::FlushAndRemoveAllPages(), waiting for a busy page. It holds the node's lock (dosfs_write) and,
  in extendfile(), the FAT.
- page writer of the FAT disk (51): VMVnodeCache::WriteAsync() -> dosfs_io() waits for that node's lock
  (rw_lock read). The page it marked busy is the one cp waits for.
- both stress-ng revio (482, 483): dosfs_wstat() -> fill_gap_with_zeros() -> write_to_file() -> ... ->
  dosfs_get_file_map() -> get_nth_fat_entry() wait for pm_fatlock (read).

## Cause
msdosfs_fat.c extendfile(), for each new cluster: `if (vm_page_count_severe() || buf_dirty_count_severe())
vn_fsync_buf(DETOV(dep), MNT_WAIT);`. In the port vm_page_count_severe() is low_resource_state(PAGES) ==
CRITICAL (the revio phase gets there), and vn_fsync_buf() (bsd/kern/vfs_vnops.c) is file_cache_disable() +
enable: it writes and drops all of the file's cached pages and waits for busy ones, with the node lock held.
A page writer that has made one of those pages busy and then calls dosfs_io() waits for the same node lock.
extendfile() is the only caller of vn_fsync_buf(). The two other vm_page_count_severe() uses (msdosfs_denode.c
357, 567) only pick bawrite() over bdwrite().

## Duplicate check (2026-12-18)
RenkuOS PRs (vn_fsync_buf, extendfile, file_cache_disable fat, FAT deadlock low memory): none. Open #1615
(FAT sync without the FAT/vcache lock) is a different lock order (sync vs page writer); it is in the build that
hung. Upstream Haiku master: same vn_fsync_buf(), no FAT change since 342a1b221b/f99ca9a5a2. R5OS (haiku/ tree)
and air/OS: same code; no PRs found.

## Fix idea (not written)
Don't flush the file's own cache from extendfile() in the port: Haiku's page writer and low-resource manager
already write and free cache pages under memory pressure, and doing it here, with the node lock held, can wait
for a page writer that waits for that lock. Before writing it: check what extendfile()'s bufs are for a regular
file in the port, and whether dropping the flush can let a low-memory system run out of pages.

## Fix (branch fat-fsync-buf-no-wait, 89c52f20cf on main 76688df9fd; not tested yet)
vn_fsync_buf() writes the file back with file_cache_sync() instead of file_cache_disable()/enable():
vm_page_write_modified_page_range() skips busy pages, so it cannot wait for the page writer; written pages can
be freed under memory pressure (the purpose of the call). bwrite() already syncs this way. The race: the page
writer marked the page busy and entered dosfs_io() while v_sync was still false, then blocked on the node lock.

## 2026-12-24: second case on the same line: kernel PANIC for a directory (stock code)
Found in the #1933 follow-up A/B (bcf2-108, VM 108 x86_64, kernels main + block cache counters with and without the follow-up, fat from main bac79fed01):
stress-ng --dentry 4 --dir 2 --rename 2 on a 4 GiB FAT scratch disk plus stress-ng --vm 2 --vm-bytes 45% --vm-keep. All 4 runs (base and fix) panicked within 1 min:
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x0 in file_cache_disable+0x08 <- vn_fsync_buf+0x3c <- extendfile+0x243 <- createde+0x66 <- dosfs_create / dosfs_mkdir.
Cause: extendfile() also grows directories (createde() for a new entry); under vm_page_count_severe() it calls vn_fsync_buf(), and a directory has no file cache (only VREG gets one,
kernel_interface.cpp:768), so file_cache_disable(NULL). Evidence: evidence/dir-null-panic-108-x86_64-{base1,fix1}.txt.
Fix added to the branch: vn_fsync_buf() returns 0 when v_cache is NULL (a directory's blocks are in the block cache, which writes and frees them itself; without a journal those are
exactly the dirty unused blocks the #1933 follow-up handles). Branch fat-fsync-buf-no-wait rebased on main bac79fed01: d593ad6180 (+15/-7, commit message names both cases).
Next: A/B on VM 108 (fat from main vs fat with the fix, same kernel): the churn workload (must panic on base, pass on fix) and the revio + cp workload of the original hang; then 32-bit, soak, reviews (completeness, REVIEW.md, ponytail), draft PR.
