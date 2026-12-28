state: merged (RenkuOS PR 2232, merge 68ad8f57, 2026-12-28 UTC)

# vfs: the vnode table is resized with a waiting malloc() under sVnodeLock

Branch vnode-table-no-wait (4892487ed9 + 30e64d77ad, local), owner perf-scaling. Not tested yet.

- Found 2026-12-25 on VM 108 (x86_64, main bac79fed01 + #2056 r1) under stress-ng vm 60% + FAT revio/hdd/dentry: permanent
  freeze, both CPUs idle, 133 free pages, 388251 modified pages.
- Circle: low resource manager (12) holds sVnodeLock (write) in free_vnode() -> sVnodeTable->Remove() -> _Resize() ->
  malloc() -> reserve_pages(); scsi notifiers 50 (FAT) and 53 (BFS) wait for sVnodeLock (read) in put_vnode_async(), so no
  write finishes and no page is freed. Disassembly: free_vnode()+0x2ab is the malloc() of the shrink (count < size * 50/256).
- Not caused by #2056: none of its code is in the circle. #2056 r2 ran the same load for 8 parts without a freeze (one run).
- Fix: VnodeTableAllocator, malloc_etc(HEAP_DONT_WAIT_FOR_MEMORY). A failed resize keeps the old table (Insert() and Remove()
  ignore the result), tried again at the next insertion or removal. HEAP_DONT_LOCK_KERNEL_SPACE is not used: with it a table
  over 64 KiB could never be allocated.
- Commit 1 (header): BOpenHashTable::HashTable left out the Allocator, so iterators of such a table did not compile (first
  build failed on it). Default-allocator tables are the same type as before.
- Siblings: swap hash table is fine (allocates with its lock dropped). Block cache: hash.Remove() in RemoveUnusedBlocks()
  also shrinks with a waiting malloc(), under the cache lock, but writes that are already started finish without that lock, so
  this circle does not close there; writes that need metadata could still wait. Not changed here, own follow-up.
- Duplicate check: main, Haiku, air/OS and R5OS have the same typedef; no open RenkuOS PR touches it (pr-watch, 2026-12-25).
- Tests queued: vnt-108.sh (x86_64) and vnt-109.sh (32-bit): #2056 r2 without/with the fix, 2 runs each, 25 rounds of vnode
  churn + memory filling + BFS and FAT writers; on a freeze KDL records the lock holder.

## vnt-108 run (x86_64, 2026-12-26): base1 is not comparable
base1 stopped after 22 polls, but not from this deadlock: it was the FAT panic of fat-null-file-cache (762428 pages free). The load
of the later runs (fix1, base2, fix2) is BFS only with vm 95% (was: + FAT writers, vm 85%). Compare base2 with fix1/fix2 only.

## vnt-108 result (x86_64, VM 108, 2026-12-26, ends 02:16)
25 rounds of 45 s: vnode churn (90 listings of 12011 files), stress-ng vm 95%, BFS writers. Kernels 918aac94 (base) / 8c376976 (fix),
both on #2056 r2 451b8e5654.
| run | result |
|---|---|
| base1 | not comparable, other load, FAT panic (fat-null-file-cache) |
| fix1 | 25 of 25 rounds, checkfs exit 0 |
| base2 | FROZE in round 13. KDL: vfs_vnode_lock held by 12 (low resource manager), free_vnode() -> slab_memalign_etc() -> reserve_pages(); scsi notifier in put_vnode_async() |
| fix2 | 25 of 25 rounds, checkfs exit 0 |
checkfs "could be freed": 241836 after base1 and fix1, 335631 after base2 and fix2: lost in the resets of the two base runs, the fix
runs added none.
Duplicates (2026-12-26): no open PR touches the table; air/OS and Haiku have the old code.
Reviews: code-reviewer agent and /code-review running. 32-bit (vnt-109) running.

## Reviews (2026-12-26)
- /code-review medium: no important findings.
- code-reviewer agent: no blockers, two points, both checked in the source and right:
  1. merge order: the no-wait allocation can reach the slab accounting bug of draft #2183 (page count passed as bytes, assert with
     KDEBUG). #2183 has to go in first; said in PR.md.
  2. the mount table is resized with a waiting malloc() under sMountLock, which create_new_vnode_and_lock() waits for with sVnodeLock
     held: same deadlock, from the 13th mount on. Fixed in a third commit.
