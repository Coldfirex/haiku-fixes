Title: bfs: make fsync() durable, and don't reuse freed blocks too early
Branch: bfs-no-early-block-reuse (v4: on #1495, #1563 and bfs-log-flush-before-start)

Depends on #1495, #1563 and #<PR 2>; the first three commits of the branch are those PRs. This PR is the last three commits.

After a crash, BFS replays its log and goes back to the state of the last log entry. Two things made that state lose data that had been written and synced:

1. `fsync()` did not write the log. The file size, its block allocations and new directory entries stayed in the journal's current transaction for up to 2 seconds or longer, so a crash right after `fsync()` returned lost them (0 of 200 fsynced appends and 0 of 200 fsynced new files survived a reset).
2. Freed blocks could be used again at once, while the change that freed them was not in the log yet. File data is written in place, not through the log, so after the replay the old owner of those blocks was back, now with another file's data in it. Old, synced files silently had foreign contents, and directory entries pointed at blocks without a valid inode.

Making `fsync()` write the log (commit 1) makes the second problem much more likely, as the log is written far more often, so the two go together.

- **Commit 1** writes the log in `bfs_fsync()`.
- **Commit 2** skips that log write for nodes that are not open: the VFS also calls `fsync()` from `free_vnode()` for every unused vnode, and after every `unlink()` for the directory, which made deleting many files about 30 times slower.
- **Commit 3** keeps freed blocks in a pending list until the log entry that frees them is written. Blocks allocated since the last log write are freed at once, as no state on disk owns them. Freed blocks that may still have an old copy in a log entry that can be replayed are not used for file data until that entry is retired. When the disk is otherwise full, the pending frees are applied for metadata, and `bfs_write()` writes the log and tries again; `truncate()`, attributes and symbolic links write the log first when the delayed space could matter.

Commit 3 is about 830 lines (half of them comments) and cannot be split further without making things worse: deferring the frees alone spreads new files over the disk and fills it with pending frees (worse than before in our tests), and the busy blocks are needed for the replay to stay correct.

## Found by / Other systems

- **Found by:** crash tests for Haiku ticket #15585 (hard resets under stress-ng load, then `checkfs` and reading every file back); the lost fsync data in a durability test that reports each fsync to another machine before the reset.
- **Other systems:** ext4 and XFS make `fsync()` durable by committing the journal (jbd2 commit, log force), as POSIX requires for the metadata needed to read the data back. ext4 keeps freed blocks out of use until the transaction that freed them has committed (`ext4_mb_free_metadata()` puts them on a list per transaction, `ext4_process_freed_data()` releases them after the commit; fs/ext4/mballoc.c). Haiku master has the same BFS code as before this PR. air/OS writes the log in `fsync()` too (d7d74d7f1b), but not for `fdatasync()`, and has no deferred frees; in our crash tests, writing the log from `fsync()` without the other fixes corrupted volumes. R5OS has neither change.

## Revert plan

Revert the three commits together: commit 1 without commit 3 makes the early reuse of freed blocks much more likely. The on-disk format does not change; a volume written with these changes mounts and checks clean without them.

## How this was tested

PENDING: results of the final code (bfs-no-early-block-reuse-v4 on main 76688df9fd), both architectures:
- hard resets (12 under stress-ng load): names that cannot be read afterwards, checkfs
- old files with foreign data after resets (reuse2.pl)
- nearly full disk (fulld.pl): false "no space", wrong contents, checkfs, steps done
- growing a mounted volume (BFS_IOCTL_RESIZE): checkfs, leaked blocks
- stress-ng soak (filerace, dir, rename, xattr, dentry, metamix)
- speed with normal free space (create/delete 20000 files, 1 GiB write, copy and remove a tree, the fulld.pl step mix), A/B/A/B
- real hardware (laptop)

Earlier version (before the rebase on the new #1495), for reference: 4 x 12 hard resets on x86_gcc2 and x86_64, no name unreadable (before: 669, 4, 284, 932); old files with foreign data 0 (before: up to 52 of 60 and 226 of 500).

## Known limits

- If writing the log itself fails (I/O error, no memory), the frees of that batch stay unapplied until the next `checkfs`.
- On a nearly full disk the series is slower than before (it has to write the log to get space back).
- Files deleted while still open leak their blocks after a crash, as before; that is a separate bug.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
