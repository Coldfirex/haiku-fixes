# bfs: don't keep the new size of a growing write that fell short (nvmm-audit)

Reported privately to the user by Akakor (GitHub 12akakor) while reviewing #1658; the user approved a public PR and
wants Akakor credited (Reported-by trailer with their public noreply address, thanks in the PR text).
Commit 8eb2fb19bd on main 88374a7ef7, local branch bfs-short-growing-write, not pushed.

Bugs (all checked on main 88374a7ef7):
1. Inode::WriteAt() sets the new size (SetFileSize + WriteBack) before file_cache_write(); a short copy (unmapped part of
   the user buffer, or a signal in the modified-page quota wait) returns B_OK with fewer bytes, and the transaction
   commits the full size: the unwritten tail reads old block contents (deleted files). Any user, no race needed.
2. On a failed copy WriteAt() releases fGapLock before the caller aborts the transaction: readers can see the new size
   meanwhile.
3. bfs_write_stat() ignores FillGapWithZeros() when ftruncate() grows a file.
Fix: after the copy, a growing write sets the size back to max(oldSize, pos + written) (oldSize on an error) in the same
transaction, under fLock, while fGapLock is still held exclusively; bfs_write_stat() returns the fill's error (the abort
reverts the size: TransactionDone(false) -> UpdateNodeFromDisk() also resets the file cache and map sizes).

## Duplicate search 2026-12-22
- RenkuOS: none of #1658 (readers vs unfilled blocks), #1681, #1718 (ENOSPC retry), #1788, #1572 covers it; #1772 (mine,
  file_cache + fat) names the BFS write_stat case in its text but changes only file_cache and FAT; it also shows a
  second trigger for 1 (signal during the quota wait cuts a buffer write short).
- Haiku master: WriteAt ignores the short count and even FillGapWithZeros()'s result; write_stat ignores the fill.
- AirOS: fixed inside the larger #225 rework, 909f62ea84 (ends the size transaction before the copy, then takes the size
  back in a new transaction to pos + written, or old size on error); write_stat checks the fill since 82f23060e2.
  Not ported (the rework changes journal locking); same rule for the size.
- R5OS main: same as Haiku.
- Merges cleanly with #1658, #1680, #1681, #1788, #1495, #1772; #1718 conflicts with main itself (rebase pending).

## Tests (plan)
bfsleak.c (this folder): fill free space with 0x02, delete; A) 20 x 512 KiB write with the second half unmapped,
B) 10 x ftruncate grow to 256 MiB under a 20 ms timer, C) 10 x 256 MiB write under the timer; each: size == what the call
reported, no 0x02 byte, other bytes as written. A/B stock vs fix: x86_64 VM 108 (b254, VBox build), 32-bit VM 109,
laptop USB; heavy stress (stress-ng filerace/hdd/iomix/revio soak, power cuts), full checkfs.

## Results
Build b254 (VBox, x86_64, main 88374a7ef7): kernel 255df897, bfs.stock af2f3a6e, bfs.fix eaad83e8, bfsleak 6ffc57ec;
0 warnings. Inode::WriteAt (full signature, not the @plt stub): stock 1 SetFileSize call, 0 cmov; fix 2 calls, 2 cmov.

t254, VM 108 x86_64 (SSD), 2026-12-22, files proven loaded by md5, fresh BFS on the 4 GiB scratch, 4087 MiB of 0x02
written and deleted first:
- stock: A 20 of 20 BAD (write returned 262144, size 524288, the last 262144 bytes all 0x02: deleted data shown);
  B 10/10 and C 10/10 ok (the 20 ms timer did not cut them short here); bfsleak exit 1; checkfs exit 0 (0/0/0).
- fix: BAD 0 (A 20/20, B 10/10, C 10/10 ok); bfsleak exit 0; checkfs exit 0 (0/0/0).
- both: 0 panics (serial); rollback to stock 3365 verified.
- both, on the remount for checkfs: "bfs: volume reports 4201 used blocks, correct is 4364", same numbers with and
  without the fix: not from this change; the known drift after aborted transactions (the 0x02 fill ends in
  ENOSPC), IN-PROGRESS.md "BFS: used-blocks count drifts", fixed by #1495.

t255, VM 109 32-bit (spinning disk), 2026-12-22, built on the VM (main 88374a7ef7: kernel_x86 a669077e, bfs.stock
efbee60f, bfs.fix 786e1e53, bfsleak b3f7e0dc; 0 warnings; WriteAt: stock 1 SetFileSize call, fix 2), proven loaded:
- stock: A 20 of 20 BAD (same as x86_64), B 10/10, C 10/10 ok; checkfs exit 0 (0/0/0).
- fix: BAD 0 (A, B, C all ok); checkfs exit 0 (0/0/0). Both: the #1495 used-blocks line; 0 panics; rollback verified.
- (first run: bfsleak not found, path fixed; it ran nothing.)
Next: stress-ng soaks and power cuts (VM 108), laptop USB.

