# fat: fill_gap_with_zeros() spins forever when the file is truncated meanwhile

Status: fix written (branch fat-fill-gap-truncated, fa2e3a7604 on main 76688df9fd); not built or tested yet.

## Found
2026-12-18, VM 108 (x86_64, SSD), light FAT soak, control build (kernel c029dbc6 = main 1bc93cc89c + #1615 +
#1657, stock fat d9ca9897), stress-ng 0.21.04 `--filerace 2 --unlink 1` on a 4 GiB FAT32 volume. The 5-minute
phase never ended: two stress-ng threads (494, 501) had ~22 min of kernel CPU time each, both in
dosfs_write() -> fill_gap_with_zeros() -> cache_io() -> do_cache_io(); `ls` on the volume hung. Stacks:
evidence/kdl-108-x86_64-2026-12-18.txt.

## Cause
dosfs_write() (and dosfs_wstat()) unlock the node, call file_cache_set_size(), then fill the gap between the old
size and the write position with zeros through file_cache_write(). Another thread can truncate the file in
between (filerace does ftruncate). do_cache_io() then sees the request reach past cache->virtual_end ("Someone
else must've shrunk the cache") and returns B_OK with *_size = 0. fill_gap_with_zeros() adds 0 and calls again:
endless loop.

## Fix
When nothing was written, re-read de_FileSize (node read lock): if smaller than the target, fill only up to it;
if not (the file grew again, the file cache is not resized yet), snooze(1 ms) and retry.

## Duplicate check (2026-12-18)
RenkuOS PRs: none ("fill_gap_with_zeros", "fat truncate"). Upstream Haiku master, R5OS (haiku/ and distro/kernel/)
and air/OS: same loop, unfixed.

## Standard / other systems
POSIX write(): when writing past the end, the gap reads back as zeros. FreeBSD msdosfs zeroes the new clusters in
deextend() with the vnode locked (no unlocked window); Linux fat uses generic_cont_expand_simple() under the inode
lock.

## Left
Build; test x86_64 + 32-bit (light FAT soak, filerace phase); REVIEW.md; completeness review.
