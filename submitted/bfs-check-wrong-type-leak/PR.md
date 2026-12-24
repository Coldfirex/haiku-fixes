When a repairing `checkfs` removes a directory entry whose inode has the wrong type for its directory, the removed file's space stays allocated with no owner until the next `checkfs`. One commit, 2 files, +23 in `src/add-ons/kernel/file_systems/bfs/` (`CheckVisitor.cpp`, `FileSystemVisitor.cpp`).

`CheckVisitor::_RemoveInvalidNode()` sets `INODE_DONT_FREE_SPACE` before it removes such an entry, so that `bfs_remove_vnode()` leaves the inode's blocks to the bitmap repair instead of freeing them while the check holds the block allocator. But the traversal went on as if nothing had happened: `FileSystemVisitor::Next()` pushed the inode's attribute directory, and for a directory its contents, and `VisitInode()` marked the inode's own blocks used in the check bitmap. The repair kept all of them.

- `FileSystemVisitor::Next()` now visits only the inode itself when `VisitDirectoryEntry()` removed it that way, without its attributes or contents.
- `CheckVisitor::VisitInode()` leaves such an inode out of the check bitmap, so the repair frees its blocks.
- Both also require the inode to be deleted, so a stray `INODE_DONT_FREE_SPACE` bit on a live inode changes nothing.
- `_RemoveInvalidNode()` sets the flag in memory before the transaction, and `Remove()` can fail before the inode joins it (the abort then does not restore its flags). The flag is now cleared when the removal fails; a later deletion of that file would otherwise not free its space.

## Found by / Other systems

- **Found by:** the ponytail audit of #2010 (`checkfs` reports failed repairs), then reproduced: a 256 KiB file whose inode mode gets `S_ATTR` is removed by `checkfs`, and `checkfs -c` right after reports 129 blocks that could be freed.
- **Other systems:** e2fsck releases the blocks of an inode it clears in the same run (`deallocate_inode()` in pass 2), and xfs_repair rebuilds the free space maps from the inodes it keeps, so neither leaves this for a second run. Haiku master and AirOS have the same code as `main`.

## Revert plan

Revert the one commit; nothing depends on it, and the on-disk format does not change.

## How this was tested

`bfs_shell` built from `main` bac79fed01, from an earlier version of this fix that only had the `VisitInode()` part ("narrow"), and from this PR, on x86_64 and on x86_gcc2h (both in the RenkuOS-flex test VM). Each case uses its own 16 MiB image with 2 KiB blocks; the victim's inode mode gets `S_ATTR`, so it has the wrong type for its directory; then `checkfs` (repair) and `checkfs -c`. Test-only change in every build: `checkfs` prints its final status, as `bfs_shell` does not show a command's result.

| Victim | `main`: `checkfs -c` after the repair | narrow | this PR |
|---|---|---|---|
| 256 KiB file | 129 blocks could be freed | 0 | 0 |
| 256 KiB file with a 3000 byte attribute | 134 | 5 | 0 |
| directory holding a 256 KiB file | 131 | 129 | 0 |

The same on both architectures. The `bfs` kernel add-on builds without warnings for x86_64 and x86_gcc2, and the sizes of `VisitInode()` and `FileSystemVisitor::Next()` show the change in both.

A failed removal, with `Remove()` forced to fail in a test-only build (before the inode joins the transaction): the entry stays, and `checkfs -c` afterwards finds its blocks still allocated, with nothing reported as missing, on both architectures; so the new checks never skip the blocks of a live inode. Whether clearing the flag again matters for a later deletion is not shown: in that test, deleting the wrong-type file with `rm` afterwards did not remove it, in every build including `main`, and I did not find out why.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
