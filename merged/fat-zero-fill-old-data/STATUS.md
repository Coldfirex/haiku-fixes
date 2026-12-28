state: merged (RenkuOS PR 1772, merge 115aa032, 2026-12-28 UTC)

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
Checked in source on 2026-12-20:
- Upstream Haiku master 5afcf56f25: file_cache.cpp waits for the quota with B_CAN_INTERRUPT; FAT dosfs_wstat()
  returns the fill error with the size kept, dosfs_write() only logs the gap fill error; BFS ignores it.
- R5OS f2cf4c693e (haiku/ tree): the same file_cache wait and the same FAT code.
- air/OS 1e61734c7a: the wait is B_CAN_INTERRUPT | B_RELATIVE_TIMEOUT (10 s timeout); the same FAT code.
- FreeBSD main, sys/fs/msdosfs/msdosfs_denode.c deextend(): extendfile(..., DE_CLEAR) clears the new clusters,
  and only then are vnode_pager_setsize() and de_FileSize set to the new length.
- Linux master: fs/buffer.c cont_expand_zero() (used to grow FAT and other block-mapped files) ends its zero loop
  only on fatal_signal_pending() with -EINTR; mm/page-writeback.c balance_dirty_pages() sleeps TASK_KILLABLE and
  stops waiting on fatal_signal_pending(). So no caught signal ends a zero fill there.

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

## v2 A/B on FAT and BFS, 2026-12-20 (VM 110 x86_64, 4 GiB scratch disk, fatgap 10 rounds per file system)
Kernel base 40035855 (main fbc6824e22) / fix f996ab39 (+ file_cache change); fat base 5276b2ba / fix 4e366072; bfs
from the 2914 package in both. Source checks: _dosfs_undo_grow 0/4, kill-only zero fill 0/1; 0 compiler warnings in
the two files; undo symbol in the fix fat binary.
| | FAT: rounds with old data | FAT: EINTR | BFS: rounds with old data | BFS: EINTR |
|---|---|---|---|---|
| base | 6 (A: 4 with EINTR; B: 4 "ok") | 5 ftruncate | 3 ftruncate "ok" with 16-361 MB | 3 pwrite (size 0) |
| fix | 0 | 0 | 0 | 0 |
BFS on stock is confirmed silent: ftruncate succeeds and the file holds up to 361 MB of old data. With the fix every
call on both file systems succeeded (40/40 calls each) and no round had old data. checkfs -c /boot exit 0
(0 not allocated, 0 already set) before both. VM rolled back, snapshot deleted, VM stopped.
Evidence: evidence/ab-v2-110-x86_64-fat-bfs-2026-12-20.txt.

