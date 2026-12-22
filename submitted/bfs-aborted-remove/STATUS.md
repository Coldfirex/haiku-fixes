# bfs-aborted-remove

State: TESTING 2026-12-17, not submitted. Branch bfs-aborted-remove on main 09aa9c9e4f, two commits.

## Bug
1. Inode::Remove() calls remove_vnode() and sets INODE_DELETED. If the operation then fails, TransactionDone(false) reverts the inode, but
   nobody calls unremove_vnode(). The last put_vnode() calls bfs_remove_vnode() for a file that still is in its directory:
   "ASSERT FAILED (bfs/kernel_interface.cpp:384): (inode->Flags() & INODE_DELETED) != 0".
2. Found by the test for 1: bfs_remove_attr() and Inode::WriteAttribute() change the inode's "attributes" run without adding the inode to
   the transaction. After an abort the attribute files are gone in memory, then on disk, and their blocks are leaked.
3. bfs_remove_dir() cached ".." of the directory as itself after a failure.

## Seen
On the laptop, 2026-12-17, main f6b83f977c + #1513 + a logging NVMe driver, rm, after the drive had stopped answering:
submitted/nvme-request-double-notify/evidence/laptop-2026-12-17-0950.txt. Likely path (from reading, not proven): the superblock write and
the write-back of the previous transaction failed, cache_end_transaction() returned early, and the abort reverted the open transaction.
That journal part is not fixed here: bfs-journal-ioerror (headless-boot).
From reading: bfs_rename() over an existing file gets there without an I/O error if the new name cannot be inserted (full disk).

## Duplicates, 2026-12-17
RenkuOS PRs (unremove_vnode, INODE_DELETED, bfs abort, bfs transaction, bfs_remove_vnode): none; #1494, #1495 and #1502 are other bugs.
Haiku master 97495bbb4e, air/OS 682b626136 and R5OS main have the same TransactionDone(). Nothing in headless-boot's or alan-be's patches.

## Review
By headless-boot and alan-be, from reading: an inode that stays deleted after the reread must stay removed (first version got that wrong);
a failed reread must be handled. Known limit: if the transaction had already been ended when the error came, and the reread fails too,
the inode is taken for not deleted although the deletion stands.

## Tests
evidence/fail-deletes-test-only.patch makes deletes fail by file name; evidence/abrem.sh: unlink, rmdir, rename over a file, open file,
file held open by another process, attributes, 8 workers for 2 minutes, checkfs.
- First version, x86_gcc2, VM 109: without the fix one failed rm panics with the assertion above (evidence/panic-without-fix-x86.txt).
  With it unlink, rmdir, rename and open files passed, no panic in about 3600 rounds of the workers. The attribute case failed in 3 of 3
  (bug 2), and 27 checks after it failed, at least partly because it shifted the test's "fail every second time" counter.
- Second version, x86_64, VM 108: passed, bfs bd44ab1b. All checks in 3 rounds with 3 kinds of failure (last write back, end of the
  transaction, end of the transaction plus a failed reread), then 3743 rounds of 8 workers; used blocks the same before and after, checkfs -c
  exit 0, 0/0/0. Without the fix (4aa0f13b) the first failed rm panics. Output: evidence/fail-deletes-108-x86_64.txt
- Second version, x86_gcc2, VM 109: passed, bfs e1e73af8, the same checks, 3339 rounds of the workers. Without the fix (c3b1b57c) the first failed
  rm panics. Output: evidence/fail-deletes-109-x86.txt
- No forced failure needed (evidence/longmv.sh): rename a file with many small attributes to a longer name that exists already. The name does
  not fit into the inode, _MakeSpaceForSmallData() only looks for a single attribute that is big enough, and the rename fails after the target
  was removed. With the fix both files are kept, on both architectures (first seen by a full disk test; the full disk does not matter).
  Without the fix, x86_64, main 09aa9c9e4f (bfs 98b9ee8f): the first such mv panics with the assertion, 4 GiB free. x86_gcc2 without: to do.
- Soak on main without the page writer fixes: both VMs hung on the known deadlock, see page-writer-unwritable-rest/STATUS.
- Soak, x86_64, VM 108, kernel ca3a424a, bfs 2f3fbafb (both commits + page-writer-unwritable-rest, vfs-notifier-vnode-free,
  page-writer-failed-writes, block-cache-failed-read): 6 x 300 s on two disks: 1042 copies, 1 not complete (disk full), 0 panics, same after
  remount, checkfs -c exit 0 on the scratch disk (0/0/0) and after a restart on /boot (0/0, 88512 could be freed as always on that VM).
