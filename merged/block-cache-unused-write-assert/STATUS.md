# block_cache: ASSERT block->CanBeWritten() when an unused dirty block is reused (32-bit, FAT)

Status (2026-12-18): seen once, not analysed to the end, not fixed.

## Seen
VM 109 x86_gcc2 (spinning disk), control build of the FAT soak of vfs-notifier-vnode-free: main 1bc93cc89c +
#1615 + #1657 (kernel_x86 defa9e75, fat d6c6fd38; the notifier fix is NOT in it; #1592 block-cache-failed-read
is NOT in it). At the very start of the soak (stress-ng making its temp dir on the 4 GiB FAT scratch disk):
PANIC: ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten()
stress-ng mkdir -> dir_create -> dosfs_walk -> msdosfs_lookup_ino -> bread -> getblkx ->
block_cache_get_writable -> get_cached_block -> NewBlock -> _GetUnusedBlock -> BlockWriter::WriteBlock ->
BlockWriter::Add -> ASSERT. evidence/panic-109-x86_gcc2-2026-12-18.txt

## What it means
_GetUnusedBlock() writes a dirty block it takes from the unused list ("can only happen if no transactions are
used", as with FAT) if it is not busy_writing and not discard. CanBeWritten() also wants !busy_reading and, without
transactions, !is_writing. So an unused, dirty block was busy_reading or is_writing. is_writing is set in
get_writable_cached_block() and cleared when the last reference goes (put_cached_block slow path); the lock-free
put/get paths (put_cached_block under the read lock, block_cache_get_etc) look consistent on reading. Not found yet.
Candidates to check: a block whose read failed (busy_reading left set: #1592 fixes such a case), and the
"cleared" path of get_writable_cached_block() (busy_reading set and the lock dropped while zeroing).

## Duplicate check (2026-12-18)
RenkuOS PRs "CanBeWritten": none. hf: not seen before. Upstream Haiku master block_cache.cpp: no newer commit
than the ones RenkuOS has (38f6c0f8d1).

## Next
Try to reproduce (32-bit FAT, the soak's first phase) with and without #1592; KDL: the block (cached_block
fields) before the reset.

## Seen again, 2026-12-18 15:34 (light FAT soak, 32-bit control, kernel_x86 633f49a4)
After 1 min: PANIC: vm_page_fault: unhandled page fault in kernel space at 0x8 in
block_cache::_GetUnusedBlock() (cp: dosfs_write -> deextend -> extendfile -> chainalloc -> bread -> getblkx
-> block_cache_get_writable -> get_cached_block -> NewBlock -> _GetUnusedBlock). Same function: list corruption.

## Cause (found 2026-12-18)
_GetUnusedBlock() and RemoveUnusedBlocks() call BlockWriter::WriteBlock() for a dirty block while they walk
the unused list (only without transactions, as FAT). WriteBlock() -> Write(NULL, canUnlock = true) drops the
cache write lock during the I/O. Meanwhile the block is still on the unused list (unused = true) and in the
hash: block_cache_get_etc() (fast path, read lock) or get_cached_block() takes it off the list and uses it,
and the list iterator's cached fNext can be removed or freed. Afterwards _GetUnusedBlock() calls
iterator.Remove() on it again (list corruption: the fault at 0x8) and hands it out as a new block although
someone uses it (the CanBeWritten() assert, is_writing set); RemoveUnusedBlocks() even frees it. Also,
_GetUnusedBlock() reused blocks that were busy_writing (the block writer thread writes unused dirty blocks
with the lock dropped, too). NewBlock() calls _GetUnusedBlock() whenever any low resource state is set, so
memory pressure makes it common. Upstream Haiku master has the same code.

## Fix (branch block-cache-unused-write, 8c5078a0f9 on main 76688df9fd; not tested yet)
New block_cache::_WriteUnusedBlock(): take the block off the unused list, hold a reference while it is
written, then put_cached_block() (back on the unused list unless someone uses it now); the callers start over
on the list (Rewind) and write each dirty block at most once per call (failed writes stay dirty). Both
callers skip busy_reading/busy_writing blocks. Test: VM 109, the light FAT soak with it (nf109bc), queued.

## Fix v1 (8c5078a0f9) failed, 2026-12-18 15:55-16:01 (VM 109, x86_gcc2, light FAT soak)
No block cache assert any more, but after 1 min each: control+v1 "PANIC: extendfile: pcbmap"; notifier
fix+v1 "ASSERT FAILED (fat/support.cpp:833): resultCluster in range" in get_nth_fat_entry, with BFS /boot
errors just before ("Could not find value in index last_modified", "inode at 72129886927716615 requested").
I.e. stale/garbage FAT and boot-volume blocks. Why: v1 still wrote dirty blocks (dropping the lock) inside
NewBlock() (in _GetUnusedBlock(), and RemoveUnusedBlocks() via Allocate()), and wrote more of them than
stock. NewBlock()'s callers (get_cached_block(), BlockPrefetcher::Allocate()) look the number up before and
hash.Insert() after it: with the lock dropped another thread can insert the same block number, so the
cache has two blocks for one disk block. Stock code has the same window (one write).

## Fix v2 (branch block-cache-unused-write, 8e8bcce8cd)
_GetUnusedBlock() takes only clean, not busy blocks and never drops the lock. RemoveUnusedBlocks() gets
writeDirty: only the low memory handler and the block writer thread (which hold nothing across the call)
write dirty unused blocks (ref held, put back, list restarted); Allocate() (NewBlock(),
get_writable_cached_block()) skips them. Test: VM 109 light FAT soak (nf109bc2), running.

## v2 with the three FAT fixes, 2026-12-18 17:26 / 17:31 (VM 109, x86_gcc2, light FAT soak)
No block cache assert, no hang. Both builds (v2 + fat-fsync-buf-no-wait + fat-fill-gap-truncated +
fat-fsync-no-nested-read; and the same + notifier fix) panicked after 1 min in FAT with bad FAT entries:
control: "msdosfs_integrity_error" from usemap_free() <- freeclusterchain() <- detrunc() <- dosfs_remove_vnode()
(vnode undertaker; a cluster freed twice), fix: "ASSERT FAILED (fat/support.cpp:833): resultCluster in range"
in get_nth_fat_entry() <- dosfs_get_file_map() (page writer). No "block allocation failed" in either log.
Unknown yet whether this is a FAT race that the block cache crashes hid before, or v2. Next: VM 108 (x86_64,
stock block cache does not crash there quickly), the three FAT fixes without and with v2 (nf108g).
The "Could not find value in index last_modified" BFS messages on /boot also appear with the stock block cache
(nf108l control, vfd64d, mdpw2): not from v2.

## A/B on x86_64, 2026-12-18 17:42 / 18:07 (VM 108, SSD, light FAT soak, nf108g)
Three FAT fixes with the stock block cache (kernel 7e247ba5) and with v2 (kernel 8509e86a), same bfs/fat:
both panicked after 1 min with the same FAT integrity error (usemap_free() <- freeclusterchain() <- detrunc()
<- dosfs_remove_vnode(), a cluster freed twice; from unlink and from the vnode undertaker). So the FAT
corruption is not from v2. Next: which FAT change, if any (nf108h: gap fix alone vs gap + fsync fix).

## Seen on x86_64 too, 2026-12-18 20:35 (VM 108, SSD, light FAT soak, nf108i)
Stock block cache + FAT gap + fsync fixes (kernel 06457da2, fat f8054432): after 1 min
"PANIC: ASSERT FAILED (slab/Slab.cpp:1351): *(uint32*)object == 0xdeadbeef" in object_cache_alloc() <-
block_cache::NewBlock() <- block_cache_prefetch() <- getblkx() <- dosfs_mkdir(): a freed cached_block was written
after it was freed (RemoveUnusedBlocks() freeing a block someone took while the lock was dropped). So the race
is not 32-bit only. (The gap-only build before it, 18:20, deadlocked in fsync within minutes, see
fat-fsync-nested-read-deadlock, and never got this far.)

## 1-minute reproduction on stock 32-bit, 2026-12-19 (VM 109, kernel_x86 5106ec28, stock 2732)
Load: stress-ng --revio 2 on a fresh 4 GiB FAT32 scratch disk and --revio 2 on /boot at the same time
(fat-revio-enospc/undertaker-remote.sh, phase fat-and-boot). Stock panicked within 1 minute:
PANIC: ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten(), stress-ng open(O_CREAT) -> file_create ->
dosfs_walk -> msdosfs_lookup_ino -> bread -> getblkx -> block_cache_get_writable -> get_cached_block -> NewBlock ->
_GetUnusedBlock -> BlockWriter::WriteBlock -> Add. Same stack as the first sighting. An earlier run of the same load
on stock without a serial port looked like a hang (1 MiB of "vnode ... is busy!", one CPU in the debugger's input
loop), most likely the same panic. evidence/stock-revio-fat-boot-109-x86-2026-12-19.txt
With fix v2 in the FAT stack (nfp-fix: FAT fixes + #1686 + #1592 + vfs-notifier-vnode-free + #1593; kernel 2249a8dd,
bfs 7129d0b1, fat 5acb7dcb, proven loaded) the same load ran 2 x 2 phases x 10 min with no panic and no hang;
checkfs -c /boot exit 0 before each run (evidence in vfs-notifier-vnode-free/evidence/
revio-fat-boot-nfp-fix-109-x86-2026-12-19.txt). Next: the same A/B with v2 alone on stock (no other changes), both
archs, to prove v2 by itself.

## v2 alone on main, A/B, 2026-12-19 22:08-23:00 (VM 109, x86_gcc2, serial log)
main 5e6e94a9e7 (base: kernel_x86 c8f6effe) vs main + v2 rebased as e62268dac9 (fix: kernel_x86 e6749c52); bfs
03eb478a and fat 293a99fb from main in both, proven loaded (md5); source checked (_WriteUnusedBlock 0 / 3 lines).
Load: revio 2 on the FAT scratch disk, then revio 2 on FAT + revio 2 on /boot (10 min each).
- base: PANIC after 1 min, ASSERT block->CanBeWritten() (block_cache.cpp:1164), stress-ng in the FAT path as before.
- fix, 2 runs: no block cache panic; both stopped after 11 and 12 min in the page writer journal circle that #1593
  (submitted/page-writer-unwritable-rest) fixes. The circle: stress-ng holds the bfs journal in WaitIfOverQuota (ftruncate
  -> bfs_write_stat -> FillGapWithZeros -> cache_io), the vnode undertaker waits for the journal in bfs_remove_vnode, and
  a page writer loops in get_vnode on the busy node ("is busy!" flood). main has no #1593; the same load with #1593 (and
  the other fixes) ran 2 x 20 min clean earlier today.
- checkfs -c /boot exit 0 (0/0) before every run and after each reset.
So v2 alone removes the panic; with v2 the load gets far enough to hit the known #1593 deadlock. evidence/
ab-main-v2-revio-fat-boot-109-x86-2026-12-19.txt. Still to do before a PR: the same A/B on x86_64 (VM 108), v2 +
#1593 on main (both archs), REVIEW.md, PR.md.

## v2 alone on main, A/B on x86_64, 2026-12-19 23:52 - 2026-12-20 01:55 (VM 108, SSD, serial log)
Same branches as the 32-bit A/B: base kernel_x86_64 08ce30ba, fix 7f1e98dc (source _WriteUnusedBlock 0 / 3, md5s
differ); bfs 83642875 and fat 5276b2ba from main in both, proven loaded. Same load.
- base, 1 run: no panic; stopped after 14 min in the #1593 journal circle (vnode undertaker in bfs_remove_vnode ->
  Transaction::Start, a page writer looping in get_vnode, "is busy!" flood).
