# bfs-put-vnode-journal-wait: BFS journal deadlock under low memory (3 commits, not tested yet)

Branch (local) on main c639abb951: vfs (removed nodes go to the undertaker), bfs (no trim when memory is low, only try the journal),
bfs (truncate() trims a file nobody has open). Diagnosis: IN-PROGRESS.md. Haiku, air/OS and R5OS have the same bfs_put_vnode() code.
## Review 1 (renkuos-code-reviewer, first version with only the bfs_put_vnode() change)
- Blocker, confirmed: free_unused_vnodes() writes a node back without marking it busy; if it is removed meanwhile, bfs_remove_vnode() runs in
  the low resource manager and waits for the journal. Fixed by the vfs commit.
- Confirmed: with the low memory check, a file grown by truncate() keeps its preallocated blocks (up to 1/16 of its size) for long. Fixed by
  the third commit.
- Open, not shown to hang: if memory runs out after the check, trimming itself can wait for pages with the journal held.
- To check (bfs-reset): undertaker waiting for the journal during unmount; write_stat() trim against an open() of the same file.
## Tests
jdl-108.sh (VM 108, x86_64): base = main + vnode-table-no-wait + #2183, fix = + these 3 commits, 2 runs each of 40 rounds. Queued.

## First pair on VM 108 (x86_64, jdl-108.sh, 2026-12-26 08:27 to 09:50): freeze NOT reproduced
40 rounds each: growing writes, thousands of files grown with truncate(), directories, and stress-ng taking all memory but 40 MB.
| build | rounds | freeze | failed disk I/O | checkfs -c /boot after |
|---|---|---|---|---|
| without the fix (kernel f8e2efed, bfs 9f6f2c1f) | 40 | no | 0 | exit 0, 0 not allocated, 0 already set |
| with the fix (kernel d1536f4c, bfs 6401bce7) | 40 | no | 0 | exit 0, 0 not allocated, 0 already set |
This shows no harm from the fix, but does not prove it: the build without the fix did not freeze either. The only freeze so far is
the one on the laptop (seen in KDL). Second pair running. Next: jdf-108.sh, the same A/B with a test-only change in both builds that
makes a growing write hold the journal under low memory until bfs_put_vnode() wants to trim a node.

## Second pair on VM 108 (x86_64, 2026-12-26 09:50 to 11:07): again no freeze
40 rounds each, both builds: no freeze, 0 failed disk I/O, lowest free memory 4 MB (without the fix) and 10 MB (with it), about 280,000
files grown with truncate() per build with 0 errors and 0 wrong sizes, checkfs exit 0 with 0/0. Forced timing runs: jdf-108.sh (x86_64)
and jdf-109.sh (32-bit).

## REPRODUCED on 32-bit with a test-only change, and the fix gets through it (VM 109, x86_gcc2h, jde-109.sh, 2026-12-26 13:10 to 13:37)
Forced timing alone (jdf) did not freeze either build: the load left 20 to 40 MB free, so the write never waited for memory. The test-only
change in both builds now also makes the write, with the journal held, reserve more pages than there are (free + 512 MB).
| build | result |
|---|---|
| without the fix (bfs ae8a88ed) | frozen for good at the first forced write, about 1 min in. KDL below |
| with the fix (bfs c9dbd1ff) | the write waited 78 s, the OOM killer ended one stress-ng --vm process, the write went on, the 10 min load ended normally |
KDL without the fix, the same two sides as on the laptop:
- thread 12 "low resource manager": free_unused_vnodes -> dec_vnode_ref_count -> free_vnode -> bfs_put_vnode -> Transaction::Start ->
  Journal::Lock, waits for the mutex "bfs journal"
- its holder, thread 421 (stress-ng hdd): bfs_write -> Inode::WriteAt -> reserve_pages, waits for pages
- waiting for the same journal: 420, 419, 422, 407 (tgrow), 92, 406 (bash)
checkfs after the reset: exit 0, 0 not allocated, 0 already set.
With 128 MB instead of 512 MB both builds got through: without the fix by freeing cached files (up to 17.6 s, the OOM killer never ran),
with it after 77 s through the OOM killer.
Open: the write waits long with the fix too (77 and 78 s until the OOM killer ran). x86_64 without the fix recovered at 512 MB (16 to 74 s).
Running: both architectures with 1 GB (jdh-108.sh, jdh-109.sh).

