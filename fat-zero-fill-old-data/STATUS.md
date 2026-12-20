# fat: a file whose growth failed keeps old disk data (ftruncate EINTR, write past the end)

Status: found and reproduced on stock (2026-12-20); fix written (branch fat-zero-fill-undo, 89010b35f3 on main
fbc6824e22); x86_64 build and A/B on VM 110 running.

## Found by
stress-ng revio on FAT (the undertaker/ENOSPC A/Bs of vfs-close-free-removed): in most runs one revio instance
fails with "ftruncate failed ... (Interrupted system call)" at the end of a phase. Earlier notes (fat-revio-enospc)
called that stress-ng's stop signal and left it. Following it: revio ftruncate()s each new file to 512 MiB, and
FAT then zero-fills the new clusters through the file cache (fill_gap_with_zeros()); file_cache_write() waits for
the modified-page quota with B_CAN_INTERRUPT (file_cache.cpp, WaitIfOverQuota), so a caught signal ends the fill.

## Cause
dosfs_wstat(): detrunc()/deextend() allocate the clusters and set the size, then fill_gap_with_zeros(). On a fill
error it returned the error but kept the new size: the part not yet zeroed reads whatever the disk held (deleted
files). dosfs_write() past the end: deextend(), the data write, then fill_gap_with_zeros() for the gap, whose
failure was only logged: the write succeeds with old disk data in the gap.

## Reproduction (evidence/fatgap.c, stock 2732 kernel d4292f36, VM 110 x86_64, 4 GiB FAT32 scratch disk)
1 GiB of 0xAA written, fsynced and deleted; 20 ms SIGALRM timer with an empty handler (no SA_RESTART); 10 rounds
of ftruncate to 512 MiB (A) and a 1-byte pwrite at 512 MiB (B), each new area scanned:
- A: 4/10 ftruncate EINTR with the size left at 512 MiB and 195-386 MB of 0xAA readable in the file.
- B: 4/10 pwrite "ok" with 274-329 MB of 0xAA in the gap (silent).
Evidence: evidence/fatgap-stock-110-x86_64-2026-12-20.txt.

## Standard
POSIX ftruncate(): "If the file previously was smaller than this size, ftruncate() shall increase the size of the
file and the extended area shall appear as if it were zero-filled." POSIX write()/lseek(): data read from a gap
past the previous end "shall be returned as bytes with the value 0 until data is actually written into the gap".
EINTR from ftruncate() is allowed ("A signal was caught during execution"), but not a grown file with old data.

## Other systems
Upstream Haiku master 5afcf56f25: the same code in both places (dosfs_wstat returns the error with the size kept;
dosfs_write logs the gap fill error). R5OS and air/OS: to check. FreeBSD msdosfs: deextend() zeroes the new clusters
itself under the vnode lock (no file cache quota wait, so no signal can stop it half way). Linux vfat: growth goes
through cont_expand_zero(), which stops only for a fatal signal and advances i_size only past zeroed pages.

## Fix
On a failed fill, return the file to its previous size and fail the call (EINTR or the fill's error). dosfs_write()
fills the gap before writing its data, so the existing undo path covers it. The undo (new _dosfs_undo_grow()) takes
the node lock, sets v_resizing around detrunc() as dosfs_wstat() does (the old undo in dosfs_write() ran detrunc()
with the node locked and v_resizing false, so detrunc() could zero the last cluster's tail through the file cache
under the node lock: the deadlock dosfs_wstat()'s comment describes), and does nothing if the size changed meanwhile.

## Duplicate check (2026-12-20)
RenkuOS PRs: none ("fill_gap_with_zeros", "fat zero", "fat ftruncate", "fat gap", "fat EINTR"; "WaitIfOverQuota"
finds #1085/#960/#1593/#1657, all file cache/page writer, not this). RenkuOS main: cae9ca4aec (gap loop on
truncation) only. Haiku master: same code.

## v1 A/B, 2026-12-20 (VM 110 x86_64; kernel 9c0f006f from main fbc6824e22, fat base 5276b2ba / v1 4e366072)
- base: rounds 1-4 ftruncate EINTR with 165-334 MB of old data; writes past the end ok with old data in 3 rounds.
- v1 (FAT undo only): no old data in any round; every failed call left the file at size 0. But from round 4 on
  every grow failed (ftruncate and write both EINTR, 7 of 10 rounds): with the undo, each failed fill starts over,
  and under a 20 ms timer it never ends once the modified-page quota stays exceeded. Programs with timers could no
  longer grow files on FAT. checkfs -c /boot exit 0 (0/0) before both.
Evidence: evidence/ab-v1-110-x86_64-2026-12-20.txt.

## BFS has the same exposure (code reading)
bfs_write_stat() ignores FillGapWithZeros()'s result (ftruncate succeeds with old data); Inode::WriteAt() sets the
size before FillGapWithZeros() and returns its error with the size kept. Same file cache wait.

## v2 (branch fat-zero-fill-undo: c460480694 + 57759375e9)
1. file_cache: a zero fill (file_cache_write() without a buffer) waits for the quota with B_KILL_CAN_INTERRUPT, so
   only a kill ends it. Fixes the signal case for BFS and FAT, and the v1 livelock.
2. fat: the v1 undo, kept for what can still fail (kill, I/O error, no memory) and for the old dosfs_write() undo
   that ran detrunc() through the file cache with the node locked.
BFS's ignored error (other failures than signals) stays open: separate, higher-risk BFS patch, later.

## Next
v2 A/B on VM 110 on FAT and BFS (running); then 32-bit, a revio soak, R5OS/air/OS, Linux/FreeBSD source check,
completeness review, REVIEW.md, real hardware, PR.md.
