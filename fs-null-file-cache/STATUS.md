# File systems: a file cache that can't be created (branch fs-null-file-cache, on main c206f3bf17)

State 2026-12-26: written and reviewed by reading. Not run yet, no PR.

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
- Test: a kernel where the caches fail by thread name (test only), iso9660 and ntfs, with and without the fixes, x86_64 on the VBox VM. Waiting for
  the result. Missing after that: 32-bit, nfs4 (needs a server), dupcheck.
- Build: all of them compile on x86_64, no new warnings.
- /code-review medium: one finding, nfs4 leaves the new empty file on the server when the create fails. Correct, and kept on purpose: the file can
  only be removed by name, and another client may have put a different file there by then. Known limit for the PR text.
