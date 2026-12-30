When a repairing `checkfs` removes a directory entry whose inode has the wrong type for its directory, the removed inode's space stays allocated with no owner until the next `checkfs`. And on the same path, `bfs_remove_vnode()` leaves the freed inode in the volume's list of removed inodes: the next `checkfs` on that mount reads freed memory, and can panic the kernel. One commit, 2 files, +41 in `src/add-ons/kernel/file_systems/bfs/` (`CheckVisitor.cpp`, `kernel_interface.cpp`).

`CheckVisitor::_RemoveInvalidNode()` sets `INODE_DONT_FREE_SPACE` before it removes such an entry, so that `bfs_remove_vnode()` deletes the inode without freeing its blocks, while the check holds the block allocator: the bitmap repair is meant to free them. But `VisitInode()` still marked them used in the check bitmap, so the repair kept them.

- `CheckVisitor::VisitInode()` leaves the blocks of such an inode out of the check bitmap. It requires the inode to be deleted as well, so a stray `INODE_DONT_FREE_SPACE` bit on a live inode changes nothing.
- The volume is mounted, so the removed inode may still be in use: open, or its vnode still in memory. `CheckVisitor::WriteBackCheckBitmap()` marks the blocks of every such inode that is still in the list of removed inodes before it counts them; it is deleted later without freeing them, and the next `checkfs` frees them. The journal is locked by the check, so the list cannot change meanwhile.
- The attributes and directory contents of the removed inode are visited as before (they may be open or cached as well), and are left to the next `checkfs`.
- `bfs_remove_vnode()` now takes an inode with `INODE_DONT_FREE_SPACE` out of the list of removed inodes before deleting it, if it is deleted: `RemovedFromTransaction()` had put it there. An inode that an aborted transaction created gets the flag too, but is not deleted and never was in the list.
- Cost: one walk of the list of removed inodes per repairing check, which is normally empty or short; normal file operations do not change.
- `_RemoveInvalidNode()` sets the flag in memory before the transaction, and `Remove()` can fail before the inode joins it (the abort then does not restore its flags). The flag is now cleared when the removal fails; a later deletion of that file would otherwise not free its space.

## Found by / Other systems

- **Found by:** the ponytail audit of #2010 (`checkfs` reports failed repairs), then reproduced: a 256 KiB file whose inode mode gets `S_ATTR` is removed by `checkfs`, and `checkfs -c` right after reports 129 blocks that could be freed. 12akakor's review of the first version found that it freed blocks of inodes still in use, and the stale list entry in `bfs_remove_vnode()`; both are reproduced below.
- **Other systems:** e2fsck releases the blocks of an inode it clears in the same run (`deallocate_inode()` in pass 2), and xfs_repair rebuilds the free space maps from the inodes it keeps; both run on unmounted file systems, which BFS's online check is not. Haiku master and AirOS have the same code as `main`.

## Merge notes

- Merges cleanly with current `main` (#2010 is merged).
- Conflicts with #1718 in `WriteBackCheckBitmap()`, as both add code right after the read-only check: keep both, #1718's `FlushLog()` first, then the loop from this PR, then the count. They do not depend on each other. Whichever merges second rebases; I will do it here if #1718 goes first.
- Conflicts with #2049 in the same place, for the same reason: keep both before the used blocks are counted; the order between this loop and #2049's `_ApplyChangedRuns()` does not matter. Whichever merges second rebases.

## Revert plan

Revert the one commit; nothing depends on it, and the on-disk format does not change.

## How this was tested

On a running system (VM, stock 3596 base, kernel and `bfs` built from `main` bac79fed01 with each variant), with 32 MiB image files with 2 KiB blocks mounted on it. "main" is `main`, "first version" is this PR before the review (93b97d266b), "this PR" is be95dad957. Every build has a test-only probe in `bfs_remove_vnode()` that logs when it deletes an inode that is still in the list of removed inodes.

- **Open case:** a 3000 byte attribute (own inode) loses `S_ATTR`, so it is a plain file in its attribute directory: a wrong type. A test program opens it as a file through an `entry_ref`, and keeps it open while `checkfs` removes it; then new files fill the volume, the program writes 3000 bytes through the old descriptor and closes it, and the new files are compared after a remount. (A file with `S_ATTR` in its own mode cannot be written through a descriptor: it is not `IsFile()`, and `write()` returns `EINVAL`.)
- **Request 2:** after the close, `checkfs -c` on the same mount.
- **Nothing open:** file, file with attribute, directory, each with `S_ATTR` in its mode; `checkfs`, then `checkfs -c`, on the same mount and after a remount.

| x86_64 | main | first version | this PR |
|---|---|---|---|
| Open case: new files changed | 0 of 157 | kernel panic while filling: `vnode 8:786 already exists` (the freed inode block was given to a new file) | 0 of 157 |
| `checkfs -c` on the same mount after a removal | fails (rc 1): `inode at -2401053088876216593 requested!`, `CachedBlock: block -9159290650897 is not on the volume`; probe fires | (same code as `main`) | clean; probe silent |
| Left for the next `checkfs`: file / attr / dir | 129 / 134 / 131 | 0 / 0 / 0 (bfs_shell, before the review) | 0 / 5 / 129 |

On stock 3596, without any of these changes, the same `checkfs -c` on the same mount panicked the kernel twice (`put_vnode(...): not found!` in `FileSystemVisitor::Next()`, and a General Protection Exception in `FileSystemVisitor::Start()`), once after the open case and once after the plain case with an attribute.

On x86_gcc2h (32-bit VM, kernel `x86`, `bfs` for `x86_gcc2`) every result is the same: main 0 of 157 changed, the same-mount `checkfs -c` fails with the same garbage (`0xdeadbeefdeadbeef` read from the freed inode), probe fires, leaks 129 / 134 / 131; first version: the same `vnode 8:786 already exists` panic while filling; this PR: 0 of 157 changed, clean, probe silent, 0 / 5 / 129 left.

The `bfs` kernel add-on builds without warnings for x86_64 and x86_gcc2; the sizes of `VisitInode()`, `WriteBackCheckBitmap()` and `bfs_remove_vnode()` show the changes.

Not covered: a failed removal (`Remove()` forced to fail) was tested with the first version in `bfs_shell` only: the entry stays, and its blocks stay allocated. Whether clearing the flag again matters for a later deletion is not shown: deleting the wrong-type file with `rm` afterwards did not remove it in any build, including `main`, and I did not find out why.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

