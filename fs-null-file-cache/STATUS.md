# File systems: a file cache that can't be created (branch fs-null-file-cache, on main c206f3bf17)

**#2271 (iso9660) merged 2026-12-30 as 48171a5997.** #2272 (ntfs) is open, so this folder stays here until it merges.

State 2026-12-26: tested on x86_64, reviews done. 32-bit and nfs4 not run yet. DRAFT PRs, one per file system: #2271 iso9660 (615dbe4e88), #2272 ntfs (0672ab4368, same code as below). nfs4: no PR until run against a server.

| commit | change |
|---|---|
| 615dbe4e88 | iso9660: return an error; free the node and its names |
| e899c8d6a5 | ntfs: let the VFS free a node that is already published; try to remove the new file again |
| 103f30644f | ntfs: allocate the cookie before the file is created (found by reading) |
| 48cbf70362 | nfs4: delete the inode; release the open state, which closes the file on the server |

- exfat: left out until #1309 is merged. udf: separate, later.
- Review (completeness, REVIEW.md, ponytail): no blockers. ntfs: no path found that removes anything but the new file (volume lock held
  throughout, creating an existing name fails). Fixed after it: nfs4 open state when the inode is missing, a wrong reason in the nfs4 message,
  the unchecked result of ntfs_fuse_rm().
- Seen, not fixed: iso9660 fs_walk() leaks the names of the matching record; nfs4 Inode::CreateInode() leaks the inode on three other errors.
- Still missing: 32-bit, nfs4 (needs a server), dupcheck.
- Build: all of them compile on x86_64, no new warnings.
- /code-review medium: one finding, nfs4 leaves the new empty file on the server when the create fails. Correct, and kept on purpose: the file can
  only be removed by name, and another client may have put a different file there by then. Known limit for the PR text.

## 2026-12-26, x86_64 (VBox VM, main c206f3bf17, kernel where file caches fail by thread name: evidence/test-fail-cache.diff, failcache.c)
| | without the fixes | with the fixes |
|---|---|---|
| iso9660, read a file without a cache | kernel panic: page fault at 0x0 in file_cache_read() | open() returns B_NO_MEMORY |
| ntfs, create a file | fails, but the empty file stays on the disk every time (more than 200 tries) and the volume can't be unmounted any more | fails, no file left, unmounts |
| ntfs, files after a new mount | not reached | contents and list correct |
Every check passed with the fixes, and none of the steps left a volume busy. Files that already had a cache were not affected.
The unfixed ntfs build did not panic here; the use after free of the published node showed only as the busy volume.
First try: the build without the fixes was not installed after the one with them (loaded files checked, runs not counted). Cause not known; the
install took 5 s in the rerun, so a slow install is unlikely.

## 2026-12-26: self-review of drafts #2271 and #2272 (both current heads, incl. REVIEW.md): no blockers
- Size 11 and 27 lines, trailers complete, merge with main clean. dupcheck: only shared function names in BFS PRs, no duplicate.
- #2243 and #1898 (nfs4, others' PRs) fix other things; the nfs4 commit merges cleanly with both.
- ntfs: remove_vnode() + put_vnode() run with the volume lock held. The hook gets reenter = true from put_vnode() and doesn't lock again.
- Not tested: iso9660 file with several extents, a failing cookie allocation in ntfs.
- To do before ready: 32-bit (fst-109.sh, queued), CI builds and boots.

