# bfs-short-write: STATUS

## Problem
Inode::WriteAt() grows a file (SetFileSize + WriteBack in the transaction) before file_cache_write(). A short write
(partly mapped buffer, signal half way) kept the full new size: the end read old disk data. A write the file cache
stopped part way with an error failed although data was written. bfs_write_stat() ignored a failed
FillGapWithZeros() and returned 0 with old data in the file.
Found by the fatwr test written for the #1772 review (dcbeckman's cases): VM 110 x86_64 2026-12-21, BFS B 3/3 wrong
(write returned 1 MiB, size 2 MiB, 1 MiB of 0xAA), A 2-3 of 5 rounds wrong.
Standard: POSIX write(): the file offset and size advance by the bytes actually written; ftruncate(): the extended
part reads as zeros. Linux (generic_perform_write + ext4) trims blocks allocated past i_size after a short write
(ext4_truncate_failed_write); FreeBSD UFS ffs_write truncates back on error (IO_UNIT) / keeps only written bytes.

## Fix (c9130eda65, on main 4e920a21cf)
- WriteAt: if file_cache_write() wrote part and returned an error, return the part (B_OK); a short write that grew
  the file cuts it back with SetFileSize() to max(old size, end of what was written) (old size if nothing).
- A failed write needs nothing: bfs_write() does not finish the transaction, its abort runs
  Inode::TransactionDone(false) -> UpdateNodeFromDisk(), which also resets the file cache and map size.
- bfs_write_stat: return FillGapWithZeros()'s error; the transaction aborts and restores the old size.
Duplicate check: see IN-PROGRESS.md (none).

## Tests (running)
VBox build (kernel + bfs + fat from main and main + fix), VM 110 x86_64 bsw-110.sh: BFS scratch, fatgap 10 + fatow 3
+ fatwr, 2 runs each, nohup + poll + KDL capture, full serial log kept. VM 109 x86_gcc2 bsw-109.sh: the same, once each.

## VM 109 x86_gcc2, unstacked (main 4e920a21cf vs + fix), 2026-12-21
Base: fatgap round 1 ftruncate left 234116769 bytes of old data (the bug; other rounds clean, 0 EINTR returned),
fatwr B 3/3 WRONG, A 5/5 OK (no write was cut short). checkfs /boot 0/0.
Fix: PANIC within 1 min (evidence/panic-32bit-unstacked-*): ASSERT BlockAllocator.cpp:484 in AllocationGroup::Free
<- _ShrinkStream <- SetFileSize <- the new shrink in WriteAt (fatwr A, 16 MiB append at 496 MiB cut short).
Cause: an aborted transaction restores the bitmap but not the groups' in-memory info (first free, free count, largest
free range); a later allocation then leaves the largest-range hint covering allocated blocks, and freeing them asserts.
The fix makes aborts (failed ftruncate fill) and frees (shrink after a short write) much more common, so it hits it
at once. My #1495 (approved, MERGEABLE) restores that info on abort and names the same assertion.
=> This change depends on #1495. Restacked: bsw2-base = main + #1495 (3d2c3855e0), bsw2-fix = + fix (b4b4ab1966).
Re-running VM 109 on the stack. The unstacked VM 110 x86_64 run (bsw-110) is still going.

## VM 110 x86_64, unstacked (main 4e920a21cf vs + fix), 2026-12-21 (evidence/vm110-unstacked-*)
Base (2 runs): fatgap ftruncate returned 0 with 1 MB to 422 MB of old disk data in 12 of 20 rounds; fatwr B 6/6
WRONG; A one round WRONG (short write, 11796480 bytes old data); overwrites 0.023-0.032 s / 0.011-0.013 s.
checkfs /boot exit 0.
Fix: 2/2 PANIC within 1 min, the same ASSERT BlockAllocator.cpp:484 via _ShrinkStream. Confirms the #1495 dependency.
Stacked x86_64 run (VBox build bsw2, VM 110 bsw2-110.sh) started.

