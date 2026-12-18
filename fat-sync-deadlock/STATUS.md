# fat-sync-deadlock

FAT: dosfs_sync() can deadlock with the page writer.

## Found by
FAT soak of pw-stack6 on VM 108, x86_64, 2026-12-17 (stress-ng --revio 2 on a FAT scratch disk plus sync in a loop). Kernel stacks
in ../vfs-notifier-vnode-free/evidence/fat-deadlock-kdl-108-x86_64.txt:
- sync: dosfs_sync() holds mnt_mtx and pm_fatlock (writer) -> _dosfs_sync() -> sync_all_files() -> file_cache_sync() ->
  FileMap::Translate() waits for the file's "file map" mutex.
- page writer: VMVnodeCache::WriteAsync() -> FileMap::_Cache() holds the "file map" mutex -> dosfs_get_file_map() ->
  get_nth_fat_entry() waits for pm_fatlock (reader).
- every other caller of the volume (dosfs_read_fs_stat()) waits for mnt_mtx: the volume is stuck until restart.

## Duplicate check, 2026-12-17
The same lock order (mnt_mtx + pm_fatlock writer around _dosfs_sync(), which syncs file data) is in RenkuOS main 4015550761,
Haiku 7389c88b57, air/OS (airos-works/haiku eab01b2c90) and R5OS d206ac3407 (both kernel trees). No RenkuOS PR or issue on it
(searched "fat sync deadlock", "dosfs_sync", "fatlock").

## Plan
1. Show it on plain main (same soak phase, VM 108 or 109), without the page writer stack.
2. Fix: write the file data (sync_all_files()) before taking pm_fatlock in dosfs_sync(); check every other _dosfs_sync() caller
   (they pass data = false) and the lock order of get_vnode() under mnt_mtx.
3. Soak on both architectures, REVIEW.md, PR.