## 2026-12-26: 32-bit (x86_gcc2h, VM 109), same code as the PR heads
- iso9660: without the fix the same panic (page fault at 0x0 in file_cache_read()); with it 13 of 13 checks passed.
- ntfs: without the fix 16 checks failed (files stay after a failed create, volume can't be unmounted); with it 36 of 36 passed.
- Before ready: a stress run with memory short (iso9660, ntfs; REVIEW.md section 3), and real hardware for ntfs (write path, section 4). CI: all 7 pass on both.

## 2026-12-27: stress run with 1 to 2 MB of memory free (x86_64, VBox, no test-only change; evidence/stress-low-memory*)
- iso9660 and ntfs, six rounds each, new mount per round, three readers that compare 1,806 files, a lister, for ntfs a writer too. With the fixes and on the
  stock nightly 4281: all contents right, all unmounts fine, no panic. #2271 (iso9660) marked ready for review.
- Open for ntfs: the writer got 35 writes done with the fix and 607 on the nightly. Different kernels and base, and heavy swapping. Comparison of the same
  source with and without the fix, with normal and low memory, queued (isn3). #2272 stays a draft until then; real hardware also missing.
- mkfs -t ntfs failed once with "Bad data" on a new 700 MB image, not again with the same size. Cause not known.
- isn3, 2026-12-27 02:23-03:29, ntfs, same source without and with the fix (evidence/ntfs-low-memory-*): all contents right in all rounds, unmounts fine, no panic.
  Writes per round, enough memory: 974, 895, 1045 without, 846, 830, 1049 with. 1 to 2 MB free: 735, 1137, 168 without, 545, 397, 310 with. One run each, not conclusive.
  Round 5 without the fix is not comparable: `wc` of the listing program crashed (its code could not be read, out of memory) and hung on the crash dialog
  until I ended it, so the writer had less competition. Two refused writes with the fix, reason not logged. Repeat (isn4: fix, base, base, fix; logs both) queued.
- isn4, 2026-12-27 05:49-06:49, repeat in the order fix, base, base, fix (evidence/ntfs-low-memory-repeat.txt): all contents right in all 24 rounds, no panic, no crash.
  Writes, enough memory: 2,641 and 2,680 with, 2,498 and 2,972 without. 1 to 2 MB free: 2,185 and 1,414 with, 2,693 and 2,416 without.
  Over all three runs per build with little memory: about a third fewer writes on average with the fix. Not explained by the code (on success only the order of one
  small allocation changes) and the readers slowed down too in the slowest rounds, but not ruled out. To settle it: swap the add-on within one boot, many rounds.
  One more refused write with the fix, cp gave no error on the second try, reason unknown. To do before ready: real hardware.

## Laptop run (2026-12-27), result in the PR
- XPS 15 9560, main 215231864f with #2249, #2271, #2272, #2273, #2287, #2351: all passed, no panics, `checkfs -c /boot` clean. No test-only change in the kernel and no run without the fixes,
  so it only shows no harm. Left: the last reviews.

## 2026-12-28: third commit of #2272 (a node without a name when memory is short), now at 34588da076
- evidence/names-*: names-nmop.c is built as nmop. Same results on x86_64 (VBox) and x86_gcc2h (VM 109): 39 of 39 with all three commits, 19 of 39 with the first two. The earlier
  ntfs test again: 37 of 37. The tests of #2383: 39 of 39.
- All builds contained #2383, because a rename over an existing file panics without it. Whichever of the two is merged second needs a small change in fs_rename().
- The low memory and laptop runs are from before the third commit.
- /code-review high on 34588da076: no findings in this change.

## 2026-12-29: laptop run stopped, no result
The x86_64 laptop went down about 5 minutes into the ntfs low memory test, with one test kernel that contains #2272, #2383, #2249, #2382, #2351, #2287, and #1853. Cause not known yet. The PR stays a draft until it is (more in merged/bfs-put-vnode-journal-wait/STATUS.md).

## 2026-12-29: Haiku took the second commit
Haiku 66f5757a7f (2026-12-28, "Problem discovered via RenkuOS") allocates the cookie before the file is created, the same as our second commit. The first and third commit are not in Haiku. PR kept as it is; its text says so.

## 2026-12-29: cause of the laptop crash found
An old ntfs bug (SMAP violation in ntfs_attr_pwrite() when memory is low), not this change. Reproduced on the unmodified nightly in a VM. Fix: branch ntfs-user-buffer-io, see IN-PROGRESS.md.

## 2026-12-29: laptop run passed, #2272 ready for review
XPS 15 9560, x86_64, all three commits with #2383: 41 checks passed, 0 failed (merged/ntfs-rename-existing/evidence/x86_64-laptop-stress-with-fix.txt). The approval was for the first two commits; asked for a new look.
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.

## 2026-12-31: rebased on main after #2383
Now 205cfc91f6 on a9d43d758f. The first two commits are the same (one line wrapped). The third is smaller, because #2383 already loads the node before the rename. Reviewed again (agent and /code-review high): nothing in this change. Duplicate check clean.

Both VMs, main's ntfs driver against this version, on d3639d9006, with the test-only change in both:
- Names: main 20 of 40, this version 40 of 40. File cache: 17 of 33, 37 of 37. Tests of #2383: 103 of 103 (main not run). Same on x86_64 and x86_gcc2h.
- Low-memory stress with this version: x86_gcc2h 21 of 21, x86_64 20 of 21 (one file "busy" after 21 s, contents right afterwards).
- 12 more low-memory rounds each on x86_64: main 49 of 49, this version 49 of 49. The "busy" failure did not come back, and it was never seen on main. The wait is in get_vnode() in the VFS, which this change doesn't touch.
- Paths longer than about 256 bytes are refused by both and nothing is changed.
- Not run on real hardware since the rebase.
Logs: evidence/v3-*.txt