## VM 109 x86_gcc2 on #1495 (main + #1495 vs + fix), 2026-12-21 (evidence/vm109-on-1495-*)
No panic. Base: fatgap no old data this run; fatwr B 3/3 WRONG; A round 4 WRONG (1 EINTR + 1 short, size 654311424
vs reported 646709248). Fix: B 3/3 OK, A 5/5 OK (no write cut short this run), overwrites unchanged
(0.029-0.037 / 0.018-0.024 s both). checkfs /boot exit 0 before and after each.
Fix fatgap: ftruncate to 512 MiB under the 20 ms timer returned EINTR in rounds 4-10 with the size back at 0 (no old
data). Correct, but a program with a frequent timer could never grow a file that way, because on main any signal ends
the zero fill. #1772's file_cache commit (a fill ends only on a kill, waits at most 1 s for the quota) removes that:
=> stack on #1495 AND #1772 (file_cache commit) before a PR; re-test the ftruncate case on that stack.

## VM 109 x86_gcc2, full stack (main + #1495 + #1657 + #1772 + block cache v3; vs + fix), 2026-12-21
(evidence/vm109-full-stack-*) No panic, checkfs /boot exit 0 before and after each. Base: fatgap 0 old data (the
#1772 fill change already keeps signals out), B 3/3 WRONG, A 5/5 OK. Fix: fatgap 10/10 ftruncate OK (no EINTR now),
B 3/3 OK, A 5/5 OK (4 EINTR, no short write this run). Overwrites 0.030-0.036 / 0.018-0.020 s, same in both.
=> Stack for the PR: #1495 + #1772 (needs #1657). x86_64 full-stack run queued (VBox build, then VM 110).

## VM 110 x86_64 on #1495 (main + #1495 vs + fix), 2 runs each, 2026-12-21 (evidence/vm110-on-1495-*)
No panic. Base: ftruncate returned 0 with 1 to 363 MB of old data in 6 of 20 rounds; B 6/6 WRONG; A 10/10 OK.
Fix: ftruncate EINTR with the size back at 0 in rounds 4-10 of both runs (no old data; see the #1772 note); B 6/6 OK;
A 10/10 OK incl. 2 short writes (shrink path ran, size = reported). Overwrites 0.023-0.028 / 0.011-0.013 s in both,
except one 0.864 s first round in fix run 1 (to re-check on the full-stack run). checkfs /boot exit 0.

## VM 110 x86_64, full stack (main + #1495 + #1657 + #1772 + block cache v3; vs + fix), 2026-12-21
(evidence/vm110-full-stack-*) No panic. Base (2 runs): fatgap 0 old data; B 6/6 WRONG; A 3 of 10 rounds WRONG (short
writes: size above the reported total, up to 10706385 bytes of old data). Fix run 1: fatgap 10/10 OK (no EINTR),
B 3/3 OK, A 5/5 OK with 4 short writes (size = reported). Overwrites 0.023-0.027 / 0.012-0.013 s in both (the
0.864 s outlier did not recur). checkfs /boot exit 0.
Fix run 2 did not test: the BFS scratch volume from run 1 was mounted at boot and the remote script stopped
("scratch mounted"); harness issue. The remote script now unmounts it; fix kernel re-run twice (bsw3b-110) started.

Fix-kernel rerun on the full stack, 2 runs (evidence/vm110-full-stack-fix-rerun-*): fatgap ftruncate 20/20 OK, pwrite
past end 19/20 OK + 1 EINTR with the size left at 0 (correct: nothing written, nothing kept); B 6/6 OK; A 10/10 OK
with 6 short writes; checkfs /boot exit 0; no panic.
Open: overwrite outlier 0.888 s / 0.368 s in one fatow round (fix run 2, round 2); with the 0.864 s one on #1495 that is
2 of ~21 fix rounds, 0 of ~21 base rounds. The change does not reach overwrites (they never grow the file). A/B
benchmark started (bow-110: fatgap then fatow 10 rounds, 3 runs per kernel).

## Overwrite outlier A/B, VM 110 x86_64 full stack, 2026-12-22 (evidence/vm110-overwrite-ab-*)
fatgap (512 MiB growth) then fatow 10 rounds, 3 runs per kernel: base 29 of 30 rounds 0.023-0.030 s and one 0.820 s
(base3 round 5); fix 30 of 30 0.023-0.033 s. 1-byte pass 0.011-0.015 s in both. The ~0.85 s rounds are noise
(page writer after the big growth), not this change. checkfs /boot exit 0 after every run.
Next: light soak A/B (bsl110: fatlite, FAT scratch + /boot BFS, 2 runs each) running; then 32-bit soak, REVIEW.md.

## Completeness review, 2026-12-22
- Paths: WriteAt (short write after growth -> SetFileSize(keep); partial error -> B_OK with the part; nothing written
  -> error, transaction aborts, TransactionDone(false) -> UpdateNodeFromDisk resets size, file cache and map);
  bfs_write_stat (FillGapWithZeros error -> return -> abort). Shrink failure -> error -> abort (old size).
- Locks: SetFileSize under fLock (writeLocker) with fGapLock still held exclusively, as the grow path; the journal
  transaction is held by this thread from the grow, so no truncate runs in between. fLock released before
  file_cache_write as before.
- keep = oldSize when nothing was written but B_OK (no 0-byte growth kept); keep >= pos when the gap was zero-filled
  and data written, so the zeroed gap stays.
- 32/64-bit: off_t arithmetic with an explicit (off_t) cast of the size_t length; tested on both.
- Dependency: #1495 (abort must restore the allocator's group info; without it the new frees assert at
  BlockAllocator.cpp:484, seen on both archs) and #1772 (fill ends only on a kill; without it a big ftruncate under a
  frequent timer always returns EINTR, though correctly). #1772 needs #1657.
