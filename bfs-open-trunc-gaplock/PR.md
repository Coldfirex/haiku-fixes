<!-- DRAFT 2026-12-20, not posted. Branch bfs-open-trunc-gaplock: ab5499a19c on #1658 (0b0a53a002). Stacked: open after #1658
merges, or as stacked on it. Before posting: real hardware run (laptop USB disk), HW row filled (x86_64 VM done, t189). -->
bfs: let open(O_TRUNC) wait for the writes in progress

Stacked on #1658 (it uses the gap lock as #1658 leaves it); merge after it.

When one thread opens a file with `O_TRUNC` while another is writing it, the writer's `pwrite()` can return a short count, even 0, with no error. `Inode::WriteAt()` drops the inode lock before it copies the data into the file cache, and the file cache stops at the new end of the file and reports what it copied as success.

#1658 closed this for `ftruncate()`: `bfs_write_stat()` holds `fGapLock` exclusively for a size change, so the cut waits for the writes in flight. `bfs_open()` truncates on its own and did not take the lock. It now holds `fGapLock` exclusively across the truncation, before the transaction, in the same order as `bfs_write_stat()`.

`Inode::Create()` has an `O_TRUNC` branch too, but it is not reached for files: the VFS (`create_vnode()`) always calls the file system's create with `O_EXCL` and opens an existing file through `bfs_open()`. So `open(O_CREAT | O_TRUNC)` of an existing file takes the fixed path as well.

## Found by / Standard / Other systems

- **Found by:** `trfs`, a stress test that writes 4 files with `pwrite()` while another thread cuts them. With `ftruncate()` it showed short writes until #1658; with `open(O_TRUNC)` instead it still shows them on #1658.
- **Standard:** POSIX.1-2017 XSH `write()`: a short count only when the device is full, a file size limit is hit or a signal arrives. Truncation by another thread is none of these.
- **Other systems:** Linux holds the inode lock across `do_truncate()` and across the write (`generic_file_write_iter()`), and on FreeBSD UFS the vnode lock is held exclusively for both `VOP_SETATTR()` and `VOP_WRITE()` (UFS does not allow shared writes), so a write is never cut part way. Haiku has the same `bfs_open()` as RenkuOS, and so does the AirOS fork.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. `open(O_TRUNC)` then cuts concurrent writes short again, as it does on main.

## How this was tested

BFS was built for each variant from the same tree (main 76688df9fd + #1658, with and without this commit), with the kernel from main; the md5 of the loaded kernel and BFS add-on was checked after each restart. `trfs` ran 120 s on a fresh BFS (2048-byte blocks) on a scratch disk: per file a writer doing 64 KiB `pwrite()`s at random offsets with `fsync()` every 8, and a thread that every 1-5 ms opens the file with `O_TRUNC` (every other time with `O_CREAT` too) and closes it.

| | #1658 only | with this change |
|---|---|---|
| x86 gcc2 VM, `O_TRUNC` | 1171 short of 312905, 1305 of 288747 | 0 of 243703, 0 of 227586 |
| x86_64 VM, `O_TRUNC` | 1405 short of 339362, 1556 of 340609 | 0 of 327406, 0 of 295963 |
| x86_64 real hardware, `O_TRUNC` | HW-BEFORE | HW-AFTER |

- With the change the `O_TRUNC` opens wait for the writes in flight: about 20 % fewer writes in that test on the x86 gcc2 VM, 3-13 % on x86_64. An open without `O_TRUNC` takes no new lock.
- The same test with `ftruncate()` instead (regression, both VMs): 0 short writes, all `fsync()`, `msync()` and `ftruncate()` calls succeeded.
- `checkfs -c` after every run: 0 not allocated, 0 already set, 0 could be freed.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
