Title: bfs: do not index an inode removed while it was being closed
Branch: bfs-free-cookie-deleted

Closing a file that was written updates its entries in the `size` and `last_modified` indices (`bfs_free_cookie()`). It checks first whether the file was removed, but holds only a read lock while it does, and starts its transaction after dropping it. If the file is unlinked in between, `Inode::Remove()` has already taken it out of both indices when the update runs:
- the old key is gone, so the update prints `bfs: Could not find value in index "size"!` (and `"last_modified"`);
- it then inserts a new key for an inode that no longer exists. The entry stays in the index; queries skip it while the block is free, but once the block holds another file, a query on `size` or `last_modified` can return that file for a value it never had.

The change looks at the inode again once it is locked in the transaction, and leaves the indices alone if it has been removed. Trimming the preallocated blocks still happens; they are freed with the inode anyway.

## Found by / Other systems

- **Found by:** `stress-ng --filerace 2` (stress-ng 0.21.04, filerace stressor: processes racing create, write, truncate, rename and unlink on the same names). perf-scaling saw the syslog fill with these messages while chasing a filerace panic (#996); they remained with #996. A logging build showed every miss was on an inode with `INODE_DELETED` set.
- **POSIX:** `unlink()` while a file is open is valid; the file lives on until the last close (POSIX.1-2017 `unlink()`: "If one or more processes have the file open when the last link is removed, the link shall be removed before unlink() returns, but the removal of the file contents shall be postponed until all references to the file are closed."). The close must not bring it back into anything.
- **Other systems:** Linux, the BSDs and macOS have no attribute indices like BFS's, so there is no direct counterpart. Haiku has the same code as RenkuOS.
- **Related:** #994 (index updates when the disk is full, merged) changed the same function. It does not cover this race: it commits the trimming first and locks the inode again for the indices, so the check comes after that here.

## Revert plan

Revert the commit. Nothing depends on it; closing a file that is being unlinked then again adds stale index entries.

## How this was tested

`stress-ng --filerace 2`, 90 s, on a 4 GB BFS disk, x86 gcc2 VM, BFS from current main (ee10160f62). "Could not find value in index" messages in the syslog, three runs each:

| index | main | with the BFS fixes, this one included |
|---|---|---|
| size | 857, 827, 1036 | 0, 0, 0 |
| last_modified | 945, 893, 1118 | 0, 0, 0 |

`checkfs` is clean after every run, before and after mounting again.

The same on x86_64:

| Machine, index | without | with the BFS fixes, this one included |
|---|---|---|
| laptop, USB disk, size | 222, 165 (nightly hrev60072+2732, built 2026-12-13) | 0, 0, 0 |
| laptop, USB disk, last_modified | 238, 176 (the same nightly) | 0, 0, 0 |
| VM, size and last_modified | not run | 0, 0, 0 |

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

