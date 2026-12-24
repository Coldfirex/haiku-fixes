# bfs-index-walk-error: STATUS

## Problem
Follow-up to #1614 (merged ec53179940). 12akakor's review, non-blocking point: Index::_RemoveByValue() returns the
error of the tree walk, so a walk that fails in a damaged size/last_modified index makes Index::Update() fail, and
with it the close or ftruncate() that updates the index; before #1614 the update went on.

## Fix (branch bfs-index-walk-error 736e5696ff on main 41e3a916cf; same code as 8452981bc3)
_RemoveByValue() logs a failed walk ("Could not walk the index to remove inode ...") and returns B_ENTRY_NOT_FOUND,
which Update() treats as "go on"; only a failed tree->Remove() is returned. 8 lines, Index.cpp only.

## Checks
- Duplicate check 2026-12-22: RenkuOS PRs (open+merged) for _RemoveByValue / stale index / index walk: only #1614
  (mine, merged) and #1494 (merged, unrelated). Mine, open #1732 touches Index.cpp: merge-tree with its head 3d1fbe2236
  is clean. Not in Haiku (they do not have #1614's walk).
- Completeness: the only caller is Update() (size and last_modified); B_ENTRY_NOT_FOUND and B_OK keep going, any other
  status returns. Error from tree->Remove() still returned (it can change the tree). 32/64-bit: no size-dependent code.
  Style: 80 cols, tabs, INFORM like the existing "Removing stale index entry" message.
- Tests: every #1614 crash test build had this commit (x86_64 VM 110, laptop USB hard disk, x86 gcc2 VM 109): fix
  results above in merged/bfs-index-stale-entry/STATUS.md (stale entry removed, walk 1.8 / 4.25 / 2.4 s once, checkfs
  exit 0). The walk-error path itself is not reached by those tests (the index was not damaged).
- REVIEW.md: file system (§4, 2 approvals): x86 gcc2 + real hardware + revert plan covered by the runs above;
  open: a soak of a build with it (bfslite, checkfs of both volumes) before the PR.

## Soak, VM 110 x86_64, 2026-12-22 (vm110-soak-2026-12-22.txt)
Build wk-soak = main 41e3a916cf + #1495 + #1657 + #1772 + this change (kernel b2647534, bfs 0c4d0cfa with "Could not walk
the index" in the binary, fat 0173508a), proven loaded by md5. bfslite (filerace, hdd, meta, mmapmix, 4 x 300 s) on a
4 GiB BFS scratch + /boot, 2 runs.
- Run 1 hung in filerace: the vfs-notifier-vnode-free deadlock (scsi notifier -> put_vnode -> bfs_remove_vnode waits for
  the journal held by a writer in vfs_write_pages -> IORequest::Wait). Not this change (index code is not in the
  circle); that fix was not in this build. Capture: vfs-notifier-vnode-free/evidence/vm110-main41e3-hang-2026-12-22.txt.
- Run 2: ran to the end (21 min), every stressor passed on both disks, 760 copies, 2 bad both with "No space left on
  device", panics 0, serial 0 PANIC. checkfs exit 0: scratch 0/0/0 after a remount, /boot 0/0 (6400312 could be freed,
  the same before and after run 2: blocks of files that were open and deleted at run 1's hard reset; 104935 before it).
REVIEW.md pass (2026-12-22): intake = review finding of #1614 (12akakor), claimed in IN-PROGRESS; size 8 lines; §3: crash
test on x86_64 VM, x86 gcc2 VM, laptop (real hardware) + this soak; §4 file system: revert plan in PR.md; trailers
(Assisted-by, Signed-off-by); 80 cols. Duplicate check repeated: none. Merges cleanly with main b2f4bd0324 (Index.cpp
unchanged since 41e3a916cf). Ready: opening the PR.

## SUBMITTED 2026-12-22 as RenkuOS PR #1819 (head 736e5696ff, base main)

## Review note (1) test, 2026-12-24: walk failure injected (test only, not in the PR)
VM 108 x86_64; kernel + bfs from main 41e3a916cf (base, bfs cd7d8666) and 736e5696ff (fix, bfs 1a33bf74, has the walk
message), same kernel 3ab24cf3, each + evidence/test-only-fail-walk-once.patch (first stale-entry walk of each boot
returns B_IO_ERROR once); loaded files proven by md5. Symbol check: the new bfs needs no kernel symbol the stock bfs
does not (the 159 "missing" are the same for stock bfs vs stock kernel: C++ runtime symbols the check cannot match).
#1614 reproducer, 2 rounds per build, qm reset in each, checkfs -c after:
- round 1 (append + close after the replay): close rc 0 on both. base: file NOT found under its new size 202234 (the
  failed walk failed the whole size index update), no message. fix: found under 202234, "Could not walk the index to
  remove inode 524291: I/O error" logged; the stale 1234 entry stays (the walk that would remove it failed).
- round 2 (delete, new file on the same inode): same on both: new size found, stale 1234 entry stays (walk failed).
- checkfs -c exit 0 on all 4 (it does not check index contents).
No panic, Volume::Panic not reached (the index was not damaged, only the walk failed). Rolled back, snapshot deleted.
evidence/walk-failure-injection-108-x86_64.txt.

## MERGED 2026-12-24 as ec216302 (head 736e5696ff, approved by 12akakor and KevinAdams05, merged by KevinAdams05 17:55 UTC).
