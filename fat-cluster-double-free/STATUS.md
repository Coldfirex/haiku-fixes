# fat: cluster freed twice under stress-ng --filerace (lost directory updates)

Status: cause found with a debug build; fix written (branch fat-dirbuf-merge, 66a8e8173c on main 76688df9fd),
compile-checked with the tree's flags on x86_64 (gcc 15, -Werror); A/B soak queued on VM 108 and VM 109.

## Seen (2026-12-18, light FAT soak, `--filerace 2 --unlink 1` on a 4 GiB FAT32 volume, 4 KiB clusters, ~1 min)
- VM 109 x86_gcc2 and VM 108 x86_64, with and without the block cache fix: msdosfs_integrity_error from
  usemap_free() <- freeclusterchain() <- detrunc() <- dosfs_remove_vnode() (unlink or vnode undertaker); once
  "ASSERT FAILED (fat/support.cpp:833) resultCluster in range" in get_nth_fat_entry() <- dosfs_get_file_map().

## What the debug build showed (evidence/fatdbg-108-x86_64-2026-12-18.txt)
Branch fat-dbg-doublefree (records the last allocator and freer of every cluster, NOT for submission):
- cluster 57332 allocated by denode A (vnid ...690, direntry at cluster 3014 offset 1184, refcnt 1), 3.856 s
  before the panic;
- freed 34 ms later by a DIFFERENT denode B (vnid ...694) for the SAME direntry 3014/1184 (refcnt 0);
- freed again by A (refcnt 0) from the vnode undertaker -> panic.
Two denodes for one direntry, and B had A's start cluster.

## Cause
A buf larger than one sector (a directory cluster here) is a private copy of its block cache blocks; _bwrite()
copied the whole copy back. block_cache_get_writable() does not exclude other holders, and the port has no
buffer lock like FreeBSD's getblk() (BUF_LOCK). deupdat() writes a direntry under the lock of its FILE, while
createde()/removede()/rename write other entries of the same directory cluster under the lock of the DIRECTORY,
so both can hold copies of the cluster at once and the later write-back undoes the earlier one. Here: A's
entry was removed (unlink/rename-over: slot marked deleted, A's vcache location made unique, refcnt 0), then
another thread's stale copy of the cluster was written back and brought A's entry back to life, start cluster
included. A lookup of the name found it, assign_inode() gave the location a new vnid (B), B read A's start
cluster from the entry, and B's removal freed A's chain; A's removal freed it again.
Same code in upstream Haiku, R5OS (haiku/), air/OS. No RenkuOS PR (searched "fat vfs_bio", "fat buf",
"fat double free", "msdosfs integrity", "fat direntry lost"). R5OS distro/kernel/: not found at that path.

## Fix
Keep the blocks as read in a second half of b_data (allocated with 2 * size at all 3 allocation sites; every
free still frees both halves) and copy back only the bytes that differ from that copy (copy_changed_bytes()).
Changes to different entries no longer undo each other; each direntry is still changed by one thread at a time
(its file's or directory's lock). Costs one extra copy per multi-sector buf and a byte compare on write-back.
Not used for single-sector bufs (they point into the block cache block directly) or regular-file bufs.

Considered and not taken: a FreeBSD-like per-buffer lock (exclusive holders) - closer to the original
semantics, but needs a lock-order audit of every bread() caller (node locks, pm_fatlock) and serializes
directory I/O; can be a follow-up if reviewers prefer it.

## Left before a PR
A/B soak both architectures (nfx-base = all FAT fixes + rename fix; nfx-fix = + this), then the full FAT
soak (revio/memory phases), REVIEW.md, completeness review (other multi-sector users: FAT12 FAT blocks under
pm_fatlock; fsck-like paths), PR.md with Found by (stress-ng 0.21.04 --filerace), Standard (FAT spec: one
direntry per file; POSIX unlink()), Other systems (FreeBSD/Linux lock buffers exclusively), revert plan.

## A/B, VM 108 x86_64 (SSD), 2026-12-18 23:12 (light FAT soak, 6 x 300 s; main 1bc93cc89c + #1615 + #1657 +
block cache v2 + gap-fill + fsync + extendfile-flush + rename fixes; kernel 2f3ff9fd bfs 83642875)
- base (fat af44f955, without this fix): panic after 1 min in filerace, msdosfs_integrity_error <- usemap_free
  <- freeclusterchain <- detrunc <- dosfs_remove_vnode <- vnode undertaker (the double free).
- fix (fat 5759e000): soak end after 21 min, all phases; integrity copies 394, bad 0; panics 0; checkfs -c
  /boot exit 0 before and after (889546 "could be freed" both times: left by the hard reset after the base
  panic, not by the soak). filerace, meta, mmapmix passed on FAT; hdd failed with EIO - also on stock FAT
  (see fat-hdd-write-eio), so not from this change.
Evidence: evidence/ab-108-x86_64-{base,fix}-2026-12-18.txt. 32-bit A/B running on VM 109.

## A/B, VM 109 x86_gcc2 (spinning disk), 2026-12-18 23:56 / 2026-12-19 00:01 (same stack, 32-bit build)
- base (fat 09a6d6e4): panic after 1 min (the double free).
- fix (fat afc7844b): soak end after 20 min, all phases passed (hdd too); copies 212, bad 0; panics 0;
  checkfs -c /boot exit 0 after the restart.
Evidence: evidence/ab-109-x86_gcc2-{base,fix}-2026-12-19.txt.
Both architectures now pass the light soak. Next: full FAT soak (with revio/memory phases), REVIEW.md,
completeness review, PR.md.

## Seen on real hardware, 2026-12-20 (laptop x86_64, USB disk 8 GiB FAT32 partition, light soak)
Same stack from the vnode undertaker (msdosfs_integrity_error <- usemap_free <- freeclusterchain <- detrunc <-
dosfs_remove_vnode <- free_vnode), on a kernel without this fix (main + #1593 + #1615 + FAT fsync fix + block
cache v3). Also seen the same day on VM 108 x86_64 with and without v3. Evidence:
../submitted/block-cache-unused-write-assert/evidence/laptop-v3-fsync-2026-12-20.txt.
Note: the panic is deliberate (msdosfs_vfsops.c: "alert the user"); "continue" in KDL then spawns the thread that
remounts the volume read-only. Not a separate bug (a policy choice; FreeBSD only prints and remounts).

## Seen again, 2026-12-22 (VM 110 x86_64)
Light soak of the BFS short-write fix (bfs-short-write) on main 4e920a21cf + #1495 + #1657 + #1772 + block cache v3,
which does NOT include this fix: same panic in the first minute of the first run (--filerace on the FAT scratch):
msdosfs_integrity_error <- usemap_free <- freeclusterchain <- detrunc <- dosfs_remove_vnode <- vnode undertaker.
Evidence: evidence/vm110-x86_64-bsw3-stack-2026-12-22.txt. More reason to finish this one's soaks and PR.