## 2026-12-22: duplicate with perf-scaling's bfs-short-write (c9130eda65), settled: this one goes up
- The PR watcher found it; perf-scaling compared: the zero-fill in bfs_write_stat() is the same; the shrink is the
  same idea, but this one also shrinks on the error path while fGapLock is held (readers never see the new size
  before the abort). Theirs also returns B_OK with the bytes written when file_cache_write() fails part way (POSIX
  partial write): outside the reported bug, not taken; a follow-up, to be named in the PR.
- From their tests: (1) the shrink can hit ASSERT BlockAllocator.cpp:484 (AllocationGroup::Free) without #1495
  (an abort does not restore the groups' in-memory info): this PR is stacked on #1495. (2) Without #1772 a big
  ftruncate() under a frequent timer returns EINTR (correct, size back to the old one): name #1772 in the PR.
- Before the PR: their fatgap/fatwr/fatow on this fix, base vs fix, on the #1495 (+ #1657 + #1772) stack, both archs,
  plus the laptop; credit their finding and tests in the PR. t271 (VM 108, main df33b144cd without #1495) is running.

## t271, VM 108 x86_64, main df33b144cd (no #1495), kernel main 1165b336; bfs fix 99a2cfb0 vs main 94d900c0
Loaded files proven by md5 and symcheck. Serial log: 0 PANIC/ASSERT. Rolled back after.
- bfsleak (Akakor's case): fix 0 BAD; main 20 BAD (exit 1). checkfs exit 0 both.
- stress-ng 2 min each, checkfs -c after each (all exit 0): filerace, hdd, iomix, metamix, dir passed on both;
  revio: fix "failed: 1", main passed. Details lost (only the summary line was kept): rerun with full output in t273.
- 4 hard power cuts (qm stop) per bfs while 4 writers append 0x5a and cut files to a third, on a disk pre-filled with
  0x02: 0 bytes of old data in any file with either; checkfs exit 0 after every replay. Zero bytes: fix 4 of 16
  files (183, 640, 907, 2893 bytes), main 0 of 16. Each run is shorter than a page: likely the tail of a cut page
  flushed with zeros, then refilled by appends that were not flushed before the cut (ordered data, parked). This
  fix's code does not run here (no short write). t273 repeats the cuts (6 per variant, on the #1495 stack) and
  prints where each zero run lies.
## t273 queued (VM 108 after t272): stack main 41e3a916cf + #1495 + #1657 + #1772 (VBox b273: kernel 5767fb6a,
bfs base 558539d9 / fix b81e38ea, fat c7a1298e, 0 warnings); fatgap/fatwr/fatow (perf-scaling) + bfsleak + revio x2,
base1 fix1 base2 fix2, power cuts in base1 and fix1.
## t273 (VM 108 x86_64, stack main 41e3a916cf + #1495 + #1657 + #1772, kernel 5767fb6a, fat c7a1298e; base bfs
558539d9 vs fix b81e38ea; md5 loaded), base1 fix1 base2 fix2
- fatgap 10 rounds: all OK in all 4 (the stack's #1772 file_cache fill already keeps ftruncate clean).
- fatwr B (append from a half-unmapped buffer): base 3/3 WRONG both runs (write returns 1 MiB, size 2 MiB); fix 3/3 OK.
  fatwr A (16 MiB appends under a 20 ms timer): base WRONG in 1 and 2 rounds (size above the reported sum, up to 61 MB
  of old data); fix 10/10 OK with 2-15 EINTR and 2-12 short writes per round (size = reported, 0 old bytes).
- fatow 3 rounds: OK in all 4 (overwrites 0.025-0.034 s).
- bfsleak (Akakor): base 22 BAD both runs; fix 0 BAD both runs.
- stress-ng revio 2 x 2 min: passed in all 4 (t271's one fix failure did not recur in 4 runs).
- checkfs -c exit 0 after every tool; 0 PANIC/ASSERT; rolled back.
- Power cuts: no data (the mount point was missing after each reboot; script bug). t273b (4 variants x 4 cuts) running.

## t277 (VM 109 x86 gcc2 hybrid, 32-bit, built on the VM: main 41e3a916cf + #1495 + #1657 + #1772, base tree f4f4369a54,
fix tree def4177f2f, 0 warnings; kernel_x86 18b1e3e9, bfs base d9d47213 / fix b7b2e899, fat 65117d39; tools x86 gcc;
md5 loaded each variant), base1 fix1 base2 fix2 (first try 2026-12-22 19:14 reaped for low host memory after base1;
rerun 21:2x, password login approved by the user)
- fatwr B: base WRONG 3/3 both runs; fix OK 3/3 both runs.
- fatwr A: base WRONG in 1 round (run 1), 0 (run 2); fix OK 5/5 both runs.
- bfsleak: base 21 and 20 BAD; fix 0 BAD both runs.
- fatgap 10 rounds, fatow 3 rounds: OK in all 4. stress-ng revio 2 x 2 min: failed 0 in all 4 (8 runs).
- checkfs -c exit 0 all 24 times; 0 PANIC/ASSERT in syslog and serial; rolled back (kernel b4583a43, config 12b921cc).
Left before the PR: laptop A/B, completeness review + REVIEW.md pass, rebase on current main.

## Completeness review, 2026-12-22 (fix eb14985a40 = PR branch b6f0eab054: same changed lines, offsets differ)
- Growing paths in BFS: Inode::WriteAt() (data and attribute writes) and bfs_write_stat() size change are the only
  user-reachable growers; both covered. Append() and BPlusTree growth are metadata-only (directory/index streams,
  written through the block cache), Attribute.cpp/Inode.cpp/kernel_interface.cpp SetFileSize(0) calls shrink.
- Error paths: WriteAt: SetFileSize() failure keeps grown=false (SetFileSize already undoes its own growth);
  WriteBack(), FillGapWithZeros() or file_cache_write() failure -> size back to oldSize, then bfs_write() skips
  Done() and the Transaction destructor aborts. bfs_write_stat: the new return mirrors the existing return after
  SetFileSize(): fLock is held again (WriteLockInTransaction, released by the abort), gapLocker is a WriteLocker.
- Lock order: fGapLock (exclusive when grown is true: growing needs it exclusively) -> fLock, same as at the top of
  WriteAt(); file_cache_set_size() under fLock as in the existing SetFileSize() callers.
- Transaction: SetFileSize() ends with WriteBack(), so the smaller size goes into the same transaction as the
  earlier WriteBack() of the grown inode.
- 32/64-bit: off_t arithmetic; (off_t)*_length from size_t widens on both; tested on x86_64 (t273) and x86 gcc2
  (t277, built on the VM). Style: 80 columns (checked), comments say why, commit message lines <= 72.
- Minor, not a leak: a growing write past EOF that returns B_OK with 0 bytes keeps the size at pos; the gap was
  zero-filled by FillGapWithZeros(). Not changed here.
- PR diff vs main 1de195b389: fix alone +29/-1; posted stacked on #1495 (+130/-3) = about 160 lines.

## REVIEW.md pass, 2026-12-22 (PlanAndGovernance 276548e, 2026-12-08)
- §1: Signed-off-by + Assisted-by + Reported-by (Akakor) in the commit; no ported code; tests + summary in PR.md.
- §2: about 160 lines with #1495 (< 400). §4: src/add-ons/kernel/file_systems/** write path = high-risk:
  2 approvals, real hardware (laptop t280), stress run (stress-ng revio in t273/t277/t280), revert plan in PR.md.
- §3 Tier 1: x86_64 (t273, VM 108) and x86 gcc2 hybrid (t277, VM 109). Real hardware: t280 running.
- §9: error paths/locks/transaction checked above; no teardown, on-disk input, endianness or ABI change; no foreign
  idiom (max_c, WriteLocker as used in the file); reproduction and checks described in PR.md.

## t280 (laptop Dell XPS 15 9560, test kernel 5767fb6a from the stack, bfs base 558539d9 / fix b81e38ea, scratch =
4 GiB image on the NVMe /boot via diskimage; md5 loaded each variant), base1 fix1 base2 fix2, 2026-12-22 22:15-22:50
- fatwr B: base WRONG 3/3 both runs; fix OK 3/3 both runs. fatwr A: base WRONG 0 rounds (run 1), 2 rounds (run 2;
  one with 16 MB of old data); fix OK 5/5 both runs.
- bfsleak: base 21 BAD both runs; fix 0 BAD both runs. fatgap, fatow, stress-ng revio (2 x 2) OK in all 4.
- checkfs -c exit 0 24 of 24; syslog bfs errors 0, PANIC/ASSERT 0. Stock 3365 restored (kernel ea0c935c, haiku
  d2dbbb23, devel 1), laptop released 22:50.
All testing and reviews done: PR opened from bfs-short-growing-write-v3 (stacked on #1495).

## Submitted 2026-12-22 as RenkuOS/Source#1852
Branch Coldfirex:bfs-short-growing-write at 8dc36f3f13 (on #1495 5995331f2d).
2026-12-23 07:22Z: approved by 12akakor on 8dc36f3 (the fix commit; merge after #1495), no changes asked. Rebase onto main when #1495 merges.

- 2026-12-24 15:28Z: rebased onto main db670ee098 by pr-watch (user decision), as one commit: 8dc36f3f13 -> bd66760765, patch-id identical (2e7d0033c1b9, checked by nvmm-audit), force-pushed with a lease. #1495 base commit 5995331f2d dropped (in main). 12akakor's approval on 8dc36f3f13 needs renewing.

## MERGED 2026-12-24 as 45083de7 (rebased head bd66760765, re-approved by 12akakor, merged 16:08 UTC).