- fix1: the same #1593 circle after 15 min.
- fix2: no panic; stuck in fat-alone after about 10 min, the #1615 FAT sync deadlock by its shape: the FAT page writer waits for the FAT lock (pm_fatlock read
  in get_nth_fat_entry <- dosfs_get_file_map <- FileMap::_Cache <- do_iterative_fd_io) and "sync" waits for a mutex.
  The capture did not show who held the lock (my KDL script cut the mutex address to 32 bits and had no rwlock dump;
  fixed for later runs). Not linked to v2 yet; FAT lock holders are dosfs_sync, detrunc (wstat, remove_vnode) and
  rename; dosfs_sync holding it while syncing file data is #1615 (submitted/fat-sync-deadlock). The next runs
  include #1615.
- checkfs -c /boot exit 0 (0/0) before every run and after every reset.
So on x86_64 this load hits the #1593 circle before the block cache race shows (on 32-bit the race came in 1 min).
The x86_64 A/B neither proves nor disproves v2; v2 caused no panic in 2 runs. evidence/
ab-main-v2-revio-fat-boot-108-x86_64-2026-12-20.txt. Next: base = main + #1593 vs fix = main + #1593 + v2, both
archs (queued), so the circle cannot hide the result.

## v3 = v2 with two comment/style fixes, 2026-12-20 (7f6c9a89e1 on main 5e6e94a9e7; patch in this folder)
Completeness review of v2 found no code change needed, only:
- The comment "(blocks whose write failed stay dirty: write each one once)" was wrong: writesLeft caps the writes
  of one call at the number of unused blocks when it started, so a block whose write keeps failing can be written
  again after the Rewind. Comment now says what the code does.