- Siblings: ext2 Inode::WriteAt has the same pattern (Resize before the write, FillGapWithZeros result ignored, no
  cut back after a short write): separate follow-up. ntfs grows with ntfs_attr_truncate; reads past the initialized
  size return zeros in ntfs-3g, so probably no old data there (not tested). FAT: #1772. nfs4/userlandfs: server side.
- Style: 80 columns (tab 4), comments say why; no new files.

## REVIEW.md pass, 2026-12-22
- §1: Signed-off-by + Assisted-by in the commit; no ported code; tests and summary go in PR.md.
- §2: 2 files, +30/-3, one commit: small. Stacked on #1495 and #1772 (say so in the PR; merge after them).
- §3/§4: file system write path = high-risk: 2 approvals, stress run, revert plan, real hardware. Stress: light soak
  x86_64 (bsl110, queued behind bfs-reset on VM 110) and 32-bit revio soak (bss3-109, queued behind alan-be on VM 109).
  Real hardware: laptop A/B still to do. Revert plan: revert the one commit; no on-disk format, ABI or API change.
- §3 Tier 1: built and run on x86_64 and x86_gcc2 (A/B on main, on #1495, on the full stack; both archs).
- §9: error paths above; locks above; widths cast; no ABI change; reproduction = fatgap.c + fatwr.c + fatow.c.
Open before a PR: soaks (both archs), laptop run, PR.md, duplicate re-check, #1495 and #1772 merged (or stack noted).

## x86_64 light soak, first try, 2026-12-22: stopped by the known FAT double free
fix1 panicked after 1 min in FAT (fat-cluster-double-free: usemap_free from dosfs_remove_vnode, --filerace on the
FAT scratch); not this fix (FAT is the same in base and fix, and this stack lacks the FAT fix). checkfs -c /boot
exit 0 before the run. Rerun queued with the same load on a BFS-formatted scratch (bfslite-remote.sh: scratch + /boot,
checkfs on both after), which tests this change on both disks.

## 32-bit revio soak A/B, VM 109 x86_gcc2, full stack, 2026-12-22 (evidence/vm109-soak-revio-2026-12-22.txt)
base = main + #1495 + #1657 + #1772 + block cache v3, fix = + this fix; loaded files proven by md5 (kernel 495bff08
in both, bfs 328957e9 base / d18901b3 fix, fat 65117d39). 2 runs each, 20 min: revio on the 4 GiB FAT scratch alone,
then FAT scratch + /boot. All 4 runs ended: revio passed 2/2 in every phase, no panic, no KDL (serial log: 0 PANIC
lines). checkfs -c /boot before each run: exit 0, 0 blocks not allocated, 0 already set, "1060454 blocks could be
freed" each time (the image's state before the soak; the count stayed the same, so no run leaked blocks). There is no
checkfs after fix2: the VM was rolled back right after it (a gap to close in the next run).

