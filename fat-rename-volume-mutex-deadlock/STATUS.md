# fat: rename holds the volume mutex while waiting for a directory lock (deadlock)

Status: fix written (branch fat-rename-own-lock, ab04247894 on main 76688df9fd); not tested yet.

## Seen
VM 109 x86_gcc2, 2026-12-18, light FAT soak (`stress-ng --filerace 2 --unlink 1`, 4 GiB FAT32 scratch
volume), build = main 1bc93cc89c + #1615 + #1657 + block cache v2 + the 3 FAT fixes + FAT double-free debug
tracking (debug changes only record and print; no locking). Hung after about 5 min: no stress-ng progress, 29
threads blocked (evidence/kdl-109-x86_gcc2-2026-12-18.txt).
- `mutex 0xdf8f5a38` = "FAT volume" (mount::mnt_mtx): holder 451, waiting 436 462 154 448 482 440 469.
- 451: dosfs_rename + 0x177 -> rw_lock_write_lock: holds mnt_mtx, waits for the directory's write lock.
- 462: dosfs_rename + 0xe9b -> assign_inode_and_get -> get_vnode -> dosfs_read_vnode -> mutex_lock(mnt_mtx):
  holds the same directory's write lock (both renames are in directory 0xc9b945e0, "01" -> "02").
- 440: dosfs_unlink -> assign_inode_and_get -> get_vnode -> dosfs_read_vnode: same, from unlink.

## Cause
dosfs_rename() takes mnt_mtx, then the fromDir/toDir write locks, then unlocks mnt_mtx (to order the
directory locks of two renames). dosfs_read_vnode() takes mnt_mtx too, and is reached through get_vnode() by
threads holding a directory lock (unlink, rename, lookup). ABBA between mnt_mtx and a directory rw_lock.
Stock code; earlier FAT filerace runs never got this far (gap-fill spin / fsync deadlock first).

## Fix
A mutex of its own for rename ordering (mount::mnt_rename_lock, init/destroy beside mnt_mtx). Only
dosfs_rename() takes it, before any directory lock, and drops it before anything that takes mnt_mtx.
Checked the other mnt_mtx users: dosfs_unmount, read_fs_stat, write_fs_stat, dosfs_sync (mnt_mtx then
pm_fatlock, no node locks), dosfs_read_vnode: none takes a directory lock after mnt_mtx.

## Duplicate check (2026-12-18)
- RenkuOS PRs: none ("fat rename", "mnt_mtx"; #1466 is mkdir only). RenkuOS main: same code.
- Upstream Haiku, R5OS (haiku/ and distro/kernel/), air/OS: same code (MutexLocker on mnt_mtx in rename).

## Left before a PR
FAT soak on both architectures (with the other FAT fixes), REVIEW.md pass, completeness review, PR.md
(Found by: stress-ng 0.21.04 --filerace; POSIX rename(); Linux vfat serializes cross-directory renames with
s_vfs_rename_mutex, taken before the directory locks and never under them), revert plan.