- put_cached_block()'s definition (touched to move the default argument to the new forward declaration) wrapped
  to 80 columns. Same object code apart from line numbers.
The queued A/B runs (bc93x VM 109, bc93y VM 108) use v3: base = main + #1593 + #1615, fix = base + v3 (diff
between them: block_cache.cpp only).

## Completeness review (v3), 2026-12-20
- Siblings: every caller of RemoveUnusedBlocks() checked. writeDirty = true only in _LowMemoryHandler() (own
  WriteLocker, nothing else held) and block_notifier_and_writer() (after writer.Write(), nothing held across the
  call); both already wrote dirty unused blocks in stock. Allocate() (from NewBlock() and
  get_writable_cached_block()) passes false. _GetUnusedBlock() is only called from NewBlock(). So v3 only removes
  lock-dropping sites, it adds none.
- Locks: BlockWriter::Write(canUnlock = true) drops and retakes the cache write lock; the block is off the unused
  list and holds a reference meanwhile, so the lock-free paths (block_cache_get_etc(), the read-lock fast path of
  put_cached_block()) cannot put it back or reuse it; RemoveUnusedBlocks() skips busy_writing blocks. After the
  write put_cached_block(NULL locker) runs under the write lock: ref_count 0 -> back on the unused list (or freed if
  discard was set meanwhile), as for any other put.
