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
