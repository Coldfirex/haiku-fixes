# ntfs-rename-existing (ntfs: don't open a file twice when it is removed)

**State: merged as RenkuOS PR #2383 (merge 5e26d399) on 2026-12-31 UTC.**

Owner perf-scaling (4b00da), branch ntfs-rename-existing (9c4b4c5fd9), PR #2383. Found 2026-12-28 while testing #2272.

## Bug
ntfs_fuse_rm() has the file and its folder open when it asks the VFS for the file's vnode. If the vnode has to be loaded, both are opened a second time:
"ntfs_inode_close: N already in cache!". A rename over a file that isn't open always gets there.

## Existing fixes (checked 2026-12-28)
RenkuOS: #899/#900 fixed the same panic for removing folders, nothing for files. Haiku, R5OS and air/OS: not fixed. air/OS issue 706 probably has the same cause (not confirmed).

## Tests
- x86_64 VM, 2026-12-28 (evidence/): without the fix 3 panics and 10 failed checks (3 + 7), with it 39 of 39 passed. Together with #2272: also 39 of 39, and #2272's own tests passed.
- Without the fix, removing a file that was being evicted also made another file in the folder disappear. How is not known.
- x86_gcc2h VM, 2026-12-28: the same. Without the fix 3 panics and 9 failed checks (3 + 6), with it 39 of 39 passed, also together with #2272.

## Limits
- About 10 s with the volume lock held while a vnode is evicted or loaded, as before; then it waits without the lock.
- Hidden files left by a crash stay.
- Whichever of this and #2272 is merged second needs a small change in fs_rename().

## Reviews
- Code reviewer: no open findings on bb03b89d71; b5f76c6eb2 only rewords one comment. /code-review high on b5f76c6eb2: no important findings.

## 2026-12-29: laptop run stopped, no result
The x86_64 laptop went down about 5 minutes into the ntfs low memory test, with one test kernel that contains #2272, #2383, #2249, #2382, #2351, #2287, and #1853. Cause not known yet. The PR stays a draft until it is (more in merged/bfs-put-vnode-journal-wait/STATUS.md).

## 2026-12-29: stress run with memory short, x86_64 VM
Threads write, replace, move, remove, read, and list the same files (evidence/stress.c, stress.sh). In the low memory rounds 0 to 3 MB are free. The builds also had #2272, #2382, #1853, and log lines for tests.
- main panicked in the first round, with enough memory: "ntfs_inode_close: 71 already in cache!".
- #2383 with only the first two commits of #2272: 25 checks passed, 4 failed: 5 moves returned "busy". By the code and the times in the log, the rename was done on disk and only the lookup of the node after it failed. The third commit of #2272 no longer returns that as an error.
- #2383 with all of #2272, 14 low memory rounds (evidence/x86_64-low-memory-stress-with-fix.txt): 60 passed, 1 failed: opening one file for reading returned "busy" after 11 s. No move failed. Of 46 logged waits for a busy node, 1 was a second retry; the limit was not reached. All contents were right, every unmount worked, no panic.
- An earlier run of the same code had one move that returned "busy". It had no log lines for that, so its cause isn't known.
- The failed read doesn't go through the code changed here. While a thread waits for a busy node with the volume lock held (up to 10 s), others on the volume can run into the same limit. main holds the lock in the same places. Possible follow-up, not started.
- The same kernel files that were loaded when the laptop stopped, on the VM: rounds 1 and low1 to low12, 52 passed, 1 failed (evidence/x86_64-low-memory-stress-laptop-build.txt). The failure is the same kind: one read returned "busy" after 11.6 s. No hang, no panic, so the laptop outage did not repeat there. Its cause is still not known.
- Left: real hardware (see the laptop note above).

## 2026-12-29: cause of the laptop crash found
Not #2383 or #2272: an old ntfs bug (SMAP violation in ntfs_attr_pwrite() when memory is low), reproduced on the unmodified nightly in a VM. Fix: branch ntfs-user-buffer-io, see IN-PROGRESS.md. The low memory rounds on real hardware are repeated with that fix.

## 2026-12-29: laptop run passed, #2383 ready for review
XPS 15 9560, x86_64, with #2272: 41 checks passed, 0 failed, 6 rounds with 1 to 4 MB free (evidence/x86_64-laptop-stress-with-fix.txt). Needs 2 approvals (write path).
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.

## 2026-12-29 evening: second version, 9c4b4c5fd9
- New: the vnode of the renamed file is fetched before the rename (DruSatori's note), renaming to a hard link of the same file does nothing, short and long names are forgotten together, a failed removal isn't reported as done.
- x86_64 (VM 108) and x86_gcc2h (VM 109), without #2272: 103 of 103 checks and 29 of 29 stress checks each, no panic (evidence/v2-*). In the x86_gcc2h stress run memory was never short (2.3 GB free). The tested commit differs only in the commit message and the test-only hooks.
- The version before the name change fails 4 of the 38 name checks on both. A first x86_gcc2h run had 1 of 103 failed: the test hook made a removal fail without setting errno; corrected, run again.
- Own reviews (no approvals): review agent on the last two changes, no blockers; /code-review had two findings, both corrected.
- Not run on real hardware in this version.