- Ponytail audit (mine): Bugs: none left. Risk: a table that can't shrink or grow for a while has longer chains or stays bigger, tried again
  at the next insert/remove. Scale: no new work per call. Untested: the mount table under low memory (reading only), a failed resize was
  not counted. Slow: nothing. Lean: one allocator for both tables, no wrapper needed.
- Not found by review but open: high risk path (kernel), so a real hardware run (laptop) is needed.
Branch now: 4892487ed9, 858147db1f, 562aaad969 (vnode part the same code as tested on VM 108 as 30e64d77ad, allocator renamed).
Next: vnm-vbox.sh (16 volumes mounted and unmounted 20 times), 32-bit result, laptop.

## vnt-109 result (32-bit, VM 109, 2026-12-26, ends 03:36)
Same load as on VM 108, kernels base/fix on #2056 r2. No run froze, base included: this shows no harm, not the fix.
| run | rounds | listings | checkfs |
|---|---|---|---|
| base1 | 25 | 2339 | exit 0 |
| fix1 | 25 | 2427 | exit 0 |
| base2 | 25 | 2550 | exit 0 |
| fix2 | 25 | 2470 | exit 0 |
"could be freed" 1060454 blocks in all four (unchanged by the runs).

## Mount loop (x86_64, VBox, 3 commits, 2026-12-26 03:03)
16 file backed BFS volumes mounted and unmounted 20 times: no panic, but 18 mounts/unmounts failed with "busy" at the first try, first
4 unmounts in round 1. No stock run to compare yet: vnl-vbox.sh runs the loop on stock 3596 and on the fix (+ #2183), with
retries, then the kernel goes to the laptop (vnl-lap.sh).

## Mount loop, stock against fix (x86_64, VBox, vnl-vbox.sh, 2026-12-26 05:49)
Fix = 3 commits + #2183 (03d6b2e49c), kernel c07ccb5f, loaded. 16 file backed BFS volumes, 20 rounds, 320 unmounts:
| kernel | unmounts busy at first | tries needed | mount/content errors |
|---|---|---|---|
| stock 3596 | 6 | 1 more | 0 |
| fix | 6 | 1 more | 0 |
So "busy" is not from the change (Tracker, Deskbar and mount_server run in the VM). The checkfs lines of this run are not usable: the
script called checkfs on unmounted volumes, which it refuses ("does not support repairing a volume that is not mounted"), on
stock too. Corrected script on stock: 16 of 16 exit 0. The fix gets the corrected check in the laptop run (vnl-lap.sh).

## Laptop run 1 (x86_64, 8 CPUs, 32 GB, NVMe, vnl-lap.sh, 2026-12-26 05:58-06:24)
Kernel c07ccb5f (3 commits + #2183), loaded. 20 of 20 rounds of 60 s (24,000 files listed, 4 hdd + 2 dentry on BFS, vm 97%), no panic.
Mount loop: 320 unmounts, 10 busy at first, 1 more try each; checkfs -c 16 of 16 exit 0. Boot disk checkfs exit 0 before and after,
same "could be freed" (4881356). Stock 3596 restored.
Thin on low memory: vm 97% leaves 3% of 32 GB (about 850 MB), and the kernel logged no low memory. Only an extra 760 MB from round 15
gave one "low resource pages: critical". Run 2 (vnl-lap2.sh, queued) takes all but 80 MB twice a round and counts those lines.

## Laptop run 2 (low memory, vnl-lap2.sh, 2026-12-26 07:03): froze in round 12 by ANOTHER bug
11 rounds ended, lowest free 21 to 194 MB, 13 to 47 "low resource pages" lines a round, so the vnode table path got a real test on
hardware. Then the laptop stopped (ping yes, ssh no). KDL: BFS journal lock deadlock, see IN-PROGRESS "bfs-put-vnode-journal-wait"; no
thread was in the vnode or mount table code. Stock restored, no panic. No more low memory runs on the laptop until the user is back.
In rounds 2, 4 and 5 ls got "General system error" for a file or directory under low memory: not looked at yet.

## Draft PR #2232 (2026-12-26 08:15), final review
Merges cleanly with main c639abb951. Dupcheck: #2076, #1916, #1770 share vfs.cpp; #1916 and #1770 read, other code. renkuos-pr-review 2232:
no blockers; 25 lines, trailers, revert plan and testing there; every resize caller keeps the old table on failure, Init() still reports
it. Ready once CI is green. Needs 2 approvals (high risk path). Merge after #2183.
CI green on all three platforms: #2232 is ready for review since 2026-12-26 08:31.