## 32-bit A/B on FAT and BFS, 2026-12-20 (VM 110's x86_gcc2h disk, a clone of VM 109's base; NVMe, not 109's HDD)
Plain main (fbc6824e22) on 32-bit hung in both kernels while fatgap wrote its first 1 GiB to FAT (before any round,
so not this change; plain main is known to fall over under FAT load on 32-bit). So the 32-bit A/B is on the stack
that survives it: base = bc93-fix (main 5e6e94a9e7 + #1593 + #1615 + block cache v3), fix = + the two commits
(cherry-picked cleanly as 5c27e9c32a, b1634f837c). Built in ~/perf32/tree with gcc2 (md5s below and in the
evidence: base kernel 535ab15d bfs 03eb478a fat d6c6fd38, fix kernel bb0010d8 bfs 03eb478a fat 795e8168); 0 compiler warnings in the two files; undo symbol in the fix fat only.
| 20 calls per file system | FAT: calls with old data | FAT: EINTR | BFS: calls with old data | BFS: EINTR |
|---|---|---|---|---|
| base | 12 (A: 4, B: 8 "ok") | 4 | 2 (ftruncate "ok", 146-156 MB) | 3 |
| fix | 0 | 0 | 0 | 0 |
checkfs -c /boot exit 0 (0 not allocated, 0 already set) before both. Rolled back, snapshot deleted, VM stopped.
Evidence: evidence/ab-32bit-110-x86_gcc2-fat-bfs-2026-12-20.txt (attempts 1-3 with plain main: hangs, no rounds).

## revio soak A/B, 2026-12-20 (VM 110 x86_64; stress-ng 0.21.04 --revio, 2 runs each: FAT alone 10 min, FAT + /boot 10 min)
Base = bc93-fix (main 5e6e94a9e7 + #1593 + #1615 + block cache v3), kernel bdc6263c, fat d9ca9897; fix = + the two
commits, kernel 389759a9, fat 47b15074 (undo symbol 0/1). Same bfs 83642875.
- base: FAT instances failed 4 of 8 (one per phase), every one "revio: ftruncate failed ... Interrupted system call".
- fix: FAT instances failed 0 of 8. /boot instances passed 4/4 in both.
So this is the cause of the EINTR failures seen in every FAT revio run since 2026-12-19 (fat-revio-enospc,
vfs-close-free-removed): with the fix, stress-ng revio passes on FAT. No panics, no hangs; FAT free never below the
live files except one dip in fix2 (522232, two 512 MiB files at once). checkfs -c /boot exit 0 (0 not allocated,
0 already set) before every run. VM rolled back, snapshot deleted, VM stopped.
Evidence: evidence/soak-revio-110-x86_64-2026-12-20.txt.

## VM 110 boot hang (not this change)
The soak's first try found VM 110 (stock 2732, x86_64 disk, right after the 32-bit run's rollback) on a black
screen with no network; one qm reset and it booted in 10 s. Nothing of mine was installed then.

## Completeness review (2026-12-20)
- Callers of file_cache_write() without a buffer: bfs FillGapWithZeros, ext2 FillGapWithZeros, fat
  fill_gap_with_zeros, nfs4 (zeroes the start of a page before a write past the end). All are zero fills, all get
  the kill-only wait; no caller with data is affected (useBuffer is true for them).
- Locks: _dosfs_undo_grow() takes the node lock, then pm_fatlock, the order used everywhere in the FAT code; called
  only with the node lock released (both callers unlock before the fill). detrunc() runs with v_resizing set.
- Error paths: a failed fill returns the error and the old size; if the size changed meanwhile the undo does nothing
  (Known limit). The old dosfs_write() undo (detrunc() through the file cache under the node lock) is replaced.
- 32/64-bit: off_t vs u_long/size_t casts explicit; built and run on x86_64 and x86_gcc2 with 0 warnings.
- Style: 80 columns in the new code, tabs, comments say what and why.
Known limits: a zero fill waiting while the page writer cannot make progress can now only be ended by a kill
(before, any signal); the BFS fill error is still ignored in bfs_write_stat() (separate change).

## REVIEW.md pass, 2026-12-20
Patches now from fgz-main (rebased cleanly on main d0cd3af7f9): 1cd2873a2c file_cache, c03d91242c fat.
- §1: Signed-off-by and Assisted-by in both commits; no ported code (§1.3 n/a); summary and tests go in PR.md.
- §2: 2 files, +62/-23 over two commits: normal review; one PR (the FAT commit's undo is only safe to keep simple
  because the file cache commit removes the signal case; together they are one fix).
- §3/§4: src/system/kernel/** and a file system write path = high-risk: 2 approvals, real hardware + stress run +
  revert plan. Stress: revio soak A/B (above). Real hardware: laptop A/B queued. Revert plan: revert both commits
  (or only the file cache one); no on-disk format, ABI or API change.
- §3 Tier 1: built and run on x86_64 and x86_gcc2 (fatgap A/B on FAT and BFS both archs; soak on x86_64).
- §9: 1 error paths (fill failure, undo failure logged, size-changed race), 2 locks (node then pm_fatlock; undo
  only with the node unlocked), 4 lifetimes n/a, 6 widths (explicit off_t casts), 8 no ABI change, 10 reproduction
  program (evidence/fatgap.c) and A/B results in PR.md.
- Style: 80 columns (tab 4) in all added lines, no new files (no SPDX/copyright header change needed).
Duplicate check: see above; repeat the RenkuOS PR search right before the PR.

## VBox VM, stock 3365 BFS /boot (userland only), 2026-12-20
fatgap in a directory on the VBox VM's large, mostly unused BFS /boot: no old data in 20 calls, one pwrite EINTR
(file left at size 0). Inconclusive, not a negative: on a big volume with never-written space BFS can give the new
file fresh blocks (which read as zeros) instead of the freed 0xAA ones; the 4 GiB scratch disks force reuse.
Evidence: evidence/vbox-stock3365-bfs-boot-2026-12-20.txt.

## 32-bit revio soak A/B, 2026-12-20 (VM 109, x86_gcc2, stock 3092 + test packages; 2 runs each)
base = bc93-fix (kernel_x86 b763ab69, fat d6c6fd38), fix = fgz32-fix (v2; kernel d7256736, fat 795e8168), bfs 03eb478a.
- base: FAT instances failed 7 of 8 (6 ftruncate EINTR, 1 ENOSPC). fix: 0 of 8. /boot 4/4 passed in both.
- checkfs -c /boot exit 0 (0/0) before every run; rolled back to stock 3092, snapshot deleted.
Evidence: evidence/soak-revio-109-x86-2026-12-20.txt.

## Laptop (real hardware), 2026-12-20: v2 A/B, then a HANG with v2
Stock 3365 vs test kernel bf581f3b + bfs 83642875 + fat 4e366072 (fgz-main v2 on main d0cd3af7f9), proven loaded.
fatgap 10 rounds on an 8 GiB FAT32 partition of the USB disk and in a directory on /boot (NVMe BFS):
- stock: FAT 20 of 20 calls left old data (10 ftruncate EINTR; 4-456 MB of 0xAA each); /boot 0 of 20.
- v2: FAT 0 of 20, /boot 0 of 20, no EINTR. checkfs -c /boot exit 0 (0/0).
Then revio FAT + /boot with v2: the laptop HUNG at 21:37 (ping yes, ssh no). KDL (user's photos, 2026-12-21; alan-be
ran `mutex` on the journal lock): a DEADLOCK that v2 made permanent:
- stress-ng 958: bfs_write_stat -> Inode::FillGapWithZeros -> do_cache_io -> WaitIfOverQuota, HOLDING the BFS
  journal (mutex "bfs journal" holder 958; waiters 23 959 74 951 948 163).
- vnode undertaker 23: free_vnode -> bfs_remove_vnode -> Transaction::Start -> Journal::Lock (waits for 958).
- page writers nvme (32) and usb (35): _PageWriter -> AcquireUnreferencedStoreRef -> get_vnode(canWait false) on
  the removed file's busy vnode: "vnode 3:... is busy!" flood; its dirty pages keep the queue over the quota.
Stock has the same cycle, but its B_CAN_INTERRUPT wait ends at stress-ng's next signal (with the old-data bug as the
price); v2's kill-only wait made it a hang. A stock process with no signal to receive could hang the same way
(not shown yet).
Laptop restored 2026-12-21: stock 3365 (ea0c935c 8d4446d7 e0d219b7), haiku_devel back, USB whole-disk BFS fstest,
checkfs -c /boot exit 0 (0/0) before and after. Evidence: evidence/laptop-*.

## v3 (2026-12-21), fgz-main 38d03c059e + 2c7b007414 on main d0cd3af7f9
file_cache: a zero fill waits for the quota with B_KILL_CAN_INTERRUPT | B_RELATIVE_TIMEOUT, 1 s; on B_TIMED_OUT it
goes on over the quota for the rest of that call (the quota is "best effort" per the comment above it). Data
writes from a buffer are unchanged (B_CAN_INTERRUPT, no timeout). FAT commit unchanged. Commit message explains
the deadlock. v2 kept as branch fgz-main-v2.

## v3 on plain main, VM 110 x86_64 (stock 3365 + test packages), 2026-12-21: both kernels HANG in the revio soak
base = main d0cd3af7f9 (kernel 601bd465, fat 5276b2ba), fix = + v3 (kernel d7da27eb, fat 4e366072); bfs 83642875.
- fatgap: base FAT 7/20 calls with old data (3 EINTR), BFS 2/20 (2 EINTR); v3 0/20 and 0/20, no EINTR.
- revio soak: run 1 base hung after ~18 min (no capture); run 2 v3 hung after ~21 min, KDL captured by the script:
  journal ("bfs journal") holder = syslog_daemon in bfs_write -> Inode::WriteAt -> cache_io -> WaitIfOverQuota
  (a BUFFER write, B_CAN_INTERRUPT, no timeout; syslog_daemon gets no signal); undertaker waits for the journal;
  page writers loop on "vnode ... is busy!" (356k lines).
This is NOT the zero-fill path: it is the deadlock my open PRs #1593 (page writer rests / unwritable pages do not
count against the quota; part of air/OS 8e4cf38eac, their #146) and #1657 (free a removed node's pages before the
file system removes it) fix. main has neither, so plain main hangs under this load with or without this change.
The earlier VM soaks passed because their base (bc93-fix) has #1593; the laptop hang (v2 on plain main) was the same
cycle through the zero fill. air/OS also bounds this wait: 10 s for every write, then it writes
(kModifiedQuotaTimeout, same commit). v3 bounds only the zero fill (1 s, then on over the quota for that call).
Decision: test and submit this change on top of #1593 + #1657 (it should be merged after them); v3 kept, so a zero
fill can never make that cycle permanent even if they are reverted.
Evidence: evidence/vm110-v3-main-*.

## v3 A/B on main + #1593 + #1657, VM 110 x86_64, 2026-12-21 (fix run first, KDL capture armed)
base = main d0cd3af7f9 + #1593 (cb4b69bda9) + #1657 (ae2996735c), kernel 8e1f15bc, fat 5276b2ba; fix = + v3,
kernel c0228ef7, fat 4e366072; bfs 83642875 (same). Source checks 0/4 and 0/3; proven loaded.
- fatgap: base FAT 2/20 calls with old data (2 EINTR), BFS 1/20 with old data and NO error (silent); fix 0/20, 0/20.
- revio soak (FAT 10 min, FAT + /boot 10 min): NO hang in either kernel. fix: FAT 4/4 passed, /boot 2/2.
  base: FAT 0/4 passed (EINTR, ENOSPC), /boot 2/2. 0 "is busy" lines in both.
- checkfs -c /boot exit 0 (0 not allocated, 0 already set) before and after each soak. Rolled back, snapshot
  and serial log removed, VM stopped.
Evidence: evidence/vm110-v3-on-1593-1657-2026-12-21.txt.

## Laptop (real hardware), v3 on main + #1593 + #1657, 2026-12-21 07:04-07:32
Stock 3365 vs kernel c0228ef7 + bfs 83642875 + fat 4e366072 (the VM 110 fix binaries), proven loaded.
- fatgap stock: FAT (USB) 20/20 calls with old data (10 EINTR); /boot (NVMe BFS) 1/20 with old data (2 EINTR):
  stock BFS on real hardware too.
- fatgap fix: FAT 0/20, /boot 0/20, no EINTR.
- fix revio (FAT 5 min, FAT + /boot 5 min, the load that hung v2 on plain main): all passed (FAT 4/4, /boot 2/2),
  no hang, 0 PANIC lines (6639 "is busy" lines in the syslog, none of them stuck: #1593 at work).
- checkfs -c /boot exit 0 (0/0) at every stage. Restored: stock 3365, haiku_devel, USB whole-disk BFS fstest.
Evidence: evidence/laptop-v3-on-1593-1657-2026-12-21.txt.

## 32-bit on main + #1593 + #1657, VM 109, 2026-12-21: all 4 runs panic in the block cache (not this change)
base kernel_x86 528f07b0 / fat 293a99fb, fix 192d605e / 3d19956e (source checks 0/0 and 4/3). Every run, base and
fix, panicked within 1 min of revio on FAT: 3 x ASSERT FAILED block_cache.cpp:1164 block->CanBeWritten(), 1 x page
fault at 0x8 in block_cache::_GetUnusedBlock() (from fat bread -> block_cache_prefetch -> NewBlock). That is
block-cache-unused-write-assert (my v3, 7f6c9a89e1, not submitted yet); the earlier 32-bit runs passed because
their base had it. checkfs -c /boot exit 0 after every reset. Rerunning with it stacked (fgzs3-base/fix).
Evidence: evidence/vm109-v3-on-1593-1657-panics-2026-12-21.txt.

## 32-bit on main + #1593 + #1657 + block cache v3, VM 109, 2026-12-21 08:27-10:03
base kernel_x86 be2bf679 / fat 293a99fb, fix b3bee897 / 3d19956e; bfs 03eb478a. Proven loaded, source checks ok.
- base: FAT revio failed 4 of 8 (all EINTR); fix: 0 of 8. /boot 4/4 in both. No panic, no hang.
- checkfs -c /boot exit 0 (0/0) before every run. Rolled back to stock 3092, snapshot deleted.
Evidence: evidence/vm109-v3-on-1593-1657-bcv3-2026-12-21.txt.

## REVIEW.md delta for v3 (2026-12-21)
- §2: 2 files, +81/-27 (file_cache +25/-10 more than v2): normal review, one PR.
- §3/§4: high-risk path: real hardware (laptop A/B on main+#1593+#1657, incl. the load that hung v2), stress
  (revio soaks, both archs, no hang), revert plan (PR.md). Tier 1: x86_64 and x86_gcc2.
- §9: 1 error paths: B_TIMED_OUT only turns into "go on" for a zero fill; other errors still end it; buffer writes
  unchanged. 2 locks: the cache lock is dropped around the wait as before. 6 widths: bigtime_t literal 1000000.
  10: reproduction program + A/B numbers in PR.md.
- Completeness: the one wait site in do_cache_io(); fillOverQuota is per call (local), reset each call.
- Duplicate check 2026-12-21 07:40: RenkuOS PRs (FillGapWithZeros, zero fill, fill_gap_with_zeros, WaitIfOverQuota,
  ftruncate EINTR, old data, detrunc): none; main has not touched the two files since d0cd3af7f9 (820aa20b58).
  Merges cleanly with my open #1593, #1657, #1615, #1658, #1711.
- PR checklist: no new files (no SPDX), 80 columns, comments accurate, Assisted-by + Signed-off-by in both commits.
- Not run with v3 on 32-bit: the fatgap program (run with v2 on both archs: 0 old data); v3 differs only once the
  wait times out.

## Next
Open the PR (depends on #1593 and #1657); later: BFS's ignored fill error (separate); block cache v3 PR.

## Submitted
RenkuOS/Source#1772, opened 2026-12-21 (branch Coldfirex:fat-zero-fill-old-data = 35a06c6e72 + d5b2184fd6 on
main d0cd3af7f9). Merge after #1593 and #1657.

## The journal/quota deadlock (TODO entry from nvmm-audit, closed 2026-12-21)
Same cycle exists on plain main (VM 110: base and fix both hung; holder syslog_daemon in bfs_write). It is the deadlock
my open #1593 + #1657 fix; with them no hang on VM, laptop or 32-bit. #1772 (this) bounds the zero fill wait so it
cannot make the cycle permanent.

## Review by dcbeckman 2026-12-21: CHANGES_REQUESTED, fix written
dosfs_write() dropped file_cache_write()'s result: (a) a signal before anything was written left *length at the
full request and write() reported success; (b) after a short write the file kept the full grown size, its end old
disk data (also without signals: a buffer whose second half is unmapped). Fix (folded into the FAT commit): nothing
written -> fail and undo the growth; short write -> return what was written and _dosfs_undo_grow() to its end, not
below the old size. +16/-3 in kernel_interface.cpp, 0 warnings.

Test fatwr.c (scratch dir of this session; the reviewer's two cases): fill and free 1 GiB of 0xAA, then B = 3 appends
of 2 MiB from a half-unmapped buffer, A = 40 appends of 16 MiB under a 20 ms SIGALRM timer.
VM 110 x86_64 run 1 (base = main + #1593 + #1657 + #1772 as posted, fix = + review fix; only fat differs,
4e366072 vs 18a87396):
- base FAT: B 3/3 WRONG (write returned 1 MiB, size 2 MiB, ~1 MiB of 0xAA at the end); A WRONG (reported 658767872,
  size 671088640, 1 short write, 480212716 non-0x55 bytes).
- fix FAT: B 3/3 OK (size 1 MiB, all 0x55); A OK, but the timer cut no write short in that round, so (a) was not
  exercised: rerun with 5 A rounds queued.
- BFS (same in both, not changed by this PR): B 3/3 WRONG, A once WRONG (1 short write, 10 MiB of old data at the
  end). Same bug in Inode::WriteAt(): for the separate BFS change, see TODO.

VM 110 x86_64 run 2 (5 A rounds; evidence/review-fix-fatwr-vm110-x86_64-2026-12-21.txt):
- base FAT: B 3/3 WRONG; A 5/5 WRONG: 0 EINTR ever returned, 8 short writes, reported total below the size each
  round, 159-478 MB non-0x55 bytes (case (a): interrupted writes reported as written).
- fix FAT: B 3/3 OK; A 5/5 OK, rounds 3-5 hit 31 EINTR and 25 short writes: size = reported total, every byte 0x55.
- BFS (not changed here): B 3/3 WRONG; A 2-3 of 5 WRONG in each kernel. For the BFS TODO.
checkfs /boot exit 0 before each kernel.

VM 109 x86_gcc2 (base = main d0cd3af7f9 + #1593 + #1657 + block cache v3 + #1772 as posted, fix = + review fix;
kernel 2c322f20 and bfs 03eb478a the same, fat 3d19956e vs 2127233f; evidence/review-fix-fatwr-vm109-*):
- base FAT: B 3/3 WRONG; A 3/5 WRONG. fix FAT: B 3/3 OK; A 5/5 OK (11 EINTR, 25 short writes). BFS wrong in both.
- checkfs -c /boot exit 0, 0/0, before and after each kernel. Rolled back to stock 3092.
(First attempt built nothing: bundle base missing on VM 109; rebuilt against perf-main 4641666a1f.)

Completeness review of the review fix: nothing written -> *length 0 and the error, growth undone by the existing
failure path; short write -> B_OK, undo to max(written end, old size), so a zero-filled gap before pos stays;
*length 0 with B_OK -> B_IO_ERROR as before. The cache-disabled path (vfs_write_pages) returns the size written, so
"size unchanged = nothing written" only misreads a full write that also returned an error (not seen). off_t casts
fine on 32-bit. 80 cols, 0 warnings. REVIEW.md delta: still 2 commits, size fine, tests on both archs.
Pushed 70f03321cf (lease on d5b2184fd6) 2026-12-21; description updated, reply issuecomment-7926313652.
Re-requesting review via gh failed (no permission); the comment asks dcbeckman implicitly.

## Review fix 2 (PR watcher finding on 70f03321cf), pushed 5c448d2468 2026-12-21
70f03321cf ran _dosfs_undo_grow() (a same-length detrunc: cluster read+write, direntry write, FAT write under the
node and FAT locks) on every overwrite ending before EOF, since grownSize is the file size even when the write did
not grow it. Now: keep = max(pos + written, origSize); undo only if keep < grownSize.
Overwrite benchmark fatow (64 MiB FAT file, 20000 random 4 KiB pwrite + 20000 1-byte pwrite at 0, 3 rounds):
- x86_64 VM 110: 70f03321cf 0.093-0.129 s / 0.075-0.099 s; 5c448d2468 0.023-0.037 s / 0.012-0.014 s.
- x86_gcc2 VM 109: 70f03321cf 0.100-0.132 s / 0.087-0.106 s; 5c448d2468 0.033-0.038 s / 0.018-0.022 s.
fatwr with 5c448d2468: all B and A rounds OK on both archs (x86_64 4 runs, x86_gcc2 2 runs); checkfs /boot exit 0.
Unexplained: in fgzx-110 the 70f03321cf run produced no fatwr output after fatow and the job took ~1 h 45 min;
serial log was on but deleted by cleanup without capture (foreground ssh step, no stall watch). Rerun with nohup +
poll + KDL capture (fgzy): 70f03321cf 2/2 and 5c448d2468 2/2 finished in about 1 min each, no stall. Not reproduced.
Since then all scripts keep the full serial log (memory keep-serial-log-every-run).
Description updated (benchmark line); comment issuecomment-7930038067.

## 2026-12-24/25: approvals and KevinAdams05's gap
KevinAdams05 APPROVED 22:14Z (1/2; QEMU x86_64 + Supermicro NVMe real hardware, FAT32 image). DruSatori APPROVED 04:35Z (read only; pr-watch: DruSatori's approval does not count for branch protection). Still needed: dcbeckman's re-review (ping ~12-27) and a second counting approval.
Gap found by KevinAdams05 (non-blocking for both reviewers): dosfs_write() copies without the node lock, so a short first write's _dosfs_undo_grow() can cut off a second writer's data in the grown part. Partly introduced by this PR (the short-write undo is from the dcbeckman fix; before, a short write left old disk data). Not fixed here: holding the node lock over the copy is the page-writer deadlock; a fix needs a "did another write reach the grown part" check. Added to Known limits; reply issuecomment-8057212899. Tracked in IN-PROGRESS (unclaimed).

## Lost writes on 32-bit (x86_gcc2, VM 109, gq-109.sh, 2026-12-26)
Same test as on x86_64 (sigw + stress-ng `--dentry 2 --verify` under low memory load, 25 parts of 50 s), loaded files checked:
| build | files | signals | failed writes, file empty | writes returned 8 but data lost | parts with wrong dentry data | checkfs after |
|---|---|---|---|---|---|---|
| without #1772 | 26296 | 23409 | 0 | 22945 | 16 of 25 | exit 0, 0/0 |
| with #1772 | 52138 | 48554 | 48086 | 0 | 0 of 25 | exit 0, 0/0 |
Added to the PR text. #1772 has 2 approvals and waits for dcbeckman, who requested changes on 2026-12-21 (answered, asked again).
