bfs: undo a failed deletion in the VFS, too

When BFS deletes a file, it tells the VFS (`remove_vnode()`) and marks the inode as deleted. If the operation fails after that, the transaction is aborted and BFS reverts the inode, but nobody told the VFS. It still took the file for removed, so the last `put_vnode()` called `bfs_remove_vnode()` for a file that was still in its directory:

    PANIC: ASSERT FAILED (.../bfs/kernel_interface.cpp:384): (inode->Flags() & INODE_DELETED) != 0

Three commits:

1. **Take the removal back.** `Inode::TransactionDone()` now calls `unremove_vnode()` if the inode is no longer deleted after it was reverted. This covers `unlink()`, `rmdir()`, `rename()` over an existing file and the attribute directory. If the inode cannot be read again, the state from before the transaction is used. Also, `bfs_remove_dir()` cached a wrong `..` entry for the directory after a failure. An inode that the aborted transaction created itself stays removed, as #1656 does it.
2. **Revert the inode when removing an attribute fails.** Removing the last attribute file also clears the inode's reference to the attribute directory, but the inode was not part of the transaction. After an abort, all attribute files of that file were gone and their blocks leaked. `bfs_remove_attr()` and `Inode::WriteAttribute()` now add the inode to the transaction first.
3. **Give the entry cache the old parent back when a move fails.** When `bfs_rename()` moves a directory to another parent, it caches the new parent as `..`. If a later step fails (`ContainerContentsChanged()`, `WriteBack()` or `transaction.Done()`), the abort gives the directory its old parent back on disk, but the cache kept the new one, and `cd dir/..` went to the wrong directory. The old parent is now put back. Watchers are also told that the replaced file was removed only after the transaction is done, because a failed move keeps that file.

An I/O error is not needed: renaming a file with many small attributes to a longer name that exists already fails after the existing file was removed (the name does not fit into the inode, and BFS finds no single attribute big enough to move out). That the rename fails at all is a separate bug, which this PR does not change.

## Found by / Standard / Other systems

- **Found by:** a laptop whose NVMe drive stopped answering during `rm -rf`: the kernel stopped with the assertion above in `bfs_unlink()`. The second bug showed up in the test for the first.
- **Standard:** POSIX says for `unlink()` and `rename()` that on failure the named file shall not be changed / that neither file shall be changed or created.
- **Other systems:** Haiku has the same code as RenkuOS here. Linux file systems drop the link count of the in-memory inode only once the directory entry is gone, and ext4 and XFS stop writing after a failed journal transaction instead of carrying on.

## Revert plan

Revert the two commits; nothing depends on them, and nothing on disk changes its format. A failed deletion then panics again, and a failed removal of the last attribute file loses the attributes.

## How this was tested

On two VMs, x86_64 and x86 (gcc2), and a laptop (x86_64, USB disk). Forced failures and the comparison with plain main: main 09aa9c9e4f. After the rebase on 635ffd7496 (which has #965, growing a volume) I repeated the rename on all three, and the soak on the x86_64 VM and the laptop. The later rebase on cd6dde9dff brought no change in BFS or the block cache. The laptop ran with a test version of the NVMe driver for its boot drive.

- **Forced failures** (a test-only patch, not part of this PR, makes a deletion fail by file name: at its last write, at the end of the transaction, or there plus a failed read of the inode). Before: the first failed `rm` panics, on both. After: file, directory, rename over a file, a file that is open, a file another process holds open, and attributes: everything is still there after the failure, can be found by a query, and the second deletion works; 63 of 63 checks on x86, 63 of 63 on x86_64. Then 8 workers for 2 minutes, 3339 rounds on x86 and 3743 on x86_64. Used blocks the same before and after, `checkfs -c` without an error.
- **No forced failure**, the rename described above. Before: the first such `mv` panics, with 4 GiB free, on both. After: both files are kept, and the rename works once the attributes are removed, on both VMs and the laptop.
- **Soak**, 30 minutes of `stress-ng` (revio, filerace, hdd, dentry, rename, unlink, dir, mmap, vm) and copies; on the VMs on two disks at once. x86_64 VM, after the rebase: 1054 copies, two not complete because the disk was full; laptop, after the rebase, USB disk only: 364 copies, all good; x86 VM, before the rebase: 528 copies, all good. No panic, contents the same after a remount, `checkfs -c` without an error on all three. This build also had four other fixes of mine that are not merged yet: without them this soak hangs on a page writer deadlock that main already has (seen with this PR on 09aa9c9e4f, and without it on the older build 2732).
- **After the review**, rebased on main 88374a7ef7 (with #1656), on both VMs. A test-only patch makes every second move of a directory to another parent fail at `transaction.Done()`, and the test calls `rename()` directly (`mv` tries a second time after the error). Before commit 3: after each failed move, `dir/..` listed the new parent and `cd -P dir/..` went there, in 20 of 20 rounds, 2 runs on each VM. With it: 20 of 20 right, and the move that follows works. #1656's own tests (`mkfifo` and attributes until the disk is full, 20 rounds each) passed on both builds, with `checkfs -c` exit 0 in all 40 rounds on each VM. No panic. The branch merges cleanly with main 41e3a916cf, whose later BFS changes do not touch these code paths.

## Known limits

- This does not make BFS survive a dying drive. If the journal cannot be written, operations that were already reported as done can still be lost; that is a separate change.
- If the error comes after the transaction was already closed, and the inode cannot be read again either, the inode is taken for not deleted although the deletion stands.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
