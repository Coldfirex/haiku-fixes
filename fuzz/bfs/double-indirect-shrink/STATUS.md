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

## Second bug: leaked second-level arrays (pre-existing)
Level 0 of _FreeStaticStreamArray() clears the entry of a second-level array
whose runs were all freed, but never freed the array's own blocks (2 blocks
with 2 KiB blocks). Stock: frag 1500 leaves 6, then shrink to 1 MiB 8
blocks to be freed. With fix V alone it got worse (158 after frag 1500, the
stress's cycle 2: 1212), because growth returns to the trimmed position and
allocates the next array again for every append's preallocation. An earlier
"no leak" check with frag 400 was invalid: that file never left the
indirect range (1036 runs fit with 2 KiB blocks: 12 direct + 4 x 256).

## Fix
Branch bfs-double-indirect-shrink (on d2b9176d6e), two commits: a8d923773e
frees an array that only held freed runs; 0e29afcd76 lowers max to a freed
run's start. Inode.cpp only, +11 -2.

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

## Tests with both commits (VM 109 x86 gcc2, bfs e60dcd42)
- Leak sweep, frag 1200/1500/2000/3000 x 4 KiB, then shrink to 1 MiB:
  0 blocks to be freed every time.
- shrinkstress.c + sstress.sh (append/cut/fsync over 6 files, every cycle
  unmount + remount + verify every byte + checkfs): 30 cycles running.
- WITHDRAWN (2026-12-15): "stock bfs under sstress wedged the VM, twice". The
  VM never hung and the stress never ran: hw2.sh passed a ~ that my PC had
  expanded, took the missing log for a dead VM and reset it. hw2.sh is fixed
  (only a VM that does not answer ssh counts). Stock bfs under sstress is not
  tested yet.
- x86_64 VM 108 (bfs 4005863d, stock kernel): leak sweep 0 at all 4 sizes.
- sstress with V+W loses data after a remount, checkfs clean: 2 KiB blocks,
  VM 108: 1210 bytes in 4 files at cycle 3, same bytes in 2 runs; 1 KiB, VM
  109: 293 bytes at cycle 11, same in 2 runs. Suspect, fix under test
  (branch bfs-file-map-unaligned): bfs_get_file_map() rounds up Size() -
  offset instead of Size(), so an extent that starts at an unaligned offset
  ends past the last block. 3 of the 5 lost ranges have the length this
  predicts (120, 192, 294); the other two (7, 896) are not explained yet.
- Files kept below the double indirect range (SS_MAX): no bad bytes, but a
  few "PageWriteWrapper: Failed to write page: General system error" on both
  VMs. Not looked at yet.

## Other notes
- My open PR #1361 (free_vnode lends a reference): the unmount panic here is
  a second trigger (plain unmount, pages left dirty by failed write-back).
- fsync() returns B_OK although the write-back failed: not looked at yet.
- VM clock jumps 6 h between resets (RTC local/UTC): jam then skips changed
  files; delete the objects before rebuilding.

## Prior art: air/OS fixed V and W first (found 2026-12-15)
airos-works/haiku cff4bc8ce5 (jmgasper, 2026-11-27, their #220), ported to
R5OS under distro/kernel (MIT snippet headers). Same approach as V + W; ours
was written before we looked. The PR has to name it under "Other systems".
It also fixes two things we do not have:
- Y: Inode::_GrowStream() never adds the run it shortened when the first run
  that enters the double indirect range is not a multiple of the range's run
  length (1/2 KiB blocks): blocks leak and later writes fail. Our tree reads
  the same; not reproduced here yet (our stress never hit it).
- NeedsTrimming() rounds to the range's run size (avoids empty transactions).
Their test: src/tests/add-ons/kernel/file_systems/bfs/bfs_double_indirect_test.c.
To decide: port their commit (credit, Ported-from) or keep ours and add Y.
Also to check: air/OS 909f62ea84, eff77cb5b5 (#225, growing writes),
d7d74d7f1b (fsync durable); R5OS PR #5512 against our fuzzing branches.

## Decision (2026-12-15): submit a port of air/OS cff4bc8ce5, not V + W
Branch bfs-double-indirect-port 6ff1a2c270 (Inode.cpp only, Ported-from
trailers); bfs-double-indirect-shrink is superseded.
Y reproduced in bfs_shell (odd2.sh: 5-block holes, then one 24 MB file), 2 KiB
blocks: stock and V+W+X stop at 9699328 bytes with B_BAD_DATA; with the port
24000000 bytes, read back equal, checkfs clean. The 1 KiB runs filled the
volume on every build and show nothing.
bfs_shell fix20 (all branches, port, X): regress, replays, init matrix OK.
Stress results above this line are for V + W. Crash rounds (crash109.sh) and
the soak with port + X are running on VM 109.

## More triggers for the #1361 panic ("node wasn't used!", 2026-12-15)
#1361 was found with unmount -f. Two more ways to reach it, both with pages
left modified by failed writes: plain unmount after the stale double indirect
range (here, logs/ss108nightly.txt in file-map-unaligned), and a USB disk
pulled during writes (headless-boot, 3 of 4 tries, vnode undertaker). Both go
through the fsync in free_vnode(), which #1361 covers by reading; not tested
with it yet. Watch its snooze loop if an I/O request never completes.
headless-boot was asked to retest the USB case with #1361.

## Crash rounds, VM 109 scratch disk (port + X, bfs 659a6383, 2026-12-15)
Hard reset during the stress, then mount, compare every synced byte, checkfs.
- Rounds 1-6 counted fsync() as synced: all files missing in rounds 1-4, files
  30-40 % short in round 6. checkfs clean. This is the known fsync() bug (the
  journal is not committed; hf bfs-fsync-durable/, not submitted; air/OS
  d7d74d7f1b fixes it too), not these patches.
- From round 7 the tool calls sync(): rounds 7 and 8 had 0 bad bytes, checkfs
  clean. Files stay near 2 MB there, so crashG.sh grows them into the double
  indirect range first (queued).

Results with port + X (bfs 659a6383, VM 109):
- crash rounds 7-12 with sync(): 33.8 MB synced, 0 bad, checkfs clean in all.
- soak, new seeds: 40 cycles each at 1, 2 and 4 KiB blocks: 120 of 120 clean.
- crashG.sh (files grown into the double indirect range first): running.
- crashG.sh: 12 of 12 rounds, 573 MB synced, 0 bad, checkfs clean. The eight
  rounds with 1 and 2 KiB blocks had 2145-7120 double indirect runs, the four
  with 4 KiB had none.
- Y in the kernel (oddk.sh, VM 109, 64 MiB image, 2 KiB blocks, odd holes):
  nightly hrev60072+2732: write() fails at 9764864 bytes with "File too
  large", then unmount panics ("node wasn't used!", logs/oddnightly.txt);
  with the port 20971520 bytes written and equal, checkfs clean.
Still open: x86_64 in the kernel (VM 108 is booked by others), reviews, PRs.
VM 109 is rolled back to the nightly since 10:00; snapshot tclaude kept.
USB case retested by headless-boot (2026-12-15, VM 108 x86_64, main c95e3026c6
+ #1361 + their BFS journal branch + an IOSchedulerSimple fix): 5 unplugs
during a copy, no "node wasn't used!" panic (3 of 4 unplugs without #1361). One
backtrace during the 5th: undertaker in free_vnode -> bfs_fsync ->
VMCache::WriteModified -> PageWriteWrapper::Done -> dprintf, not in the
snooze(1000) loop. Limits: three changes together, 64-bit only. Unmounting the
pulled disk had not returned after 150 s; cause open, headless-boot checks.
