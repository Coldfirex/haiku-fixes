# Modified-page quota deadlock with a removed file's pages

Status (2026-12-18): submitted as RenkuOS/Source#1657 (fork branch vnode-free-discard). Fix v2 written (branch vnode-free-discard, commit 95848ce585 on main 1bc93cc89c,
patch here, vfs.cpp only). x86_64 and x86_gcc2 soaks pass. Ready for the PR.

## Bug
Found by bfs-reset's 6 x 300 s soak (stress-ng revio/filerace/hdd/meta/mmap/vm + file copies on the sata0
scratch disk and /boot). Stock main hangs within minutes. Cycle (KDL, evidence/v108-v1-hang-kdl.txt):
- syslog_daemon holds the /boot "bfs journal" lock in bfs_write -> do_cache_io ->
  ModifiedPageQueue::WaitIfOverQuota() (no timeout);
- the vnode undertaker waits for that lock: free_vnode -> bfs_remove_vnode -> Transaction::Start;
- the device's modified pages are mostly pages of removed files: the page writer cannot write them
  (AcquireUnreferencedStoreRef -> get_vnode -> B_BUSY, "vnode N is busy!" on every try, 1.3 million lines in
  5 min) and they are freed only with the node's cache, after remove_vnode().
bfs-reset's earlier KDL: two removed nodes held 230752 of 233384 modified pages (98.9%).

## Fix
v1 (dd16ad5a35): discard a removed node's pages in free_vnode() before FS remove_vnode(). Not enough: the
undertaker frees one node at a time; while it waits in bfs_remove_vnode(), the nodes queued behind it keep
their pages in the quota (KDL: the page writer spins on several busy /boot nodes).
v2 (95848ce585): also discard when the last reference goes, in dec_vnode_ref_count(), before the node is
queued for the undertaker. Helper discard_removed_vnode_pages().

## Tests
| Machine | Build | Result |
|---|---|---|
| VM 108 x86_64 (SSD) | main 1bc93cc89c, kernel 263a5119 | hang after 5 min (evidence/v108-main-hang-kdl.txt) |
| VM 108 x86_64 | v1 dd16ad5a35, kernel e96bae15 / de4a9dde | hang after 5 min, twice; KDL cycle above |
| VM 108 x86_64 | v2 95848ce585, kernel 6601355c, bfs 83642875 | 6 phases done in 33 min, 1248 copies 0 bad, 0 busy lines, 0 panics; checkfs -c scratch clean (exit 0); /boot 0/0/88672 could be freed (snapshot: 88512) |
| VM 108 x86_64 | v2, kernels ee50c349 / 09a1a220 | detector fired on ssh timeouts (5 and 15 min) during revio/hdd on /boot; KDL: no cycle, undertaker idle, no busy flood (evidence/v108-v2-run*-kdl.txt) |
| Laptop x86_64 (real hardware: NVMe /boot, 2 TB USB disk) | v2, kernel ab50df45, bfs 83642875 | 6 phases in 33 min, 514 copies 0 bad, 0 busy lines, 0 panics; USB checkfs clean (exit 0); /boot "could be freed" 547177 before, 554818 after the soak, 547177 after a restart (deleted files still being freed, not a leak) (evidence/laptop-v2-soak-pass.txt) |
| VM 108 x86_64 (bfs-reset) | 3d05bede18 = main + bfs new-inode fix + 70064ddd03 + 95848ce585 (unchanged) | same soak: 1300 copies 0 bad, 0 panics, 2 busy lines, remount same; checkfs -c scratch 0/0/0, /boot 88512 could be freed before, after and after a restart (bfs-new-inode-abort/evidence/v108g-*) |
| VM 109 x86_gcc2 (spinning disk) | main 1bc93cc89c, kernel 23291ad7, bfs 03eb478a | hang after 30 min; KDL: cp (451) holds /boot "bfs journal" in WaitIfOverQuota, vnode undertaker waits for it: same cycle (evidence/v109-main-hang-kdl.txt) |
| VM 109 x86_gcc2 | v2 95848ce585, kernel 3fe29a32, bfs 03eb478a (run 1, after the main run's hang and reset, no rollback between) | SOAK-END after 30 min (no hang), 800 copies, 6 bad = the 6 cp "No space left on device" errors on the 4 GiB scratch disk in the filerace phase (truncated copies, not wrong data; revio also hit ENOSPC there, as on VM 108); 1 busy line, 0 panics; checkfs -c scratch 0/0/0 exit 0; /boot 0/0, could be freed 536164 at the snapshot, 1322695 after the soak, 1322599 after a restart (no checkfs between the main run's reset and this soak: rerun with one before the soak) (evidence/v109-v2-soak-run1.txt) |
| VM 109 x86_gcc2 | v2, run 2: fresh snapshot, fix only, kernel da0a03a3 (same source, rebuilt), bfs 03eb478a | SOAK-END after 31 min, 608 copies 0 bad, 0 busy lines, 0 panics (revio hit ENOSPC on the 4 GiB scratch disk again, no cp errors); checkfs -c scratch 0/0/0 exit 0; /boot 0/0, could be freed 536164 just before the soak, 536260 after it, 536164 after a restart. So run 1's extra 786k blocks came from the main run's hang and reset, not from the fix (evidence/v109-v2-soak-pass.txt) |