## 2026-12-26 13:50: a simpler fix replaces the three commits (branch vnode-low-memory-undertaker, one commit, vfs.cpp only)
/code-review and the code reviewer agreed that the freeze is closed by the three commits, but found side effects:
- bfs_put_vnode() skips the trim whenever the journal is busy or memory is low, also at unmount, so blocks stay allocated on disk
- a file that is only open for reading keeps what truncate() preallocated
- is_memory_low() can change right after it was asked, and leaves out low address space
- already on main: the low resource manager can also wait for an inode lock in WriteModified() -> bfs_io(), whose holder waits for pages
  (attribute creation; found by reading, not reproduced)
New fix: the low resource manager no longer frees vnodes itself. It wakes the vnode undertaker with the level it wants and waits for it for
1 s at most. If the undertaker gets stuck, the other handlers and the OOM killer still run. This covers every file system and the inode lock
case, and BFS stays as it is. The old branch is kept for comparison only.
The undertaker came from Haiku in 2026-08 (bc46fb3e9a).
Next: A/B with the test-only trigger and 1 GB (jdk-108.sh, jdk-109.sh), then reviews of the new commit, a soak, and the laptop.

## 2026-12-26 14:00: the undertaker version was not good enough either, now a thread of its own (branch vnode-free-thread)
vnode-low-memory-undertaker was reviewed twice and never built or run. Findings, all avoided by the new version:
- removed nodes had to wait behind a whole low memory pass (disk space back late, unmount says busy)
- waiting 1 s at most let the OOM killer run while a slow disk was still freeing vnodes
- the undertaker asked for the current level again, which could reset the level a waiting thread had just forced
- a notification of an earlier pass ended the wait too early
New version: thread "unused vnode freer" does the pass with the level it is given. The low resource manager waits for its own request as long
as vnodes are being freed, and goes on after 5 s without any. It does not wait again for the same stuck vnode.
Tests: jdm-108.sh and jdm-109.sh (1 GB, test-only trigger) instead of jdk-*. Both reviews run on this version.
Follow-up found by reading (on main, not reproduced): block_cache::_LowMemoryHandler() waits for the cache lock, whose holder can wait for
pages in NewBlock(): the same kind of freeze with another trigger.

