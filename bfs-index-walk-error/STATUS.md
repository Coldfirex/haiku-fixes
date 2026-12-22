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