Each build was proven loaded: md5 of kernel and bfs at /boot/system vs the built files; source checked for the
discard calls before the build.
/boot +160 "could be freed" on VM 108: answered on the laptop: the count goes back to the exact before value after a
restart, so it was blocks of deleted files still being freed when checkfs ran (bfs-reset's guess).

## Completeness review (2026-12-18)
- Callers of free_vnode() (vfs.cpp 1148 dec_vnode_ref_count, 1476 vnode_undertaker,
  4032 remove_vnode of an unpublished node, 8152 unmount): every one drops sVnodeLock
  and the vnode lock first, so cache->Lock() adds no new order against the page
  writer (cache lock -> sVnodeLock in AcquireUnreferencedStoreRef).
- Mappings/consumers: ref_count is 0, and every cache reference but the vnode's own
  holds a vnode reference, so no area or consumer cache can still be there; the
  ASSERT(WiredCount() == 0) in _FreePageRange holds for the same reason.
- Busy pages: _FreePageRange waits only for busy pages without busy_io (page being
  read in by a holder of a reference: impossible at ref 0); busy_io pages (page
  writer) are handed to fRemovedBusyPages and freed by the writer, no wait.
- Same operation as today, earlier: bfs_remove_vnode -> Inode::Free ->
  SetFileSize(0) -> file_cache_set_size -> VMCache::Resize(0) -> _FreePageRange,
  i.e. the same page freeing, but today inside the transaction (journal lock held).
  The fix runs it before the FS hook, with no FS lock, so it can only take fewer
  locks than the current code. Other file systems (FAT, ext2, NFS...) also never
  write a removed node's pages; freeing them earlier changes no data.
- Unpublished nodes: IsRemoved() set, cache usually NULL; if not, the discard is
  harmless (no data to keep).
- Non-removed nodes: untouched (fsync path above unchanged).
- 32/64-bit: off_t/virtual_end types unchanged; no new arithmetic.
- Style: tabs, 80 cols, comment explains why. One file, 11 lines.

## v2 (95848ce585): discard also before queueing for the undertaker
- Why: VM 108 KDL with dd16ad5a35: undertaker in bfs_remove_vnode (past the
  discard of its node), syslog_daemon holds the /boot journal in
  WaitIfOverQuota, the /boot page writer spins on several busy nodes =
  queued nodes still holding quota pages.
- New call site: dec_vnode_ref_count(), queue branch, after nodeLocker and
  sVnodeLock are unlocked; the node is busy, ref 0, owned by this thread
  until queued. Threads that drop a store reference do so without the
  cache lock (vm_page_writer.cpp:505 after unlock; VMCache.cpp:1044/1671
  comments: calling into the VFS with the cache lock held reverses the
  order), and the direct free path already locks the cache from such
  threads (free_vnode -> bfs_remove_vnode -> file_cache_set_size), so the
  new call adds no lock order.
- I/O notifier thread (put_vnode_async in the notifier branch): it may now
  lock the node's cache. A cache-lock holder that waits for I/O would need
  a store/vnode reference, so a node at ref 0 has none; the page writer
  unlocks before its I/O.
- free_vnode() keeps the call for direct frees (alwaysFree, reenter,
  unpublished); for queued nodes it is a no-op second pass.
- Removed flag read after the vnode lock is dropped (bfs-reset's question):
  unremove_vnode() is only called with a reference held (BFS Inode.cpp:1044
  attribute dir, 2670 Remove() via vnode.Get(), #1572 TransactionDone with
  the transaction's reference), so it always happens before the last put.
  Once dec_vnode_ref_count() has made the node busy at ref 0, no caller can
  flip the flag; free_vnode() already reads IsRemoved() unlocked twice on
  the same assumption. No code change.
- Thread holding the BFS journal at the last put (put_vnode in a
  transaction): those calls have reenter = true and go to free_vnode()
  directly, where v1 already discarded. Discard() waits only for busy pages
  without busy_io (read-in, needs a reference: none at ref 0); busy_io pages
  (page writer) are handed back, no wait; no quota wait, no FS call.

## Duplicate check (2026-12-18)
RenkuOS open + merged PRs (free_vnode, discard, quota, WaitIfOverQuota, modified page): none; related merged
#1085, #1361, #960 (other free_vnode issues). main 1bc93cc89c: no. Upstream Haiku master: same code, no fix;
none of the 8 newer page writer commits (c7cfb099b8, 2386043b45, 3a2a886f5a, 573460036c, 8f0f66a250,
562b4f3efb, 3c4dd2a509, 8ee2718f06) touches this. R5OS main: same free_vnode() and the quota wait in
file_cache.cpp (distro/kernel and haiku trees), no discard: same bug, no fix; PR searches "free_vnode", "modified
page quota": nothing related. air/OS master: same free_vnode(), but no WaitIfOverQuota (no quota): not affected.

## Left before PR
- (done 2026-12-18: x86_gcc2 soak passed, /boot unchanged after a restart)
- PR.md (draft in PR.md here; Linux/FreeBSD notes checked).

## REVIEW.md check (2026-12-18, current REVIEW.md from PlanAndGovernance)
- §1: Signed-off-by and Assisted-by in the commit; no ported code (§1.3 n/a); "How this was tested" in PR.md
  (draft); summary written plainly, unsure points named (Known limits).
- §2: 28 lines, one file: normal review.
- §3/§4: src/system/kernel/fs (VFS, VM interaction) = high-risk path: 2 approvals, real hardware, stress run,
  revert plan. Stress run: bfs-reset's soak (done x86_64; x86_gcc2 queued). Revert plan: one commit, in PR.md.
  Real hardware: laptop (x86_64), passed 2026-12-18 (table above).
  Tier 1: x86_64 and x86_gcc2 done (VM 109, run 2).
- §9: 1 error paths: no new failure path (helper returns early when not removed / no cache); 2 locks: cache
  mutex taken with no spinlock, no sVnodeLock, no vnode lock held (see review above), no callback held under
  it; 3 teardown: unmount path unchanged (nodes not removed); 4 lifetimes: node owned by the thread (busy, ref
  0) until queued; cache pointer stable (no reference can attach a cache at ref 0); 5 n/a; 6 off_t
  virtual_end passed straight to Discard(off_t, off_t); 7 n/a; 8 no ABI change (static helper); 9 code in the
  tree's own style; 10 reproduction (main hang + KDL) and the after-fix soak are in PR.md.
- 2026-12-18: PR watcher renewed the commit time to restart CI (checkout network failure): head 95848ce585 -> ae2996735c, same tree, parent and message.

## Owner: perf-scaling (4b00da). Review by 12akakor, 2026-12-23 (issuecomment-7994493614)
Code right by them; approve after a rerun on current main (#1593 merged 12-21 attacks the same cycle). Requests: rebase,
A/B on current main ("does stock main still hang?"), description + commit message to the result, recheck "WaitIfOverQuota()
still has no timeout" (since #1774 it returns B_IO_ERROR when the queue cannot be written). Non-blocking: fUnwritablePages
lag after a big discard; timing of the last put of a few-GB deleted file (frees pages in the caller, maybe an I/O
completion thread); "no FS lock held" only on the undertaker path (say so); name the laptop model.
Plan: A/B on VM 110, the same bfslite load: main 1de195b389 (bc3y, running) vs + #1657 (vfd-ab 8b6983197b, vfdz).
Then rebase onto the newest main for the push, text updates, timing test.

## Answer to review question 1: current main still hits this cycle (2026-12-23)
VM 110 x86_64, main 1de195b389 + block cache v3 (block_cache.cpp only; #1593 and #1774 are in main), bfslite, run 3 of 3
hung (evidence/currentmain-quota-cycle-vm110-2026-12-23.txt): journal holder stress-ng 530 in bfs_write -> WriteAt ->
do_cache_io -> ModifiedPageQueue::WaitIfOverQuota; vnode undertaker in free_vnode -> bfs_remove_vnode -> Journal::Lock;
scsi notifier 2 in put_vnode -> bfs_remove_vnode -> Journal::Lock. = this PR's cycle, despite #1593.
Main without v3, same load, 3 runs: 1 hang, but the other variant (holder in vfs_write_pages -> IORequest::Wait = #1875).
Both variants on current main, 2 hangs in 6 runs. A/B with #1657 (vfdz, 3 runs) running next.

## A/B on current main, VM 110, the same bfslite load, 3 runs each (2026-12-23)
| kernel (bfs/fat identical) | hangs | "vnode is busy!" lines per run | other |
|---|---|---|---|
| main 1de195b389 | 1 (#1875 variant) | 197160, 226916 (hang run not counted) | - |
| main + v3 (block_cache only) | 1 (this PR's quota variant) | 178688, ... | 1 BFS ASSERT BlockAllocator.cpp:484 |
| main + #1657 | 0 | 0, 0 | 1 BFS ASSERT BlockAllocator.cpp:484 (run 3) |
Evidence: evidence/ab-main-plus-1657-vm110-2026-12-23.txt; main: ../../submitted/block-cache-unused-write-assert/evidence/currentmain-110-base-2026-12-23.txt.
The BFS ASSERT (AllocationGroup::Free <- _ShrinkStream <- Inode::Free <- bfs_remove_vnode <- vnode_undertaker) came once
with v3 and once with #1657, never in main's 2 completed runs; neither patch touches BFS. Likely a BFS allocator bug
reached once the hangs stop; separate investigation (claim before work). Not a #1657 blocker, but say it in the PR.
Clock note: VM wall time in fix2 jumps 09:17 -> 15:19 (guest clock), durations from the host are 23 min.
Identified 2026-12-23: the BlockAllocator.cpp:484 ASSERT is the known abort-group-counters bug (fuzz/bfs/abort-group-counters,
fixed by my open #1495: an aborted transaction restores the bitmap but not fLargest*; the ENOSPC aborts of this load
reach it). These kernels are main without #1495, so it is expected, not caused by #1657 or v3.

## MERGED 2026-12-23 15:59Z by KevinAdams05 (head ae2996735c, merge 2b56b8905f). Rerun result posted on the PR for 12akakor.
