# Finding V: BFS double indirect range not shortened when a whole run is freed

Found 2026-12-15 while trying to reproduce finding T (frag.c in a BFS
image volume, VMs 108 + 109, nightly hrev60072+2732, built 2026-12-13).

## Symptom (stock bfs, both archs)
- frag.c 1500 x 4 KiB on a 2 KiB-block BFS image: tens of thousands of
  "PageWriteWrapper: Failed to write page ...: Bad data" (63100 in one
  run), but fsync() returns B_OK.
- unmount then panics: `acquire_vnode(..., 2206): node wasn't used!`
  (unmount -> free_vnode -> VMCache::WriteModified -> bfs_io ->
  acquire_vnode), x86_64 (logs/hw108b.txt) and x86 gcc2 (logs/hw109b.txt).
  That panic is what my open PR #1361 (free_vnode lends a reference) is
  about; here it is reached by a plain unmount because the write-back
  failures left the pages dirty.

## Cause (diagnostic builds logs/V.diff, logs/V2.diff; logs/hw108c.txt)
FindBlockRun(pos 4247552): double indirect index 0, current 1 = run 0.0.0
(base length 2), while max_double_indirect_range said 4767744 (512 KiB
past the indirect range). _FreeStaticStreamArray() lowers `max` only for a
run it keeps part of; a size at a run's start (always, with 4 KiB sizes and
4 KiB runs) frees the run but leaves max at the old (preallocated) end.
FindBlockRun()'s run length check then returns B_BAD_DATA for the zeroed
runs, and _GrowStream() continues from the stale end, leaving the hole.
_FreeStreamArray() (direct, indirect) already does `if (max > offset) max =
offset` for freed runs.

Not found: RenkuOS PRs (double indirect, FindBlockRun: none); Haiku master
has the same code (Inode.cpp _FreeStaticStreamArray, 2026-12-15 fetch).
Checked and dropped: a suspected leak of second-level arrays on shrink
(frag 400, truncate to 0, checkfs: 0 blocks could be freed).

## Fix
Branch bfs-double-indirect-shrink, 3559711b25 (on d2b9176d6e): a freed run
lowers max to its start. 7 lines, Inode.cpp only.

## Tests so far
- x86_64 VM 108, fixed bfs (+diagnostics), frag 1500: 0 write failures,
  0 bfsdbg lines, remount: 6144000 bytes all correct, fillers correct,
  checkfs clean before and after unmount (double indirect runs 464, was 1),
  unmount OK (logs/hw108fix.txt). 1 KiB blocks, 1000/3000/6000 x 1 KiB: OK.
- x86 gcc2 VM 109: (running)

## To do
32-bit result; heavy stress/soak (filerace, fsync-heavy, truncate/append
mixes at run boundaries, crash/reset during shrink, real scratch disk);
bfs_shell regress on VM 101; completeness review (siblings: _ShrinkStream,
_GrowStream continuing at max; checkfs does not notice zero runs inside the
range: separate?); REVIEW.md; PR draft; note second trigger on #1361.
