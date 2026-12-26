# bfs: compute the check's "could be freed" count signed

Branch bfs-check-freed-signed on main 76688df9fd, one file (CheckVisitor.cpp, +5 -4). Not submitted.

## Bug
CheckVisitor::WriteBackCheckBitmap() puts UsedBlocks() - usedBlocks + missing into the uint64 stats.freed and then
tests `stats.freed < 0`, which is never true; gcc drops the test (no clamp in the stock x86_64 binary). Seen in the
many-disks rerun on VM 109 (many-disks-stability/STATUS.md, phase1-109-pw2): checkfs -c on mounted volumes that were
still busy printed 18446744073709542227 (= -9389), -1008, -351 and -1832 "blocks could be freed". With
BFS_FIX_BITMAP_ERRORS (checkfs without -c) the nonzero count also makes it write the check bitmap back when there is
nothing to free.

## Duplicate check (2026-12-18)
RenkuOS open and merged PRs: none (#1511 and #1512 touch CheckVisitor.cpp, not this line). main: same code.
Haiku (haiku/haiku master), R5OS (haiku/ tree) and air/OS (airos-works/haiku master): same code.

## Build (x86_64, VirtualBox VM, gcc 15.3)
Source md5 132d291a1ba5a0bf584ef791a0291646. bfs add-on fix 27bf9b2c..., stock 83642875...
WriteBackCheckBitmap(): the fix has `cmovns` (the clamp), stock has none.

## To do before a PR
- Reproduce stock vs fix on VM 108: checkfs -c on a mounted BFS volume while files are written and deleted
  (negative count expected on stock, 0 with the fix), and checkfs/unmount/checkfs on a quiet volume (same counts
  as stock).
- Same on VM 109 (x86_gcc2 build of the add-on, plus the x86 secondary if built there).
- verifyload, completeness review (BFSAddOn.cpp and bfs_shell print it; fsck repair path), REVIEW.md check,
  PR.md with revert plan.
- Separate, still open: why the volumes stay busy after the load (many-disks-stability).

## Parked (2026-12-18): the cause is #1495; the clamp would hide it
The check holds the journal lock and the allocator lock from StartBitmapPass() to StopChecking(), so the volume
cannot change during the check (my first guess was wrong). A negative count with 0 missing blocks means the
super block's used_blocks is lower than the bitmap: the drift after aborted transactions that our open #1495
(bfs-abort-used-blocks) fixes, and whose PR text already names this checkfs symptom. The rerun build did not
contain #1495. Clamping to 0 would make checkfs print 0 and hide that drift, so this patch is not going forward
as is. If anything, checkfs should print the difference signed (or say "used blocks count is off by N") and a
repair run should correct used_blocks; decide after #1495 merges. The VM test queued for it is cancelled.

CLOSED 2026-12-25, do not submit: bfs-reset's branch bfs-check-pending-frees fixes the unsigned count, together with an early log flush. This change alone would make a repair be skipped after a shared run was freed.
