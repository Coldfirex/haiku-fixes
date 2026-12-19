# fat: cluster freed twice under stress-ng --filerace (cause unknown)

Status: investigating; blocks the FAT fixes' soaks (fat-fill-gap-truncated-spin, fat-fsync-nested-read-deadlock,
fat-extendfile-flush-deadlock).

## Seen (2026-12-18, light FAT soak, `--filerace 2 --unlink 1` on a 4 GiB FAT32 volume, about 1 min in)
- VM 109 x86_gcc2, all four fixes (block cache v2 + 3 FAT): "msdosfs_integrity_error" from usemap_free() <-
  freeclusterchain() <- detrunc() <- dosfs_remove_vnode() <- vnode_undertaker; same + notifier fix: "ASSERT FAILED
  (fat/support.cpp:833) resultCluster in range" in get_nth_fat_entry() <- dosfs_get_file_map() (page writer).
- VM 108 x86_64, the 3 FAT fixes with the stock block cache and with v2: the same usemap_free() integrity error
  (from dosfs_unlink() -> put_vnode() and from the vnode undertaker).
So not from the block cache fix. Without the FAT fixes, filerace never got this far (gap-fill spin or fsync
deadlock first). FAT was never run under filerace before in our records, so this is most likely a separate
stock FAT race, but not proven.

## Ruled out so far
- Bitmap locking: usemap_alloc()/usemap_free() run under MSDOSFS_LOCK_MP (pm_fatlock write lock) in all callers.
- The vn_fsync_buf() change does not skip a file map reset (file_cache_disable() only flushes pages).
- dosfs_write()'s undo detrunc() runs under the node and FAT locks.

## Next
Debug build (branch fat-dbg-doublefree, ce7b40ce47 on top of all fixes, NOT for submission): records for every
cluster who last allocated and freed it (denode, inode, dir entry location, start cluster, size, refcnt, thread,
time) and prints both on a double free. Tells whether one file freed its chain twice (e.g. two denodes for one
file after a rename) or two files shared a cluster. Queued on VM 108/109 (both booked by other sessions).
