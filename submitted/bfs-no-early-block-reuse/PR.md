Title: bfs: make fsync() durable, and don't reuse freed blocks too early
Branch: bfs-no-early-block-reuse (d0a68b64f7, on #1495, #1563 and bfs-log-flush-before-start, main 76688df9fd)

Depends on #1495, #1563 and #1717; the first three commits of the branch are those PRs. This PR is the last three commits. The size check counts all six (1131 lines); the three commits of this PR are 928 lines (+890 -38), and it passes once the others are merged.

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

On main 76688df9fd with #1495, #1563 and #1717, the kernel built from the same main, on x86_64 (VM on SSD, and a Dell XPS 15 9560 with a USB hard disk) and x86 gcc2 (VM on a spinning disk). The loaded kernel and BFS add-on were checked against the build before every step.

- **Hard resets:** 12 VM resets in a row under stress-ng load (filerace, rename, dentry, metamix) on a 4 GiB volume that was never repaired in between, then `checkfs` and reading every directory entry:

| names that could not be read | before (main f64d4b9480) | with this PR |
|---|---|---|
| x86_64 | 1910 of 13291 | 0 of 9399; again 0 of 8726 (final code) |
| x86 gcc2 | 941 of 10070 | 0 of 15548; again 0 of 9768 (final code) |

  `checkfs` found no used block marked free and no block marked twice in any round. Blocks that "could be freed" after the resets belong to files deleted while still open, as before this PR.
- **Old files with foreign data after a reset:** 500 synced 4 MiB files on a nearly full volume (150 MiB free), replaced one after the other while new data is written, reset after 2, 3, 4 and 6 seconds, then every old file is read back. With this PR: 0 files with foreign data in all 8 runs (x86_64 and x86 gcc2). Before: up to 377 of 500 files held another file's data.
- **Power cuts under an append + truncate load** (4 writers append to files and truncate them, then the VM is powered off with no shutdown; a fresh volume every 5 cuts; `checkfs` before anything is read back): on main with #1495, #1657 and #1772 but without this change, 2 of 31 series left a corrupt volume (a freed block of a truncated file came back as its indirect block array, then `Volume::Panic` on read). The older stock build 3365 without any of these PRs showed no corruption in 16 series (80 cuts); at 2 in 31 that can be chance, so these runs do not show whether stock has the same window. With this change, 120 cuts in 24 series (80 cuts on Proxmox/QEMU, 40 on VirtualBox) left no metadata damage: `checkfs` exit 0 in 120 of 120, 0 panics. This means "not reproduced", not proof: the change shrinks the window but does not wait for a data page write that is still queued behind the log write. Cuts can still leave zero runs or old disk contents in file data; that is the separate, known stale-data issue and is not changed here.
- **Nearly full disk** (5 MiB free, 240 s of deleting 1 MiB and then writing data, truncating, 200 KiB attributes and 400 character symbolic links): no false "no space", no wrong contents, `checkfs` clean, on both architectures. Without the handling for `truncate()`, attributes and symbolic links this ended in the panic "transaction aborted, inode ... still around".
- **Growing a mounted volume** (`BFS_IOCTL_RESIZE` into new allocation groups, then writing and deleting there), 1, 2 and 4 KiB blocks: `checkfs -c` clean mounted and after a remount, on both architectures. Without the per-group tables growing, nearly all added space stayed marked as used on disk.
- **stress-ng soak** (filerace, dir, rename, xattr, dentry, metamix, 2 runs of 1 minute each): all completed, `checkfs` clean after each, on both architectures. On x86_64 the final code ran with #1511, #1532 and #1657 added: without them the soak hit the `checkfs` panic #1511 fixes and the page-quota deadlock #1657 fixes, both also on main.
- **Speed with normal free space** (fresh volume each run, alternating with main):

| seconds (mean of 2) | create 20000 files | delete them | write 1 GiB | copy a header tree | remove it |
|---|---|---|---|---|---|
| laptop, USB hard disk: main / this PR | 14.2 / 15.0 | 6.2 / 6.8 | 14.8 / 14.9 | 11.2 / 12.1 | 6.3 / 5.0 |
| VM, SSD: main / this PR | 5.9 / 5.8 | 1.3 / 1.3 | 5.2 / 4.9 | 1.8 / 2.1 | 0.4 / 0.3 |

  Creating and deleting many files costs about 5 to 10 % on the USB disk, about the cost of the drive cache flush in #1717 alone; writing large files is unchanged. A loop of 1 MiB writes, truncates, attributes and symbolic links did 9 % more steps on the laptop and 4 % fewer on the VM. The laptop runs used the code before the last fix (freeing the busy tables of groups without busy blocks), which only changes memory use.
- Both architectures build without warnings in `src/add-ons/kernel/file_systems/bfs`.

This PR conflicts with #1656 only in `Inode.h` and `Inode.cpp` context: both add members to `Inode`; keep both.

## Known limits

- If writing the log itself fails (I/O error, no memory), the frees of that batch stay unapplied until the next `checkfs`.
- On a nearly full disk this is slower than before, as it has to write the log to get space back (on x86_64 about 22 %% fewer steps in the test above, measured on an earlier version).
- Files deleted while still open leak their blocks after a crash, as before; that is a separate bug.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