## x86_64 light soak A/B on a BFS scratch, VM 110 full stack, 2026-12-22 (evidence/vm110-bfslite-soak-2026-12-22.txt)
Loaded files proven by md5 (kernel fc554d93 both, bfs 04ef8464 base / 3fb0accc fix, fat 0173508a). fix1, fix2, base1:
all 4 phases ended, stress-ng passed every phase on both disks, checkfs exit 0 on the scratch and /boot (0 not
allocated, 0 already set), no panic. Copies: fix 342/10 bad and 274/24 bad, base1 516/14 bad; every bad copy follows a
"No space left on device" from cp (disk full by the load), none with a silent mismatch. base2 (without the fix) hung
after 8 min: the known vfs-notifier-vnode-free deadlock (I/O notifier thread frees a deleted file and waits for the
journal), not this change; capture in that folder. checkfs /boot exit 0 after the reset.

## Laptop (real hardware) A/B, 2026-12-22 (evidence/laptop-ab-2026-12-22.txt)
Fix files proven loaded by md5 (kernel fc554d93, bfs 3fb0accc, fat 0173508a); stock ea0c935c 8d4446d7 e0d219b7 back
after. On /boot (NVMe BFS). Stock: fatgap round 9 A, the ftruncate grow left 265629625 non-zero bytes (old disk data,
first at 87687168) in the file; round 8 B EINTR; fatwr B 3/3 WRONG (short write reported 1 MiB, size 2 MiB, 1 MiB
not written). Fix: fatgap 10/10 A and B clean, fatwr B 3/3 OK (size follows what was written), fatwr A 5/5 OK (one
reported short append, size matches it), fatow 3/3 OK. revio with the fix: FAT alone and FAT + /boot passed 2/2 each,
0 PANIC lines. checkfs /boot exit 0 before, on the fix and after the restore (0 not allocated, 0 already set;
"1897550 could be freed" the same each time: the laptop's state). No checkfs right after the load (#1511 caveat).
Open before a PR: PR.md, duplicate re-check, #1495 and #1772 merged (or the stack noted).

## SUPERSEDED 2026-12-22: alan-be's fix goes up instead (no PR from this folder)
Same bug as alan-be's bfs-short-growing-write 8eb2fb19bd (private report by Akakor on #1658; the user decided that fix
goes up as a public PR with Reported-by Akakor). Diff comparison: bfs_write_stat FillGapWithZeros hunk identical; both cut
a short growing write back to the end of what was written. Theirs also takes the size back to the old size on an error
while fGapLock is held (readers never see the new size before the abort), which this one left to the abort. This one
also turned a part-written-then-failed file_cache_write() into a partial count (POSIX), outside the reported bug:
offered to alan-be, their call. The reproducers (fatgap, fatwr, fatow) and the evidence here (VM 110 / VM 109 soaks,
laptop A/B) are offered for reuse on their branch.