- "unmount: busy" right after a deletion is not new: 8 of 40 rounds with the fixes, 9 of 40 on plain main, each gone at the second try.
  Output of these three: evidence/rename-and-soak-108-x86_64.txt
- x86_gcc2, VM 109, kernel 9efd8f98, bfs c6ee6ad9, same commits: rename test ok 6/6, soak 6 x 300 s: 528 copies, 0 bad, 0 panics, same after remount,
  checkfs -c exit 0 on the scratch disk (0/0/0) and after a restart on /boot (0/0, 536164 could be freed as always there). Plain main
  (51d3dd15, bfs 6a452628): the first such mv panics with the assertion; busy right after a deletion in 7 of 40 rounds, 6 of 40 with the fixes.
  Proxmox timed out starting the VM once after the soak (VM off for 12 minutes); started by hand. Output: evidence/rename-and-soak-109-x86.txt

## To do
x86_gcc2: rename without the fix, soak. Rebase on main, build, submit.

## REVIEW.md check, 2026-12-17 (draft of the PR text in PR.md)
- Size: 23 changed lines, one subsystem. Trailers present, no code from elsewhere, no new files, all lines within 80 columns.
- Callers: WriteLockInTransaction() not in _RemoveAttribute(), because Inode::Free() gets there from bfs_remove_vnode() with a node that has no
  references. Lock order inode -> fSmallDataLock as in bfs_rename() -> SetName(). unremove_vnode() is called where remove_vnode() already was:
  with the journal locked, and while the transaction still holds its reference.