- Iterators: every write is followed by Rewind(); the cached next pointer is never used after the lock was dropped.
  Cost: a Rewind re-walks skipped busy blocks; bounded by writesLeft (unused count at the start). Noted in Known
  limits for the PR.
- Error paths: a failed write leaves the block dirty; it goes back on the list and is retried at most writesLeft
  times in that call, next time otherwise (stock retried forever from the block writer as well).
- Behaviour change: _GetUnusedBlock() no longer hands out dirty unused blocks. If object_cache_alloc() fails and
  every unused block is dirty or busy, NewBlock() returns NULL (stock did the same when the list was empty); FAT's
  getblkx() turns that into EIO. Before, it wrote the block with the lock dropped (the bug). Known limit.
- 32/64-bit: no new integer widths (int32 writesLeft from uint32 unused_block_count, as count already is).
- Style: 80 columns on every added line (tabs = 4), Haiku style, comments accurate (fixed above).

## REVIEW.md pass (v3), 2026-12-20
- §1: Signed-off-by and Assisted-by in the commit; no ported code (§1.3 n/a); summary and tests in PR.md.
- §2: 1 file, +65/-13: normal review.
- §3/§4: src/system/kernel/** = high-risk path: 2 approvals, real hardware + stress run + revert plan. Real
  hardware still TODO (laptop, FAT on the USB disk, with booking). Stress: revio FAT+/boot A/Bs on both archs
  (above, and the queued v2+#1593+#1615 runs). Revert plan: single commit, git revert, no on-disk or ABI change.
- §3 Tier 1: built and run on x86_gcc2 (VM 109) and x86_64 (VM 108).
- §9: 1 error paths (above), 2 lock held across BlockWriter I/O only where stock already dropped it, 4 lifetimes
  (reference held across the write, discard handled in put), 6 widths ok, 8 no ABI change, 10 reproduction
  (1 min on stock 32-bit) and A/B in PR.md.
Duplicate check 2026-12-20 02:10: RenkuOS PRs (block_cache, CanBeWritten, _GetUnusedBlock, RemoveUnusedBlocks,
"unused block"): only #1592 (mine, failed reads) and #980 (tests). RenkuOS main block_cache.cpp: last change
2dbf9a3b21 (cache grows with device), not this. Haiku master: e59d7b8efa and d15e207af7 (2026-12-18, the #1592
changes, "discovered via RenkuOS"); nothing on unused-block writes. 04:59 re-read: _GetUnusedBlock() still
writes dirty unused blocks with the lock dropped in Haiku master 11de735b61, air/OS master 1e61734c7a and R5OS 9e54dccd99 (both
kernel trees, haiku/ and distro/kernel/)
Repeat the RenkuOS PR search right before the PR.

## v3 A/B on main + #1593 + #1615, 32-bit, 2026-12-20 02:00-03:06 (VM 109, x86_gcc2, serial log, bc93x)
base = main 5e6e94a9e7 + #1593 + #1615 (kernel_x86 207e05ea), fix = base + v3 (kernel_x86 57064298); the only
difference is block_cache.cpp (source: _WriteUnusedBlock 0 / 3, fUnwritablePages 5 in both; kernel md5s differ;
nm shows no _WriteUnusedBlock symbol in either because it is inlined). bfs 03eb478a and fat d6c6fd38 the same
in both, all proven loaded. Load as before (revio 2 FAT 10 min, then revio 2 FAT + revio 2 /boot 10 min).
- base1: PANIC after 1 min, ASSERT FAILED (block_cache.cpp:1164): block->CanBeWritten(), stress-ng in the FAT path.
- fix1: both phases ran to the end (20 min), no panic, no hang. FAT revio: ftruncate EINTR at the end of phase 1;
  phase 2 ENOSPC + EINTR on FAT (the open fat-revio-enospc question); /boot revio passed 2/2.
- fix2: both phases to the end (18 min), no panic, no hang. FAT phase 1 passed 2/2; phase 2 FAT ENOSPC 2/2, /boot
  passed 2/2.
- checkfs -c /boot exit 0, 0 not allocated, 0 already set, before every run and after the base reset (the check
  before fix2 covers fix1; none after fix2, the snapshot rollback followed). Full output in the evidence.
VM rolled back to stock 2732 (kernel md5 checked), snapshot deleted. evidence/
ab-main1593-1615-v3-revio-fat-boot-109-x86-2026-12-20.txt. With #1593 and #1615 in both, nothing else hides the
result on 32-bit: base 1/1 panic in 1 min, fix 0/2 in 38 min. x86_64 run (bc93y, VM 108) started 03:07.

## v3 A/B on main + #1593 + #1615, x86_64, 2026-12-20 03:05-04:57 (VM 108, SSD, serial log, bc93y)
Same branches as bc93x: base kernel_x86_64 9da309bd, fix c74620eb (source _WriteUnusedBlock 0 / 3, fUnwritablePages
5 / 5, md5s differ); bfs 83642875 and fat d9ca9897 the same in both, proven loaded. Same load.
- base1, base2: both phases to the end (19-20 min each), no panic, no hang.
- fix1, fix2: both phases to the end (20 and 22 min), no panic, no hang.
- All four: FAT revio failed only with the known ftruncate EINTR at stress-ng's timeout (no ENOSPC on x86_64);
  /boot revio passed 2/2 every time.
- checkfs -c /boot exit 0, 0 not allocated, 0 already set, before every run. Full output in the evidence.
VM rolled back to stock 2732 (kernel md5 checked), snapshot deleted. evidence/
ab-main1593-1615-v3-revio-fat-boot-108-x86_64-2026-12-20.txt.
So on x86_64 this load does not reproduce the race (0/2 on base; the earlier x86_64 sighting, the slab
0xdeadbeef panic of 2026-12-18, came from the light FAT soak), and v3 shows no regression there (0/2).
Overall: 32-bit base 1/1 panic in 1 min, fix 0/2; x86_64 base 0/2, fix 0/2; all checkfs clean.
Before a PR: real hardware (laptop, FAT on the USB disk, with booking), R5OS/air/OS re-read, PR.md.

## PR.md drafted, 2026-12-20 (DRAFT, not posted)
Open before the PR: x86_64 light FAT soak A/B (bc93z, queued on VM 108 after bfs-reset and alan-be t194; the
light soak gave the x86_64 slab panic on 2026-12-18), real hardware (laptop, FAT32 on the USB disk: the laptop is
frozen in alan-be's t175 and waits for the user), RenkuOS PR search again just before posting.

## Light FAT soak A/B on x86_64, 2026-12-20 06:17-08:31 (VM 108, bc93z)
Same branches as bc93y (base kernel_x86_64 5c3a1948, fix 8ea06f52; bfs 83642875, fat d9ca9897 in both, proven
loaded). Load: fatlite-remote.sh (filerace, hdd, meta, mmapmix, 300 s each, FAT scratch disk + /boot).
- base1: PANIC after 1 min: FAT integrity error, cluster freed twice (usemap_free <- freeclusterchain <- detrunc <-
  dosfs_remove_vnode, in the vnode undertaker), same as fat-cluster-double-free (12-18, then with and without v2).
- fix1, fix2: no panic; both hung in the filerace phase (45 min limit): the FAT page writer and sync wait for a
  "fat vnode" rw_lock with 1 active reader and a writer queued (rwlock dump: waiting 514/w 485/r 51/r 552/r).
  That is fat-fsync-nested-read-deadlock (fsync holds the node read lock and read-locks it again in dosfs_io()
  behind a waiting dosfs_wstat() writer); its fix is written but was not in this stack.
- checkfs -c /boot exit 0, 0 not allocated, 0 already set, before every run and after every reset.
So the light soak on this stack is blocked by two FAT bugs before it can show anything about v3 (double free 1/1 on
base, 0/2 with v3 but both v3 runs ended in the fsync deadlock). Next: the same A/B with the fsync fix in both
(bfz, queued on VM 108 after bfs-reset); it also tests that fix. evidence/
ab-main1593-1615-v3-fatlite-108-x86_64-2026-12-20.txt

## Light-soak A/B with the FAT fsync fix, 2026-12-20 (VM 108 x86_64, bfz; stopped early)
Base kernel cf998175 (main + #1593 + #1615 + fsync fix), fix kernel 3e31ec0c (+ v3); bfs 83642875, fat 995947c6.
base1: FAT double-free panic after 3 min; fix1: the same panic after 6 min (usemap_free <- freeclusterchain).
checkfs -c /boot exit 0 before both. The run was stopped after fix1: during its post-reset step a newly cloned VM
briefly took VM 108's address, so that step ran on the wrong VM (it only failed to find its files). VM 108
rolled back and checked. No fsync hang in either run, but each ran only a few minutes.
Evidence: evidence/ab-bfz-108-x86_64-2026-12-20-partial.txt.

## Real hardware, 2026-12-20 (Dell laptop x86_64, NVMe /boot + USB 2 TB disk with an 8 GiB FAT32 partition)
Fix kernel 96013445 (same tree as bfz fix, built separately), bfs 83642875, fat 995947c6, packed into the stock
3092 package and proven loaded (md5). revio FAT alone 10 min + FAT and /boot 10 min: ended normally, /boot passed
2/2, FAT 1 of 2 failed with EINTR in ftruncate (as on the VMs). Light FAT soak: FAT double-free panic in the
vnode undertaker after about 2 min (KDL photo, transcribed in the evidence). Same panic as on the base kernels.
Evidence: evidence/laptop-v3-fsync-2026-12-20.txt.
Conclusion: the light soak cannot judge v3 until the double-free fix (fat-cluster-double-free, 66a8e8173c) is
in both kernels. Next: rerun light-soak A/B on VM 108 and the laptop with that fix stacked (plus sysinfo -mem
samples), and the VM reset loops now find the VM by its MAC.

## j231 (nvmm-audit joint 32-bit run, VM 109, 2026-12-21): clean with v3 (7f6c9a89e1) in the stack
6 unplug rounds + 6 x 300 s soak, 0 PANIC/ASSERT, 676 copies 0 bad. Evidence: usb-disk-removed-request/evidence/j231-*.

## j232 + t233 (nvmm-audit joint tree, 2026-12-21): clean, incl. real hardware
j232 VM 108 emulated USB clean. t233 laptop x86_64, j231 tree (this change included): USB disk pulled by hand 3x during
cp -r: volume unmounted itself, copy stopped, sync done, 0 panics; checkfs exit 0 after each re-plug. Evidence:
usb-disk-removed-request/evidence/t233-* and j232-*.

## Light-soak A/B with both FAT fixes stacked, VM 110 x86_64 (2026-12-21)
Base = main f9b0094700 + #1593 + #1657 + #1615 + FAT fsync nested-read fix + FAT double-free fix (kernel 1a1f2813),
fix = + block cache v3 (kernel be81d387); bfs d2f3b2a6 and fat 4ba5c08e the same in both. fatlite soak
(filerace, hdd, meta, mmapmix; FAT 4 GiB scratch + /boot), 2 runs each, fix first. Loaded md5s checked.
- fix1: ended after 40 min, 336 copies 0 bad, 0 panics, 0 "is busy". checkfs /boot exit 0.
- fix2: ended after 40 min, 378 copies 0 bad, 0 panics, 0 "is busy". checkfs /boot exit 0.
- base1: ended after 39 min, 390 copies 0 bad, 0 panics. checkfs /boot exit 0.
- base2: still running at the 45-min limit (runs take 39-40 min; filerace alone takes about 25). KDL capture: two
  stress-ng threads running, page writers and vnode undertaker idle, no thread blocked in the file system,
  0 PANIC and 0 "is busy" in the serial log. Read as slow, not hung. checkfs /boot exit 0 after the reset.
- In every run (both kernels) stress-ng hdd on the FAT scratch failed with "write failed, I/O error"; /boot hdd
  passed. Same in base and fix, so not this change: see TODO (FAT hdd write I/O error).
Result: with the FAT double free gone, no block cache panic on x86_64 in either kernel; the fix adds no regression.
32-bit (where the panic shows) is covered by j231 (clean, with v3) and the earlier VM 109 runs.

## Current main, 2026-12-23 (evidence/currentmain-109-laptop-2026-12-23.txt)
v3 cherry-picked clean onto main 1de195b389 (bc3-fix 9a1c2ec0f1).
- 32-bit A/B, VM 109 x86_gcc2, revio FAT alone + FAT and /boot (ut1-remote.sh), 2 runs each:
  base (main, kernel_x86 16b3759a): PANIC within 1 min in BOTH runs, ASSERT FAILED (block_cache.cpp:1164)
  block->CanBeWritten() from stress-ng. fix (9d5a1ba6): both runs to the end (18/19 min), no panic; checkfs -c /boot
  exit 0 before every run and after each base reset. revio on FAT fails with ftruncate EINTR / ENOSPC in both
  fix runs: known, separate (fat-zero-fill-old-data / #1772 notes).
- Laptop x86_64 (real hardware), fix only (kernel 2621e84e), bfslite on a USB BFS partition (seen as 2 GiB) + NVMe /boot:
  run 1 clean (20 min, all stressors passed, 0 panics, checkfs exit 0 on both; 20 bad copies = 20 "No space left").
  (The scripted start of run 1 was lost; the poll read the missing log as a hang; run 1 was started by hand, script
  fixed: start checked, missing log no longer a hang.) Run 2 HUNG at about 05:23: ping answers, TCP 22 does not.
  Laptop hangs with this signature happened before (laptop-hangs-can-be-nvme); not yet known whether v3 is involved.
  Waiting for the user (KDL photos, reboot). Next: same load on stock and on v3 on the laptop.

## VM 110 x86_64, main + v3, 2026-12-23 (evidence/currentmain-110-and-laptop-hang-2026-12-23.txt)
bfslite (the load that hung the laptop), 3 runs (first boot attempt stalled on stock, retried):
- run 1: to the end (21 min), checkfs exit 0 both, 582 copies 3 bad (No space), BUT 178688 "vnode 8:... is busy!" lines.
- run 2: PANIC ASSERT (bfs/BlockAllocator.cpp:484) !fLargestValid || ... in AllocationGroup::Free <- Inode::Free <-
  bfs_remove_vnode <- free_vnode <- vnode_undertaker. BFS allocator state, not the block cache (#1495 area).
- run 3: HANG = the vfs-notifier-vnode-free circle (#1875, not in main): scsi notifier 2 in iterative_io_finished_hook ->
  put_vnode -> bfs_remove_vnode -> Journal::Lock; undertaker on the same mutex; holder stress-ng 530.
Laptop: the 05:23 hang's syslog stops at 05:19:45 in a flood of "vnode 3:... is busy!" (/boot; 222729 lines that boot);
last other error: usb xhci transfer Stall on slot 5 endpoint 3 at 05:18:17. Earlier laptop runs of the same load on
#1495+#1657+#1772+v3+#1875 had 389 such lines; VM runs on that stack 0-2. So the flood, the panic and the hang look
like main without #1495/#1657/#1875, not v3. To prove it: the same load on main without v3 (vbbc3b build, VM 110).

## VM 110 x86_64, main WITHOUT v3, the same load, 2026-12-23 (evidence/currentmain-110-base-2026-12-23.txt)
Only the kernel differs from the v3 runs (bfs/fat md5 identical).
- run 1: HANG, the same #1875 circle (scsi notifier 1 in put_vnode -> bfs_remove_vnode -> Journal::Lock "bfs journal";
  undertaker on the same lock).
- runs 2, 3: to the end (22 min), checkfs exit 0 both, 197160 and 226916 "vnode is busy!" lines.
Result: the hang and the "is busy" flood are main's (without #1657/#1875), not v3's; the laptop hang came with the same
flood. Not explained: the BFS allocator ASSERT (BlockAllocator.cpp:484, from the undertaker) once in 3 v3 runs, 0 in 3
main runs; BFS code, not the block cache; noted as an open sighting. On 32-bit v3 removes a panic that main hits 2/2
within a minute.

Identified 2026-12-23: the BlockAllocator.cpp:484 ASSERT is the known abort-group-counters bug (fuzz/bfs/abort-group-counters,
fixed by my open #1495: an aborted transaction restores the bitmap but not fLargest*; the ENOSPC aborts of this load
reach it). These kernels are main without #1495, so it is expected, not caused by #1657 or v3.

## VM 109 x86_gcc2, newest main 2b56b8905f (with #1657) vs + v3 rebased 212d3cf423, 2026-12-23 (evidence/newestmain-109-2026-12-23.txt)
- base: PANIC within 1 min in 2/2 runs: run 1 ASSERT block_cache.cpp:1164 block->CanBeWritten(); run 2 ASSERT
  block_cache.cpp:2126 !block->unused in put_cached_block() <- block_cache_put <- fat _bwrite <- updatefats <- chainalloc
  <- extendfile <- dosfs_wstat. checkfs -c /boot exit 0 after both resets.
- fix: 2/2 runs to the end (21, 19 min), no panic; FAT revio failures = the known ftruncate EINTR/ENOSPC (separate).
- 2126 explained: main's _GetUnusedBlock() writes the block with the lock dropped; another thread can take it from the
  hash meanwhile (unused = false, ref 1); the walker then still removes it and hands it out for reuse: two owners of one
  block, so a later put finds it already unused. Same root cause; add it to the commit message.

## Laptop (real hardware), main 2b56b8905f + v3 c60dbaf2fa on stock 3596, 2026-12-23 (evidence/laptop-newestmain-3596-2026-12-23.txt)
2 x bfslite to the end (21 min each), all stressors passed, PANIC lines 0, checkfs /pwsoak and /boot exit 0 (also after
the restore), 0 "is busy" lines written during the runs (the 231426 the soak printed are this morning's 05:08-05:19 lines:
the counter counts the whole syslog; fixed to count from the soak start). 29 bad copies = all "No space left on device"
on the 8 GiB scratch. Stock 3596 restored (kernel b661f318). This morning's laptop hang was main's #1657 cycle, not v3.

## VM 110 x86_64, main 2b56b8905f (with #1657) + v3 c60dbaf2fa, bfslite, 3 runs, 2026-12-23 (evidence/newestmain-110-2026-12-23.txt)
- runs 1, 2: to the end (23 min), checkfs /pwsoak and /boot exit 0, 0 "is busy" lines (with #1657 the flood is gone), 0 panics.
- run 3: HANG = the #1875 circle (scsi notifier 1 in put_vnode -> free_vnode -> bfs_remove_vnode -> Journal::Lock; holder
  stress-ng 524 in bfs_write -> file_cache_write -> vfs_write_pages -> IORequest::Wait; undertaker on the journal too).
  Main without v3 hung the same way (bc3y run 1); #1875 (open) fixes it. Not v3. checkfs /boot exit 0 after the reset.
Ran on the 3365 userland (my waiter matched pr-watch's announcement line, started before the 3596 update); only
kernel/bfs/fat matter here. Release line in COORDINATION says "bc3x done" (stale label in the script; it was bc3z).
All runs done: ready for the REVIEW.md pass and the PR.

## Before the PR, 2026-12-23 14:10
- Rebased onto main 2ee28948ca (#1760 and Haiku's tracing build fix e9815044be merged since 2b56b8905f): bc3p-fix 560c696aa5,
  same diff (md5 of the +/- lines equal). Hunks do not overlap; v3's one moved trace line is TB(), which e9815044be leaves
  alone; no TRACE(( left. Build check of this head on VBox (vbbc3p).
- Duplicate search repeated (block_cache, _GetUnusedBlock, RemoveUnusedBlocks, "unused block", CanBeWritten): none; Haiku
  master block_cache.cpp last changes 2026-12-18 (#1592's) and the tracing fix; nothing on unused-block writes.
- REVIEW.md pass of 12-20 stands (code unchanged); its open item, real hardware, is done (laptop 12-20 FAT revio,
  12-23 BFS soak on current main). §4: 2 approvals needed. PR.md final.

## SUBMITTED 2026-12-23 as RenkuOS/Source#1933 (Coldfirex:block-cache-unused-block, 560c696aa5 on main 2ee28948ca).
- 2026-12-23 21:11Z: approved by 12akakor (review 6487031526, checked on 560c696aa5). 1 of 2; needs a second approval.

## Review notes answered 2026-12-24 (issuecomment-8037621318)
12akakor APPROVED 560c696aa5 (2026-12-23). Two non-blocking notes, both agreed, promised as ONE FOLLOW-UP PR after this merges:
(1) _WriteUnusedBlock() -> put_cached_block() appends the written block to the TAIL with its old last_accessed, so
    RemoveUnusedBlocks() stops before it and does not free it in that pass. Fix: release the reference in
    _WriteUnusedBlock() itself, put a clean non-discarded block back at the HEAD (discarded: RemoveBlock), never touch
    the block after put. (2) _GetUnusedBlock() walks the dirty prefix of the unused list with the write lock held for
    every NewBlock() in low resource state: count the walked blocks in the low-memory FAT soak; if more than a few
    dozen, keep a cursor past the dirty prefix. Full block cache stress cycle (both archs + laptop) for the follow-up.

## MERGED 2026-12-24 as 8c395cb2 (head 560c696aa, approved by 12akakor, merged 16:02 UTC). Follow-up PR for the two notes promised (perf-scaling); 12akakor's three hints in issuecomment-8038774463.
