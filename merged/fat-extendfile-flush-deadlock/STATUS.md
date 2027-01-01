# FAT: extendfile() flushes the file's own cache with the node lock held (deadlock)

**State: merged as RenkuOS PR #2056 (merge 510e2e17) on 2026-12-31 UTC.**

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

## 2026-12-24: x86_64 A/B on VM 108 (ff-108): fix passes, base panics
Build: one kernel for both (29b39c6d: main + #1933 follow-up 64fad6cea0 + TEST ONLY block cache counters), bfs 3f5364b6 for both; fat 7f38858f (base, main) vs fat 3f54642c (fix 0c1855e4f0, whose vfs_vnops.c change is byte-identical to d593ad6180 on the PR branch). md5 of each file checked at its loaded path before each run. Stock 3596 userland, 4 GiB FAT scratch disk.
Workload per run: churn phase 600 s (stress-ng --dentry 4 --dentries 4096 --dir 2 --rename 2 on FAT + --vm 2 --vm-bytes 45% --vm-keep), hang phase 600 s (stress-ng --revio 2 on FAT + a loop of 32 MiB cp copies onto FAT + --vm 2 pressure, the original hang's workload), then revio-ts 120 s with timestamps.
| run | churn phase | hang phase | result |
|---|---|---|---|
| base1 | PANIC after 1 min: file_cache_disable(NULL) <- vn_fsync_buf <- extendfile | not reached | panic |
| base2 | PANIC after 1 min, same trace | not reached | panic |
| fix1 | passed: dentry 4, dir 2, rename 2, vm 2; 0 failed | vm passed; cp loop kept copying; revio 1 of 2 'failed' (ftruncate EINTR at the end of the run, see below) | no panic, no hang |
| fix2 | passed, same | revio 2 passed, vm 2 passed; 331 cp copies in 600 s | no panic, no hang |
checkfs -c /boot exit 0 before every run and after both base resets; panic lines on the fix kernels: 0. FAT unmount status 0 after each fix run.
The revio failures (fix1 hang phase, and revio-ts in both fix runs) are all 'ftruncate failed ... (Interrupted system call)' with both instances in the same second as the run's end (revio-ts 00:23:37 -> 00:25:37, failures stamped 00:25:37): the end-of-run SIGALRM, tracked separately in IN-PROGRESS ("stress-ng revio: ftruncate() fails with EINTR"), on base kernels too, not this fix.
Evidence: evidence/ff-108-x86_64-ab.txt (the whole run log incl. per-50-s samples), base panics in evidence/dir-null-panic-108-x86_64-*.txt.
Next: 32-bit A/B on VM 109 (x86_gcc2 + x86), soak, completeness review, REVIEW.md, ponytail audit, PR.md with revert plan, then gh pr ready 2056.

## 2026-12-24: completeness review (branch 6c04ab423b)
- Callers: vn_fsync_buf() has one caller, extendfile() (msdosfs_fat.c:1108), reached for regular files (file cache) and directories (createde(), no file cache). Both cases are handled: NULL v_cache returns 0, a regular file is synced.
- Sibling: bwrite() (vfs_bio.c:505) already syncs a file this way (v_sync = true around file_cache_sync()), with the caller holding the node lock; the fix uses the same pattern.
- Busy pages: file_cache_sync() -> VMCache::WriteModified() -> vm_page_write_modified_page_range(), which skips busy pages (vm_page_writer.cpp:937 `if (page->busy || ...) page = NULL`). The page writer marks its pages busy and drops the cache lock before its I/O, so the sync can't wait for the page writer's node-lock wait.
- v_sync = true during the sync makes a concurrent dosfs_io() return B_UNSUPPORTED (kernel_interface.cpp:1079), so the file cache falls back to synchronous writes; same as bwrite().
- Error path: the return value of file_cache_sync() becomes a POSIX error, and extendfile() ignores it, as it ignored the old one; no lock or reference taken.
- 32/64-bit: no width-dependent code. Style: the doc comment was rewrapped to 80 columns (tabs as 4); comment-only amend d593ad6180 -> 6c04ab423b, force-pushed with a lease. The tested binaries (0c1855e4f0) are the same code. Comments and commit message match the code.
- FreeBSD: vn_fsync_buf() there flushes bufs (writes them), it does not drop them, so writing back is closer to the original meaning than dropping the cache was.

## 2026-12-24: REVIEW.md pass (RenkuOS/PlanAndGovernance REVIEW.md, fetched today)
- §1 intake: Signed-off-by and Assisted-by on the commit; no foreign code (§1.3 n/a); the draft PR needs its final "How this was tested" (§1.4) and a short summary (§1.5) when it is marked ready.
- §2 size: +16/-11 in one file, normal review.
- §3/§4 class: FS write path = high-risk: 2 approvals, real hardware + stress run + revert plan. Stress: VM 108 A/B done, VM 109 32-bit queued. REAL HARDWARE STILL NEEDED: laptop FAT USB run (fat add-on only, built on a VM; no jam on the laptop) before ready. Revert plan: a single-commit revert brings back the deadlock and the directory panic, no on-disk format change.
- Tier 1: x86_64 tested; x86_gcc2 queued on VM 109 (CI builds x86_gcc2h).
- §9: 1 error paths ok (no locks taken); 2 locks: removes a wait for busy pages under the node lock, no new lock; 3 teardown n/a; 4 lifetimes: no refs; 5 untrusted input n/a; 6 widths n/a; 7 endianness n/a; 8 ABI none; 9 idiom = same as bwrite(); 10 testing: reproducer (churn panics base 2/2, passes fix 2/2) in STATUS.
Result: no blocker; ready once the 32-bit run, the real-hardware run and a soak are done.

## 2026-12-24: ponytail audit (fat-fsync-buf-no-wait 6c04ab423b)
What this repo does: RenkuOS FAT driver (a FreeBSD msdosfs port on Haiku's file and block caches); the change is in the low-memory path of extendfile(). Load assumed: FAT volumes on USB sticks and SD cards, written while memory is nearly full; many files and directories created at once.
Must: none.
Should:
1. fat/bsd/kern/vfs_vnops.c:95-110. What: the sync writes all modified pages of the file, not only the newly extended part. Problem: with a big dirty file, extendfile() under memory pressure can write a lot with the node lock held, so other users of that file wait (no deadlock; the old code dropped the whole cache, which was worse). Fix: none needed now; a range sync (file_cache_sync has no range form) would be a larger change. If we skip it: latency spikes on one file under memory pressure, as before.
Nice to have:
2. msdosfs_fat.c:1106-1108. What: the call is made after every cluster when memory is severe. Problem: repeated syncs during a big append. Fix: rate-limit per call of extendfile(). If we skip it: extra writes only while memory is severe.
3. No in-tree test (a FAT churn + memory-pressure test needs a scratch disk); evidence lives in STATUS.
Verdict: ready once the tests above are done; the change is the smallest one that removes both the deadlock and the NULL panic.
Lean: -0 lines (nothing removable; the NULL check and one changed call are the whole fix).
Not checked: SD card hardware, other low-memory callers in the msdosfs port (none call vn_fsync_buf()), FAT with MNT_SYNCHRONOUS.

## 2026-12-24/25: real hardware, laptop (Dell XPS 15 9560, 32 GiB, NVMe SK hynix PC300 1c5c:1285), first run: low-memory path NOT reached
Fix test package only (kernel cfe107d7 + bfs 3f5364b6 = main + #1933 follow-up + TEST ONLY counters, fat 3f54642c = the fix; built on VM 108, md5 checked loaded); FAT on a 4 GiB image file on /boot (diskimage), uts-lap.sh = the VM workload; 2 runs, then stock 3596 restored (kernel b661f318), checkfs -c /boot exit 0 before and after.
Result: no panic, no hang; churn passed both runs (dentry 4, dir 2, rename 2, vm 2); hang phase run1 revio 1 of 2 'failed' with the end-of-run ftruncate EINTR (known, not this fix), run2 all passed; 3802 cp copies in run1.
BUT free memory never went below ~15.9 GB (stress-ng --vm 2 --vm-bytes 45% took only ~8 GB per instance here), so vm_page_count_severe() was never true and extendfile() never called vn_fsync_buf(). The run shows the fix package is stable on real hardware, not that the fixed path works there. Rerun queued with --vm 4 --vm-bytes 22% (about 29 GB).
Side note: the laptop's /boot already showed "4881290 blocks could be freed" (about 9.3 GiB leaked) in checkfs -c BEFORE this run, same count after; not from this test.
Evidence: evidence/laptop-x86_64-run1.txt.

## 2026-12-25: 32-bit (x86_gcc2) A/B on VM 109, first run: low-memory path NOT reached
Same branches as ff-108 (ff-base / ff-fix 0c1855e4f0), built in ~/perf32/tree: kernel 40594e09, bfs 048366fa for both, fat d8ce6654 (base) vs b9fa4e67 (fix). 4 runs, all ended; churn passed in all 4; no panic, including the base, because free memory stayed near 2 GB (one 32-bit stress-ng vm process cannot take 45% of 4 GiB), so extendfile() never called vn_fsync_buf(). Not valid as a fix test. Rerun queued (ff3-109: vm 4 x 22%, plus TEST ONLY block cache walk timing).
cp copies in the hang phase: base 337 / 345, fix 26 / 323. The fix1 outlier is not explained by the FAT change (its path did not run); it coincides with a block cache walk storm (369787 get calls, 21 M dirty blocks skipped, 11879 walks that found nothing), see abandoned/block-cache-unused-followup/STATUS.md.
Evidence: evidence/ff-109-x86_gcc2-run1.txt.

## 2026-12-25: laptop run 2 still without memory pressure; my mistake in the stress-ng size
stress-ng splits a percentage --vm-bytes across the workers, so "--vm 2 --vm-bytes 45%" is 45% in total and "--vm 4 --vm-bytes 22%" (run 2) only 22%: lowest free memory 24.9 GB of 32. Run 2 result otherwise as run 1: no panic, no hang, churn passed both runs (vm 4 workers), hang phase revio 1 of 2 'failed' with the end-of-run EINTR in both runs, 3480/3565 cp copies; stock 3596 restored, checkfs exit 0 (same 4881290 could-be-freed as before, pre-existing).
The VMs reached pressure at 45% total only because 4 GiB is small. Fixed: laptop run 3 queued with --vm 4 --vm-bytes 90% (behind nvmm-audit's t392/t395); the queued 32-bit rerun (ff3-109, not started) now uses 4 workers at 90% total too.
Evidence: evidence/laptop-x86_64-run2.txt.

## 2026-12-25: 32-bit (x86_gcc2) A/B on VM 109 with real memory pressure (ff3-109): fix passes, base panics
Same fat binaries as run 1 (base d8ce6654, fix b9fa4e67), kernel 2a59b77b (+ TEST ONLY timing), bfs 048366fa; uts-vm4.sh = the VM workload with stress-ng --vm 4 --vm-bytes 90% (total).
| run | result |
|---|---|
| base1 | PANIC after 1 min: file_cache_disable+0x0a <- vn_fsync_buf+0x50 <- extendfile+0x228 <- createde+0x45 <- dosfs_create (the directory case) |
| base2 | PANIC after 1 min, same trace |
| fix1 | passed: churn (dentry 4, dir 2, rename 2, vm 4), hang phase revio 2/2 + vm 4/4, 847 cp copies; no panic |
| fix2 | passed, same; 1264 cp copies; no panic |
checkfs -c /boot exit 0 before each run and after the base resets. Both architectures now show the same thing: the stock driver panics within a minute under FAT create churn with memory nearly full, the fixed one does not.
Evidence: evidence/ff3-109-x86_gcc2-ab.txt.
Remaining before ready: laptop run 3 (90% memory, queued), the x86_64 soak (running on VM 108), PR.md with revert plan, ready.

## 2026-12-25: laptop run 3 (real hardware, 90% memory): fix passes under real pressure
Fix package (kernel cfe107d7, bfs 3f5364b6, fat 3f54642c), stress-ng --vm 4 --vm-bytes 90% (total). Lowest free memory 0.99 GB of 32 GB (runs 1-2 never went below 16 GB), so the low-memory path in extendfile() was reached.
2 runs x 25 min: no panic, no hang; churn dentry 4 + dir 2 + rename 2 + vm 4 passed both runs; 3362 / 3496 cp copies; hang phase revio: in each run one of the 2 instances failed with the known end-of-run ftruncate EINTR (stress-ng side, batch item; the second log of run 2 shows 2/2 passed). Stock 3596 restored (kernel b661f318), checkfs exit 0 (the same pre-existing 4881290 could-be-freed count as before the runs).
Evidence: evidence/laptop-x86_64-run3.txt. Remaining: the x86_64 soak (VM 108, running), PR.md + revert plan, ready.

## 2026-12-25: x86_64 soak passed; duplicate check; ready
Soak (ffs-108, VM 108, fix package only, 5 x 25 min back to back, churn + revio + cp under memory pressure): no panic, no hang, churn passed 5/5, cp copies 296/302/345/376/336, checkfs exit 0 after each run; one revio instance in each run hit the known end-of-run ftruncate EINTR. VM rolled back to stock. Evidence: evidence/ffs-108-x86_64-soak.txt.
Duplicate check: pr-watch dupcheck.ps1 2056: no other open PR touches the files or names the functions; RenkuOS open-PR search (vn_fsync_buf / extendfile / fat fsync): none; upstream Haiku vfs_vnops.c last changed 2024-07-30 (f99ca9a5a2), unchanged. Branch 6c04ab423b merges cleanly with current main, CI green.
All steps done (A/B x86_64, 32-bit A/B, real hardware under pressure, soak, completeness review, REVIEW.md, ponytail audit, revert plan, PR.md): PR body replaced with PR.md and #2056 marked ready.

## Four-tool review of #2056 (head 6c04ab423b, 2026-12-25)
- renkuos-code-reviewer agent: no blockers; PR text notes (stale "no FAT changes since" after #1791, loose bwrite()
  comparison) fixed in the PR body.
- /code-review medium: (1) "syncs while v_resizing" = not a regression: the guard keeps file_cache_write() out of a
  locked node; the old FlushAndRemoveAllPages() wrote the same pages at the same point (also traced by the agent).
  (2) REAL: extendfile() calls vn_fsync_buf() once per new cluster under severe memory; file_cache_sync() keeps clean
  pages, so each call walks all pages again under pm_fatlock. Fixed in commit 2, 451b8e5654 "fat: write the file back
  once per extendfile() call" (local, not pushed yet: pushing drops the two approvals).
- renkuos-pr-review skill: still to run.

## r1 vs r2 on VM 109 32-bit (ffg-109.sh, own snapshot, rolled back; same kernel fdf37f64, fat r1 b9fa4e67, r2 0bb3ce81)
Grow 1 GiB -> 3 GiB (truncate -s 3G) on FAT under stress-ng --vm 2 --vm-bytes 90%, 3 runs: r1 57.2 / 20.2 / 9.2 s,
r2 18.7 / 8.6 / 8.6 s. Then 10 min dentry 2 + dir + rename + revio 2 on FAT + vm 90% --verify: both passed dentry,
dir, rename; revio 1 failed in both (ftruncate EINTR, kernel without truncate-no-eintr). No panic, checkfs 0.
NEW, OPEN: r1 run logged "dentry: 1 files did not contain the expected graycode check data" twice (8 bytes read back
from a new file had the wrong value); the r2 run did not (one run). Also seen once in the truncate-no-eintr soak
(kernel with the truncate fix + #2056 r1). So it is in FAT, not in the truncate fix; whether #2056 causes or only
exposes it is unknown (FAT without #2056 panics under this load). Next: FAT without #2056 at a pressure below the
panic path; with #1772 (zero-fill old data) applied; dgc-108.sh repro running.

## Graycode follow-up (2026-12-25)
Same FAT load (revio 2 + hdd + fallocate + dentry --verify) 4 x 6 min, err: lines kept:
| run | FAT module | vm pressure | graycode failures (read back vs expected) |
|---|---|---|---|
| dgc-108 x86_64 base | #2056 r1 | 60% | 1 (0 vs 7e4) |
| dgc-108 x86_64 fix (+truncate fix) | #2056 r1 | 60% | 1 (0 vs 6bb) |
| dgl-109 32-bit base | stock main | 30% | 0 |
| dgl-109 32-bit fix | #2056 r2 | 30% | 1 (8786858483828180 vs 674) |
Total so far: 6 sightings, all with #2056 (r1 5, r2 1); 0 in 4 parts of stock FAT (lower pressure only: stock
panics at 60%). Mostly a new 8-byte file reads back as zeros; once as bytes 0x80..0x87 (another file's data?).
=> #2056 converted to DRAFT on 2026-12-25 (user OK) with a hold comment; r2 not pushed.
Running: dgn-108 / dgn-109, TEST ONLY FAT with vn_fsync_buf() a no-op (f82c7101bb, no write back at all; no panic
possible) vs #2056 r2, 60% pressure, 8 x 6 min each. If the no-op has failures too, the bug is older FAT code
exposed by surviving the load; if only #2056 does, the write back itself corrupts (look at file_cache_sync vs
v_resizing / the new-cluster anonymous buffers).

## No-write-back test (dgn, 2026-12-25): the wrong data is NOT caused by #2056
TEST ONLY FAT whose vn_fsync_buf() does nothing (f82c7101bb), 8 x 6 min, vm 60%, same FAT load:
| VM | parts with a graycode failure | values read back |
|---|---|---|
| 108 x86_64 | 4 of 8 (3, 5, 7, 8) | c7c6c5c4c3c2c1c0, 0, 1f1e1d1c1b1a1918, b7b6b5b4b3b2b1b0 |
| 109 32-bit | 3 of 8 (2, 4, 5) | 0, 0, 4f4e4d4c4b4a4948 |
So the write back of #2056 is not needed for the failure: an older bug. Values are zeros or counting byte patterns,
which look like another stressor's data (not yet traced to one). Stock FAT at 60% can't be tested (panics); at 30%
it had 0 in 4 parts. To do: own claim + investigation (new clusters / stale blocks; try #1772, zero-fill of old data).

## OPEN: #2056 r2 (451b8e5654) x86_64 stopped answering ssh
dgn-108 second half (kernel 5bcbd12f, fat 8534c4a8), start 20:19:59: all of the first 5 one-minute ssh polls failed
("Connection timed out during banner exchange": TCP answers, sshd does not). The script called it a hang and rolled
back, so no registers or KDL state. Serial: no panic, no KDL; last lines "low resource pages: critical -> note" and
repeats. Could be a real hang or memory starvation; NOT proven either way. First x86_64 run of r2; r1 passed 8 parts
of this load on x86_64 (dgc-108) and r2 passed 4 parts at 30% on 32-bit. r2 32-bit at 60% is running (dgn-109).
Before pushing r2 / un-drafting: rerun r2 AND r1 on VM 108 under the same conditions, and on missed polls capture
ping, registers and KDL thread/stack state before any rollback. Serial log kept locally.
- dgn-109 second half, r2 32-bit at 60% (2026-12-25): ran all 8 parts (48 min), no hang, no panic; graycode failures in
  5 of 8 parts (no-write-back FAT: 3 of 8 on the same VM; too few runs to call that a difference). revio failures =
  the known ftruncate EINTR (kernel without truncate-no-eintr). VM 109 rolled back to stock.
- NEXT: r1 vs r2 on VM 108 x86_64 (stock 3596, held until Sat 2026-12-26 20:00), with state capture on missed polls.

## Wrong data: air/OS 498fe31b93 is not the whole answer (fdb-109, 32-bit, 2026-12-25/26)
#2056 r2 without / with 498fe31b93, 8 x 6 min each, vm 60%, same kernel 8d2d9efe:
| FAT | parts with a graycode failure | read back |
|---|---|---|
| r2 | 3 of 8 | 1f1e1d1c1b1a1918, c7c6c5c4c3c2c1c0, 8786858483828180 |
| r2 + 498fe31b93 | 1 of 8 | 90e57140833df700 |
fsck.fat -n clean after both (the test removes its files, so this only shows no lasting damage). dentry stops at its first bad
file, so "1 file" per part is the maximum. 1 vs 3 of 8 is too few to call it a real drop; the failure is still there.
x86_64, r2 (dgr-108 fix1): 5 of 8 parts (0, 0, and three counting patterns).
- The counting patterns are stress-ng hdd's data (data_value(): offset + index, starts at a multiple of 8 for each 4 KiB cluster).
- Ruled out by reading: a page write through the old file map after a truncate. detrunc() shrinks the map (vnode_pager_setsize())
  with the node write locked.
- Next: fst-108.sh (after vnt-108.sh): files with unique stamps on a zeroed disk, stop at the first bad one, unmount, then
  fsck and a raw search for the missing stamp from the host. Tells apart: written elsewhere / never written / stale entry.

## Unique stamp test 1 (fst-108, x86_64, VM 108, 2026-12-26 03:16-05:27)
One hour without and one with air/OS 498fe31b93: no bad file in either, no panic. Weak: with sync() next to the load each checker
got one round of 2048 files per 5 min part (about 18,000 files an hour), so it says nothing about that commit. Next: fst2-108.sh,
four checkers with 256 files (two without sync) plus stress-ng dentry --verify, 90 min, without the commit only.

## Wrong data. Likely cause: a signal during write() (2026-12-26, by reading, test running)
stamp test 2 (fst2-108, x86_64, stopped early after 3 of 18 parts): stress-ng dentry --verify failed in 2 of 3 parts, always 1 file;
the unique stamp checkers found nothing. They never get a signal; dentry does, when its time is up.
- dosfs_write() grows the file first. do_cache_io() then waits in WaitIfOverQuota(B_CAN_INTERRUPT). A signal there returns the error,
  but partial() leaves *_size alone when nothing was copied. dosfs_write() (main) drops the error and only looks at *length == 0, so
  it reports a full write. The file keeps the new size over old disk contents.
- That is old behavior on main. My open #1772 (5c448d2468) has the check for it ("*length == requested" -> nothing written -> undo the
  growth). None of the failing builds above had #1772.
- Test: gq-108.sh, #2056 r2 + 3 vnode commits without / with #1772, 25 x 60 s each, dentry --verify plus sigw.c (writes hit by a
  timer signal every 7 ms, read back). If it holds, air/OS 498fe31b93 is not needed for this bug.

## Wrong data in dentry --verify: explained, and #1772 fixes it (gq-108.sh, VM 108 x86_64, 2026-12-26)
Not caused by #2056. A signal ends the quota wait in do_cache_io() before anything is written; dosfs_write() on main drops the error and
returns the full count. Base = main bac79fed01 + #2056 r2 + vnode table commits, fix = + #1772's two commits (5c448d2468). 25 parts of 50 s,
sigw (8 byte writes under a 7 ms timer, read back) next to vm/revio/hdd/fallocate/dentry --verify:
base: 30674 files, 27940 signals, 27613 writes returned 8 with other data in the file, 0 errors; dentry wrong data in 17 of 25 parts.
fix: 70865 files, 68053 signals, 67752 writes failed with the file left empty, 0 lost; dentry wrong data in 0 of 25 parts.
Posted on #1772 (description and comment). 32-bit run of this test: still to do.

## r2 pushed to #2056, reviews of both commits (head 451b8e5654, 2026-12-26)
The two reasons for the draft are settled: the wrong data is an older bug fixed by #1772 (17 of 25 parts on x86_64, 16 of 25 on 32-bit
without it, 0 with it), and the x86_64 hang was the vnode table deadlock (#2232; it also stopped r1).
- renkuos-code-reviewer: no blockers. v_resizing is set for every growth of a regular file, the new clusters add no modified pages to the
  file cache, directories are not affected. Older bugs it noted: the undo of a failed write racing with a truncate (fixed by #1772), and
  getblk() unchecked in extendfile() (#2079). Still nobody's: unchecked malloc() in getblkx() (vfs_bio.c).
- renkuos-pr-review: no blockers. /code-review medium: no important findings. Ponytail: nothing to remove, no scale problem left (one walk
  over the file's pages per call instead of one per cluster).
- Duplicates: #2079 and #1772 touch the same file or function, other bugs; both merge cleanly with this branch.
(Done 2026-12-30, see below.) STILL DRAFT. Missing: a laptop run with BOTH commits under 90% memory (it ran r1 only), waits until the user is back (no memory exhaustion
on the laptop while away). Then: mark ready, ask KevinAdams05 and DruSatori to approve again.

## 2026-12-26: the panic seen again on x86_64 without this PR
VM 108, stress-ng revio + hdd + dentry on FAT with memory filled, a build without #2056: vm_page_fault at 0x0 in file_cache_disable(),
vn_fsync_buf() <- extendfile() <- createde() <- dosfs_create() (a new file in a directory that has to grow). The NULL check of this PR
covers it. The rerun with this PR in the build is queued.

## 2026-12-30: laptop run with both commits, and new VM runs on a current build (still draft)
Load: a 600 MB FAT16 image file, 6 workers (create, write, read back, remove), then nearly all memory and swap taken by memhog.
- Laptop, x86_64, NVMe, both commits on build 4281 with main's FAT driver, #1772 and a WiFi driver fix: 300 s with normal memory and
  3 x 600 s with 0 to 4 MB free at the lowest point. No panic, no hang, 0 bad files, 5413 files correct before and after mounting again,
  fsck.fat -n without complaints. The volume was nearly full in round 3. This was the run that was missing.
  evidence/fsb-laptop-x86_64-both-commits.txt
- G6VM 1, x86_64, build 4859, driver from main: deadlock in the first low-memory round, no panic. extendfile() -> vn_fsync_buf() ->
  file_cache_disable() waits for busy pages with the FAT lock held; two writers in write_to_file() and the page writer wait for that lock.
  Same VM with both commits: 300 s normal and 2 x 600 s with 1 MB free at the lowest point, 0 bad, 2373 files correct before and after
  mounting again, fsck.fat -n without complaints. evidence/fsb-g6vm1-x86_64-base-deadlock-fix.txt
- G6VM 11, x86_gcc2h, build 4859, FAT32: driver from main: the same deadlock, same stacks. With both commits: 300 s normal and 2 x 600 s
  with 0 to 2 MB free at the lowest point, 0 bad, 2570 files correct before and after mounting again, fsck.fat -n without complaints.
  evidence/fsb-g6vm11-x86_gcc2h-base-deadlock-fix.txt
- Duplicates: #2450 also changes extendfile(), another bug (end of a long FAT32 file); the two merge cleanly.
READY since 2026-12-30, head 451b8e5654. KevinAdams05 and DruSatori approved only the first commit (6c04ab423b); asked both again.
