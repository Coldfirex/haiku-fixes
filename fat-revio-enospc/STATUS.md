# FAT: stress-ng --revio fails "ftruncate failed ... No space left on device" on a fresh 4 GiB FAT32 volume

Status: OPEN, found 2026-12-19; space of removed files is held (free-space samples below), cause not proven.

## Found by
Full FAT soak (fatsoak-remote.sh) on VM 109 x86 gcc2, stack main 1bc93cc89c + #1615 + #1657 + block cache v2 + FAT fixes + #1686
(without #1592; the run later hung on the bug #1592 fixes). Phase revio (stress-ng --revio 2, 600 s), fresh mkfs FAT32 4.0 GiB:
    stress-ng: fail: [449] revio: ftruncate failed, errno=-2147459065 (No space left on device)
both instances failed; again one instance in the next phase (filerace + revio 1). /boot (BFS) passed both. Evidence: the soak log in
submitted/block-cache-failed-read/evidence/hang-without-fix-109-2026-12-19-soak.txt.
stress-revio.c (0.21.04): revio_bytes = 1 GB / instances = 512 MiB per instance; each loop ftruncate()s its file to that size
(line 401), writes it backwards, then starts over. Two instances need 1 GiB of a 4 GiB volume: ENOSPC should not happen.

## Ideas to check
- FAT cannot keep holes: ftruncate up allocates (and zeroes) all clusters. Does a failed or interrupted extend leave clusters
  allocated without a file (lost chains), so free space shrinks each loop? checkfs/fsck_msdosfs after the phase.
- pm_freeclustercount vs. the real free count (FSInfo) after the phase.
- Same on x86_64, and on stock / main without the stack (to know if it is pre-existing).
- POSIX allows ENOSPC for ftruncate on a file system without holes only if the space is really not there.

## Also seen in that run (not FAT): BFS "Oh no, value N not found in fragments of node 59392..., inode 6757" on /boot
(serial log, before the hang; bfs-fragments-messages-109.txt). checkfs -c /boot exit 0 before the soak. To look at with the BFS items.

## x86_64 and free-space samples (2026-12-19)
- x86_64 (VM 108, the same FAT stack + #1592, with and without vfs-notifier-vnode-free): revio passed on FAT in all three
  phases that run it, both builds. So far only 32-bit fails.
- 32-bit again (VM 109, stack nfn-fix, soak script now samples `df` of the FAT volume every 10 s; 4 KiB blocks,
  1046526 total). Phase revio (2 instances x 512 MiB): free blocks start 1046522, minimum 121400, last sample 751609;
  one instance failed with the same ENOSPC. Next phase (filerace + revio 1) started at 751609 free (after the revio
  processes ended, `rm -rf` of their directory and sync), minimum 235477, and failed the same way.
  At the minimum about 3.5 GiB was in use, while the stressors need 1 GiB plus 128 MiB of copies. After the phase about
  1 GiB was still in use with no file left but the copies. So space of removed files is held long after the files are
  closed and removed: revio opens, unlinks, ftruncates to 512 MiB, writes, closes, and starts again, so each round
  leaves another 512 MiB until it is freed.
  The run then hung on the BFS journal circle of #1593 (vfs-notifier-vnode-free/STATUS.md), so the soak log ends there.
  After the reset the FAT volume showed 2 free blocks with 128 MiB of files: clusters of files removed while open
  stay allocated after a crash (FAT keeps no orphan list), or FSInfo was stale; not told apart.
- Likely cause (to prove): the clusters are freed in dosfs_remove_vnode() when the last reference goes. Who keeps the
  reference after close()? Candidates: page writes in flight (fat io keeps a reference until the request is finished),
  so the page writer keeps writing back dirty pages of a removed file to a slow disk before the space comes back;
  the vnode undertaker queue (with vfs-notifier-vnode-free). The 32-bit VM has the spinning disk, so its write-back
  is slower: fits "32-bit only". Run without vfs-notifier-vnode-free on 32-bit had it too (first run), so not caused by it.
- Next: on VM 109, a revio-only loop on FAT with `vnode` / page-writer counters (KDL `vnodes`, `cache` of the removed
  node) while free space is low; same on BFS for comparison (BFS passed: does it reuse space at once?). Check whether
  #1657's discard of a removed node's pages runs for these files (they are removed while open, so the discard happens
  only at the last put).
