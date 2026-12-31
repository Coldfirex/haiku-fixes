# fat: fsync deadlocks on a nested read lock of the node

Status: READY, RenkuOS PR #2625 (branch fat-fsync-no-nested-read, 6c4e3a2b6a), waiting for 2 approvals. All tests and reviews done.

## Found
2026-12-18 16:17, VM 109 (x86_gcc2, spinning disk), light FAT soak, control build (main 1bc93cc89c + #1615 +
#1657 + block cache fix v2), stress-ng 0.21.04 `--filerace 2 --unlink 1` on a 4 GiB FAT32 volume. The phase never
ended; all threads waiting, no CPU use. Stacks (evidence/kdl-109-x86_gcc2-2026-12-18.txt): thread 433 fsync()
-> _dosfs_fsync() -> VMCache::WriteModified() -> ... -> dosfs_io() -> _rw_lock_read_lock() -> rw_lock_wait();
threads 450 and 472 dosfs_wstat() waiting for the write lock; the page writer in dosfs_io() waiting for a read
lock; lookups (dosfs_access, dosfs_rstat) and dosfs_unlink/dosfs_rename queued behind.

## Cause
_dosfs_fsync() takes a ReadLocker on the node, then file_cache_sync() writes the pages through dosfs_io(),
which read-locks the node again for each write. rw_lock gives waiting writers priority: once a writer waits, the
second read lock by the same thread blocks, and the writer waits for the first one. The kernel's
_rw_lock_read_lock() says so: "If we hold a read lock already, but some other thread is waiting for a write
lock, then trying to read-lock again will deadlock."

## Fix
Call file_cache_sync() before taking the read lock (sync_clusters() for directories stays under it). Callers:
dosfs_fsync() (no node lock), dosfs_release_vnode() and dosfs_wstat() (write lock: nested read is allowed for
the write holder), dosfs_create() (the directory is locked, not the file) and dosfs_write() (unlocked).
vn_fsync_buf() avoids the same problem with v_sync (dosfs_io() then returns B_UNSUPPORTED).

## Duplicate check (2026-12-18)
RenkuOS PRs: none (#1466 touches dosfs_mkdir only). Upstream Haiku master, R5OS (haiku/ and distro/kernel/) and
air/OS: same code.

## Standard / other systems
POSIX fsync() must not deadlock against other file operations. FreeBSD msdosfs_fsync() runs with the vnode lock
held but writes the buffers itself (no second lock); Linux fat_file_fsync() -> generic_file_fsync() takes no
inode lock while writing pages back (file_write_and_wait_range()).

## Left
Build; test x86_64 + 32-bit (light FAT soak, filerace phase); REVIEW.md; completeness review.

## Seen again on x86_64, 2026-12-20 (VM 108, light FAT soak, main + #1593 + #1615 + block cache v3)
Both runs hung in the filerace phase, rwlock dump of the node: "fat vnode", 1 active reader, waiting 514/w 485/r 51/r
(page writer) 552/r (sync). Same shape as Found (stress-ng stacks not captured). Evidence:
../submitted/block-cache-unused-write-assert/evidence/ab-main1593-1615-v3-fatlite-108-x86_64-2026-12-20.txt. The fix
(9e7cf15944, cherry-picked as 588e635604/43bd9ae469) is in both kernels of the next light-soak A/B (bfz on VM 108).

## 2026-12-20: first runs with the fix (VM 108 bfz, laptop)
No fsync hang, but every light-soak run ended early in the FAT double-free panic (base 3 min, fix 6 min, laptop
about 2 min), so this is not yet evidence. Rerun with the double-free fix stacked. See
../submitted/block-cache-unused-write-assert/STATUS.md.

## 2026-12-31: seen again on x86_64 and x86_gcc2, now with a quick test
The retest of #2434 used a new test, growrace: 6 programs write, resize, truncate and fsync the same 4 files on a FAT32
image and are killed at random. On both architectures everything on the volume stopped within seconds of the start, no
panic. Evidence: evidence/kdl-g6vm-both-2026-12-31.txt.
- x86_64: node lock with 1 active reader, waiting 516/w 518/r and five more readers. 518 is in fsync() ->
  _dosfs_fsync() -> WriteModified() -> dosfs_io() -> read lock; 516 is dosfs_write() asking for the write lock.
- x86_gcc2: same shape (444/w, 445/r = the fsync); a writer to another file waits for the page writer, which waits for
  the same node lock.
That build had #2434's FAT files; its change does not touch _dosfs_fsync() or dosfs_io(). Whether main alone hangs with
growrace is the first step of the running test: main must hang, main + fix must pass, #2434 + fix must pass.
Review 2026-12-31 (renkuos-code-reviewer, opus, of 5c42933d89): no blockers. Its one wording note is fixed (commit
message, comment above _dosfs_fsync()); code unchanged since, so the running builds test the same code.

Separate bug seen by that review, by reading only, not reproduced, not part of this fix: _dosfs_fsync() computes the
first FAT sector as pm_fatblk / pm_BytesPerSec, but pm_fatblk is a block number, not a byte offset. The flushed range
starts near sector 0 and misses the last sectors of the last FAT copy (as many as there are reserved sectors). Should
be BLOCK_TO_SECTOR(). Duplicate check and test still to do.

## 2026-12-31: test changed
growrace alone cannot judge this fix: it also cuts files, and main does not finish it for other reasons. The test for
this fix is now syncrace (tests/syncrace.c): 6 programs only write and fsync the same 4 files. Same three steps: main
must hang with the lock state above, main + fix must finish 900 s, #2434 + fix must finish the full #2434 test.

## Results 2026-12-31
- x86_64 (G6 VM, build 4859 + main's FAT driver): syncrace stuck in the first second. Thread 379 _dosfs_fsync() ->
  file_cache_sync() -> dosfs_io() waits for a read lock, 382 dosfs_write() waits for the write lock.
- x86_64 with only the fix: 900 s, 2731 kills, contents right; after mounting again the files were only listed, not compared.
- x86_gcc2 with only the fix: growrace 900 s, 1048 kills, good. syncrace on main and with the fix: running.

## Second commit, 2026-12-31 (6c4e3a2b6a)
On a volume mounted with op sync, fsync() could fail with B_BAD_VALUE when another program cut the file at that
moment. dosfs_write_pages() now reports a short write; vn_fsync_buf() still gets the error (it repeats until no page is
left). Test: tests/cutsync.c, run by tests/cutrun.sh with `op_sync_mode 2` in the driver's settings file.
- Reviews (renkuos-code-reviewer, opus): first version could have made vn_fsync_buf() repeat for ever; corrected,
  re-reviewed, no blockers. /code-review high on both commits: no important findings.
- The vn_fsync_buf() case was checked by reading only.
- Results so far:
  - syncrace, x86_gcc2: main stuck after 1 s (stacks in evidence); first commit 900 s, 2763 kills, contents right.
  - cutsync, op sync, x86_64: main stuck in the deadlock; first commit 300 s, 52398 fsync() calls, 7 failed (Invalid
    Argument); both commits 600 s, 96311 calls, 0 failed.
  - syncrace, laptop (x86_64, NVMe), both commits + #2056: 900 s, 2927 kills, contents right.
- Test script mistake: mkfs leaves an image file registered as a disk. A new image file of the same name is then not
  the one that gets used, and the mount fails ("Invalid Argument"). cutrun.sh now unregisters it first
  (`diskimage unregister`). Not related to this fix.
  - cutsync, op sync, x86_gcc2: main stuck; first commit 300 s, 65279 calls, 9 failed (Invalid Argument).
  - both commits, x86_64: cutsync without op sync 300 s, 29677 calls, 0 failed; syncrace 600 s with op sync (1820 kills)
    and without (1808 kills), contents right, no panics.
  - laptop, both commits + #2056: cutsync with op sync 300 s, 588381 calls, 0 failed; low memory test 2 x 10 min (lowest
    free 4 and 1 MB), 5352 files right, also after mounting again; fsck.fat no errors; no panics.
- Correction: until 16:34 cutrun.sh and syncrun.sh only listed the files after mounting again. cutrun.sh now compares
  the md5 of every file before and after; first used for the x86_gcc2 runs with both commits.
- x86_gcc2, both commits: cutsync 600 s with op sync (160246 calls) and 300 s without (34770), 0 failed; syncrace 600 s
  with op sync (1838 kills) and without (1843), contents right and md5 the same after mounting again; no panics.
