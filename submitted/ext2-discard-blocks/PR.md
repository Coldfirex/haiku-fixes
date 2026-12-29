**High-risk change:** ext2/3/4 write path and block allocation.

**Depends on #2401 and #2396**, whose commits are included here. Only two commits are new: "ext2: do not write to volumes with metadata that is marked as free" and "ext2: discard cached blocks when they are allocated again". I'll rebase when the other two are merged.

## Summary

- **New files could get wrong contents on ext4.** The blocks of a removed directory stayed in the block cache, and could still be dirty. If a new file got one of these blocks, the old directory block was written over its data later. The file looked right until the volume was mounted again, and `e2fsck` does not notice it. Indirect and extent blocks can be freed and used again in the same way. The blocks are now discarded from the cache when they are allocated, as BFS does.
- **Volumes whose block bitmap marks metadata as free are now mounted read-only.** New files would be written over the bitmaps, the inode table, the group descriptors or the super block there. Volumes that were used before #2396 can look like this. This is handled like wrong free counts, which already make a volume read-only.

## What to know for the review

- A volume that is already damaged in this way was writable before, and is read-only after this change until it is repaired with `e2fsck`.
- The check reads the block bitmaps when the volume is mounted. The time this takes on a large volume is not measured yet.
- If a block cannot be discarded, the allocation fails and the transaction is aborted. This needs the return value that #2401 adds.
- ext2 volumes without a journal are not affected by the first problem in practice, as the block cache is written back before every transaction there.
- Not changed: after a crash, replaying the journal can still write old blocks over new data, as no revoke records are written.

## Revert plan

Revert the two new commits. They do not change the on-disk format, and nothing depends on them. They have to be reverted before #2401.

## How this was tested

On VMs, x86_64 and x86_gcc2h, with the same numbers on both ([test scripts and output](https://github.com/Coldfirex/haiku-fixes/tree/main/submitted/ext2-discard-blocks)). All builds were `main` (7be645aa65) with #2375 and #2396. The checksums of the loaded files were compared with the build before each run.

**File contents:** five volumes with small block groups (ext3, and ext4 without `flex_bg`, with and without a journal, one of them grown by `resize2fs`) are filled twice, and the contents of 39 files on each are compared after the next mount.

| Files right after the next mount | Without this change | With the discard |
|---|---|---|
| Volume 1 (`n1`) | 39 of 39 | 39 of 39 |
| Volume 2 (`j1`) | 38 of 39 | 39 of 39 |
| Volume 3 (`gr`) | 38 of 39 | 39 of 39 |
| Volume 4 (`j3`) | 9 of 39 | 39 of 39 |
| Volume 5 (`n4`) | 39 of 39 | 39 of 39 |

**Check at mount:** nine valid volumes (ext2, ext3 and ext4, 1 KB and 4 KB blocks, with and without `flex_bg`, one grown by `resize2fs`) and two whose bitmaps mark metadata as free.

| | Without the check | With the check |
|---|---|---|
| Valid volumes writable, files right after the next mount | 9 of 9 | 9 of 9 |
| Damaged volumes mounted read-only | 0 of 2 | 2 of 2 |

`e2fsck -fn` finds no errors on the images that these two tests wrote with the complete change.

Still to do before this is ready: a stress run, real hardware, the mount time on a large volume, and a final review.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