## 2026-12-26 15:20: DRAFT PR #2249 (branch vnode-free-thread, 81889e5556, rebased on main c206f3bf17, same patch as tested)
1 GB runs with the test-only trigger, checkfs -c /boot exit 0 with 0 not allocated and 0 already set after each:
| run | without a fix | first fix (three commits) | #2249 |
|---|---|---|---|
| x86_gcc2h jdh-109 | frozen | got through, 84 s, OOM killer ended stress-ng | - |
| x86_gcc2h jdm-109 | frozen | - | got through, 190 s, no OOM kill |
| x86_64 jdm-108 | got through one (63 s), then frozen | - | got through three (30, 57, 181 s), OOM killer ended stress-ng |
512 MB: x86_gcc2h without a fix frozen, with the first fix 78 s; x86_64 got through with and without the first fix (17 to 79 s).
KDL in every frozen run: low resource manager and a BFS write waiting for each other over the mutex "bfs journal".
Reviews of the version before the last small change (the progress count is now only the new thread's own): code reviewer no blockers, 3 nits,
all fixed. /code-review: the shared count (fixed) and a large modified file on a slow disk (known limit in the PR, to be tested).
To do before ready: soak without the trigger on both architectures, the large file on a slow disk, the laptop run when the user is back,
renkuos-pr-review, ponytail audit, REVIEW.md pass, CI.

## 2026-12-26 15:45: Final review of #2249 (81889e5556, code reviewer incl. REVIEW.md pass, ponytail audit, related PRs): no blockers
- No duplicate; no conflict in meaning with #1916, #2232, #2076, #1770.
- PR text corrected: "covers the other ways" was too broad; the new thread can also be the holder of the block cache lock (follow-up below);
  priority change named; link to the test-only patch (evidence/test-trigger.diff, load in evidence/freeze-load.sh and tgrow.c).
- Left as is: sStuck and the local "done" could be folded into the counters. Same behaviour, and the soak runs with this code.
- Soak without the trigger, base vs fix, 40 rounds + 6 x a 1.5 GB new file right before memory runs short, OOM kills counted: 32-bit running
  (sfk-109.sh, base 4281), 64-bit next (sfk-108.sh).

## Block cache follow-up, read in detail 2026-12-26 (nothing run, never seen in practice)
- Allocate() and NewBlock() allocate with flags 0 under cache->lock and can wait for pages; _LowMemoryHandler() waits for that lock.
- The handler also shrinks the block hash table with malloc() under the lock: the same pattern as the vnode table in #2232.
- A permanent hang also needs no clean pages, no usable swap and modified pages that can't be written.
- Not fixed in Haiku, air/OS or R5OS; no RenkuOS PR covers it.
- Separate: unmounting can free a cache while its low memory handler still runs. air/OS fixed that in 12119712fd; port or own fix: ask the user.

## 2026-12-26: #2249 is now 5977ed638d (own thread, progress = nodes the thread itself went through)
- A request that nobody waits for any more is withdrawn if the thread has not started it. sStuck is gone.
- Reviews: code reviewer (3 rounds) no blockers; /code-review findings fixed or listed as a known limit; another session read 81889e5556 and the
  change to 5977ed638d: no findings. dupcheck: no duplicate.
- The results in the table above are from the version before this one. The freeze tests are repeated with this one (jdn-108.sh, jdn-109.sh) after
  the soaks (sfk-108.sh, sfk-109.sh). Queued, not run yet.

## 2026-12-26: soak without the trigger, both architectures: no harm found
Same patch as #2249 at 5977ed638d (built as 55b5a44c83 on the older base, identical patch id). Base = main + #2232 + #2183, fix = the same + #2249.
One run per build, 40 rounds of about 1 min, then six 1.5 GB files written right before memory runs short. Fix ran second each time.
| arch | build | rounds | rounds under 50 MB free | lowest free | files grown, errors / wrong size | 6 large files | OOM kills | failed I/O | checkfs -c /boot |
|---|---|---|---|---|---|---|---|---|---|
| x86_64 (VM 108, SSD) | base cad4a1ac | 40 | 24 | 2 MB | 137,512, 0 / 0 | 125 to 130 s | 0 | 0 | exit 0, 0 / 0 |
| x86_64 | fix 545ac040 | 40 | 33 | 7 MB | 245,856, 0 / 0 | 112 to 121 s | 0 | 0 | exit 0, 0 / 0 |
| x86_gcc2h (VM 109, hard disk) | base 43b5499e | 40 | 30 | 0 MB | 100,788, 0 / 0 | 136 to 151 s | 0 | 0 | exit 0, 0 / 0 |
| x86_gcc2h | fix 12e28066 | 40 | 30 | 2 MB | 113,484, 0 / 0 | 128 to 142 s | 0 | 0 | exit 0, 0 / 0 |
- No freeze or panic in any run, base included, so this shows no harm but doesn't prove the fix. The trigger runs (jdn-*) do that, still to run.
- Not a speed claim: one run each, always in the same order.
- The large file at low memory didn't cause extra OOM kills on these disks. A slower disk (laptop USB) is still untested.

## 2026-12-26: freeze test repeated with the current version (jdn-108, x86_64, bfs 72843a4c, same trigger)
- With the fix, 2 of 2 runs finished. Shortages: 140 and 255 s, then 41 and 256 s; both long ones ended when the OOM killer stopped a stress-ng process.
  checkfs -c /boot after both: exit 0, 0 not allocated, 0 already set. No wrong or failed file (tgrow).
- Without the fix: frozen in its only run, at the second shortage. KDL: BFS journal held by the thread that waits in reserve_pages(), low resource thread waits for it in
  Transaction::Start() <- bfs_put_vnode() <- free_vnode(). Same as before.
- x86_gcc2h (jdn-109, bfs 81c342d8): without the fix frozen at the first shortage, same lock and same two threads. With it 2 of 2 runs finished: one shortage each, 142 and
  291 s, ended with OOM kills. checkfs -c /boot after all three: exit 0, 0 not allocated, 0 already set. Output: evidence/jdn-x86_64, evidence/jdn-x86_gcc2h.
- Before ready: a very large modified file on a slow USB disk, and a laptop run (both need the user).

## Laptop run (2026-12-27), result in PR #2249
- XPS 15 9560, main 215231864f with #2249 (5977ed638d), #2271, #2272, #2273, #2287, #2351: files on /boot grown 399,804 times with 0 to 15 MB free, none failed; no freeze, no panic, checkfs clean.
  No test-only change in the kernel and no run without the fix, so it only shows no harm.
- A first laptop run the same day had the superseded branch bfs-put-vnode-journal-wait instead of the PR's commit. It says nothing about #2249 and is not used.
- DruSatori (2026-12-27): code sound; wants the slow disk run and the hardware run. Left: large modified file on a slow disk with memory short; spawn/resume errors of the new thread checked like those of the vnode undertaker.

## 2026-12-28 and 29: very large modified file on a slow disk, both architectures (evidence/slow-disk)
Virtual disk limited to 5 MB/s of writes, after a burst at 200 MB/s. A 600 MB file is written and closed during the burst, so nearly all of it is still in memory. Then nearly all
memory is taken for 200 s. Order: without, with, with, without the fix; 3 rounds each.
- Test-only: the page writer leaves files above 100,000 pages alone. Otherwise it writes the file back first and the VFS never gets the case. An earlier run without that didn't reach
  the case and is not used. A round only counts when the log shows the VFS writing back the file with all 153,600 pages; all 12 did.
- Without: the VFS handler blocked the low resource manager for 94 to 102 s (6 of 6). With: it went on after 10 s (6 of 6), while the write went on for 92 to 98 s.
- OOM kills 0, contents right, failed I/O 0, checkfs -c /boot exit 0 and 0 / 0 in all runs.
- Not better with the fix: other commands (true, ls, mkdir, rmdir) waited up to 93 to 98 s in 5 of 6 rounds (16 s in one), without it 94 to 102 s. What they wait for is not known yet.
- "CASE REACHED ... (N times)" in round 1 also counts the log lines of the boots before; it was once per round.
- x86_gcc2h (2026-12-29, same order and script, 12 of 12 rounds reached): without, the handler blocked for 91 to 102 s (6 of 6); with, it went on after 10 s (6 of 6), the write for 90 to 109 s.
  Longest wait of other commands: without 91 to 102 s (8 s in one round), with 91 to 109 s. OOM kills 0, contents right, failed I/O 0, checkfs clean.

## 2026-12-29: laptop went down, cause unknown, PR stays a draft
x86_64 laptop, main bec45c8f90 with #2272, #2383, #2249, #2382, #2351, #2287, #1853 and a log line for tests. About 5 minutes into the ntfs low memory test (image file on the NVMe disk), it stopped answering on the
network. Not known: which change, an older bug, or the disk. Next: the log and the kernel debugger output, when somebody is at the machine.

## 2026-12-29: laptop crash was not this change; PR ready for review
The panic was an old ntfs bug (SMAP violation in ntfs_attr_pwrite() when memory is low), reproduced on the unmodified nightly in a VM. More in IN-PROGRESS.md, branch ntfs-user-buffer-io.
#2249 (5fbe0f4353) was marked ready and DruSatori asked to look again. 5fbe0f4353 only splits the check for spawn and resume errors compared with 5977ed638d, which ran on the laptop. dupcheck: no duplicate.

## 2026-12-30: #2249 merged as 5abe569346 by KevinAdams05
One limit stays: other commands still wait for minutes while a huge file is written back to a slow disk; the cause is not known.
