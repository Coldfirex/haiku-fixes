# FAT: stress-ng --revio fails "ftruncate failed ... No space left on device" on a fresh 4 GiB FAT32 volume

Status: OPEN, found 2026-12-19, not investigated yet.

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
