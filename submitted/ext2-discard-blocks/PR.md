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

**Stress run in VMs:** `stress-ng` with `dir`, `rename`, `metamix`, `hdd`, `dir` and `metamix`, 60 seconds each, on an ext4 and an ext3 volume of 1 GiB. After each of the 12 runs, 400 new files are written, and all files are compared after the next mount. There was no panic. These builds also have a test-only counter in the block cache.

| New files changed after the next mount | x86_64 | x86_gcc2h |
|---|---|---|
| Without this change | 4 of 8 rounds | 5 of 8 rounds |
| With this change | 0 of 8 | 0 of 9 |
| With this change and #2394 | 0 of 10 | 0 of 10 |

The other rounds, all after `dir`, are not counted, because the new files could not be created. `mkdir()` and `open()` return "Invalid Argument" there, with and without this change. That is a separate bug, and its fix is not submitted yet.

After the stress run, `e2fsck -fn` finds directories that lost their parent, with and without this change. With #2394 added it finds no errors, on both architectures.

**Mount time:** a valid 4 GiB volume with 512 block groups, mounted six times. The first mount took 0.34 to 0.51 seconds without and 0.40 to 0.50 seconds with this change, and most later ones 0.10 to 0.21 seconds in both cases. There is no clear difference. Larger volumes were not measured.

**Real hardware** (laptop, x86_64, image files on the internal drive): the file content test (25 of 25 checks) and the test of the check at mount (29 of 29) passed. In the same stress run, no new files changed in 11 of 11 rounds, and one round after `dir` could not be counted. There was no panic. `e2fsck -fn` finds no errors on 14 of the 16 images. The other two are from the stress run, without #2394, and have the errors described above. The first mount of the volume with 512 block groups took 0.25 seconds, the others 0.07 seconds.

Still to do before this is ready: a rebase after #2401 and #2396 are merged, and a final review.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