- Left as it is: status_change_time set in WriteAttribute() without adding the inode to the transaction (after an abort only that time is wrong).
- Main has moved since 09aa9c9e4f without a change in bfs; rebase before submitting.
- Rebased on main 635ffd7496 (has #965, growing a volume): no conflict, both commits unchanged (range-diff). Read Volume::Grow(): journal locked and empty,
  no inode in a transaction, so it does not meet this change. Final build on that main, with the same four other commits:
  VM 108 (kernel a75ae6c3, bfs 01340822): rename test 6/6, soak 1054 copies, 2 not complete (disk full), 0 panics, checkfs -c 0/0/0, /boot 0/0.
  VM 109 (kernel 917e95f3, bfs 3cd1ca0d): rename test 6/6, checkfs -c 0/0/0, /boot 0/0; no second soak there. evidence/final-main-635ffd7496-*.txt
- Section 3 and 4 of REVIEW.md: write path of a file system = high risk: real hardware, stress run, revert plan, two approvals. Real hardware: laptop, 2 TB USB disk, same kernel and
  bfs as VM 108, on a package with nvmm-audit's NVMe test driver (ASPM off): rename test 6/6, 6 x 300 s soak on the USB disk: 364 copies, 0 bad, 0 panics,
  checkfs -c 0/0/0, /boot 0/0, no NVMe timeout in that boot (the one counted in the log is from an earlier boot with another driver).
- Section 9: error paths (that is the change), lock order and references: see above; no allocation, no on-disk value used in a new place, no ABI change,
  flags changed with HOST_ENDIAN_TO_BFS_INT32().

Submitted 2026-12-17 as https://github.com/RenkuOS/Source/pull/1572 (head d6f338205c, on main cd6dde9dff).

## Review by 12akakor, 2026-12-22 (issuecomment-7939095673): approve with one addition
1. bfs_rename(): a directory moved to another parent gets ".." = new parent in the entry cache before
   ContainerContentsChanged()/WriteBack()/transaction.Done(); a failure there left the new parent cached.
2. (non-blocking) notify_entry_removed() for the replaced file was sent before the transaction was done.
3. (non-blocking) conflict with #1656 in TransactionDone(): whichever merges second rebases; an inode created in the
   same transaction must stay removed.
Change: commit d7a202b5c6 on the PR branch (not pushed yet): on failure the old parent goes back into the cache
(parentCached), and the replaced file's removal is notified only after Done(). 80 cols checked.
Test: test-only hook (every other cross-directory move of a directory named *failmv* fails in Done(); evidence
mvfail-test-only.patch to add), mvfail-remote.sh: 20 rounds, "dir/.." after the failed move must be the old parent;
A/B on main 4e920a21cf + the PR (bar2-base / bar2-fix), VM 110 x86_64 queued (wchain.sh); 32-bit after.

## Conflict with #1656 (merged 6a9177bf99), rebased locally 2026-12-22 (not pushed)
Fork head fetched first (d6f338205c). Rebased onto main 88374a7ef7 (branch bar-rb2: df75511e47, 3efac2457b, a3bfda9670 =
the ".." fix). Only conflict: Inode::TransactionDone(). Merge: #1656's fCreatedInTransaction branch kept as merged (no
disk read, flags cleared, INODE_DONT_FREE_SPACE, unconditional remove_vnode()); this PR's revert (UpdateNodeFromDisk
status, fTransactionOldDeleted fallback, unremove_vnode()) runs only for inodes the transaction did not create, so an
inode created and removed in the aborted transaction stays removed (12akakor's note). First commit message gains one
sentence saying so. Retest on the rebased code queued: VBox build of bar3-baset/bar3-fixt (+ test hook), then VM 110
mvfail A/B; #1656's own abort test to be rerun on it (asked bfs-reset for the script); 32-bit after.
First #1572 VM run (old base) was invalid: mv falls back / mount check / ren build bugs, all fixed in mvfail-remote.sh.

## VM 110 x86_64 A/B of the ".." fix, 2026-12-22 (evidence/vm110-mvfail-2026-12-22.txt; old base 4e920a21cf)
Builds proven by md5 (bfs 5c7b3c26 base / ab1e01e6 fix, same kernel f31f3a12). Base: in all 20 rounds of both runs the
failed move left a/dN/.. listing b (the new, empty parent) and cd -P .. going there: 40 BAD per run. Fix: 40 ok, 0 BAD
per run. checkfs exit 0 (0/0/0) on the scratch every run and on /boot. No PANIC. Test notes: mv retries rename() once
after the EIO (traced: first call I/O error, second OK), which is why the first run (mv) saw no failure; the test now
calls rename() directly (ren.c). The final extra "unmount: busy" line is the script's second unmount (the volume had
already unmounted cleanly in every run, base and fix). Rebased run (main 88374a7ef7, with #1656's enospc tests) next.

## Rebased code, VM 110 x86_64, 2026-12-22 (evidence/vm110-rebased-mvfail-enospc-2026-12-22.txt)
Builds proven by source counts and md5 (bfs 9ca98381 base / 4b836da2 fix, same kernel 7cb22335). mvfail: base 40 BAD
per run (both runs), fix 0 BAD, 40 ok per run. #1656's abort tests on both builds: enospc-mkfifo.sh and enospc-attr.sh,
20 rounds each = 40 rounds per build, checkfs exit 0 in all 40, 0 not allocated / 0 already set, "could be freed" 0-5
(#1495's part, not merged, as bfs-reset expects), "panics/aborts in syslog: 0". checkfs exit 0 on the scratch and
/boot every run; no PANIC in the serial log. VM rolled back, snapshot deleted. Next: the same on VM 109 (32-bit, queued).

## Rebased code, VM 109 32-bit (x86 gcc2), 2026-12-22 (evidence/vm109-32bit-mvfail-enospc-2026-12-22.txt)
Builds proven by source counts and md5 (bfs 1c539ea9 base / 5bd2444d fix, same kernel 1ab42eb5, fat d6c6fd38; packages
3092-9465/9466). mvfail: base 40 BAD per run (both runs: a/dN/.. lists the new parent, cd -P .. goes there), fix 0 BAD,
40 ok per run; 21 injected failures per run. #1656's tests: enospc-mkfifo + enospc-attr, 20 rounds each per build,
checkfs exit 0 in all 80 rounds, 0 not allocated / 0 already set, could be freed 0-5 (#1495's part). checkfs /boot exit
0 after every run (0/0; 1060454-1064551 could be freed, as on stock). Serial log: 0 PANIC in 5226 lines. The final
"unmount: busy" line is the script's second unmount right after checkfs -c; the checked unmount succeeded in every run.
VM rolled back to stock; its first boot after the rollback hung at the splash (CPU idle, no KDL; previous_syslog stops
after package_daemon), one warm reset and it booted normally: not related to these builds (stock files).
Both archs done. Next: push bar-rb2 (lease d6f338205c), PR body update (3 commits, review tests), "Howdy!" reply.
