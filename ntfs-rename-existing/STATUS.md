# ntfs-rename-existing (ntfs: don't open a file twice when it is removed)

Owner perf-scaling (4b00da), branch ntfs-rename-existing (b5f76c6eb2), draft PR #2383. Found 2026-12-28 while testing #2272.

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
The x86_64 laptop went down about 5 minutes into the ntfs low memory test, with one test kernel that contains #2272, #2383, #2249, #2382, #2351, #2287, and #1853. Cause not known yet. The PR stays a draft until it is (more in bfs-put-vnode-journal-wait/STATUS.md).
