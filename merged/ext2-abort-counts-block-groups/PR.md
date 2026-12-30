# ext2: fix free counts after failed writes and the first use of block groups

When a write to an ext2/3/4 volume failed because the volume was full, the number of free blocks could become wrong, even negative. The volume could then only be mounted read-only. On some ext4 volumes, new files could also be written over the file system's own bitmaps and inode tables.

Please merge it after #2375 (see the tests) and the approved ext2 fixes #2334, #2335, #2337 to #2341, #2348 to #2350 and #2354.

## What is wrong

- When a transaction fails, its blocks are restored, but the numbers of free blocks and inodes, the group flags and the bitmap checksums stayed changed in memory. They were written to the disk with the next change. `Volume::TransactionDone()` was meant to read the super block again, but nothing called it, and nothing restored the group descriptors.
- `mke2fs` does not write the block bitmap of an ext4 group that only has its own metadata in it, it only sets a flag. On the first allocation in such a group, `_InitGroup()` marked the metadata as used and then unmarked the entire group. The next files were written over the bitmaps and the inode table. This happens on volumes without the `flex_bg` feature. With it, which is the default of `mke2fs`, these groups usually have no metadata.

## What changes

First commit:

- The bitmaps and the inode table are marked after the group is unmarked, and the first blocks are allocated after them.
- A group is not used if its number of free blocks shows that there is something else in it, like a copy of the super block.

Second commit:

- The journal calls `Volume::TransactionDone()` at the end of each transaction. After a failed one, the super block counts and the group descriptors are read again. If that does not work, it is tried again when the next transaction starts, and changes are refused until then.
- If writing the log fails, only the last transaction is aborted, and not the earlier ones that were waiting to be written.
- Errors of `WriteBlockGroup()` are returned.
- `ext2_write_fs_info()` takes the volume lock inside its transaction, in the same order as everything else, and returns the error if the new name could not be written.

## Known limits

- An uninitialized group that has a backup of the super block in it is never used, but its blocks still count as free, so a volume can be full while it shows free space. KevinAdams05 measured how much that is on fresh volumes: 39 % of the free blocks at 1 GiB, 22 % at 4 GiB, 8 % at 16 GiB and 0.2 % at 1,000 GiB. `main` uses these groups and overwrites the backups.
- Volumes that already have wrong counts are not repaired. `e2fsck` can do that.
- If writing the log fails while a file grows, the file can keep its larger size in memory until the next mount. `main` does this, too.
- If replacing a file with `rename()` fails while the old file is removed, the change is not undone completely. #2394 fixes that.

## Revert plan

Revert both commits. The format on the disk does not change, and nothing depends on them.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested on file system images, in VMs and on a laptop.

All three builds were `main` (7be645aa65) with #2375. Without #2375, these tests panic at the unmount, with this change and without it, so the counts cannot be compared. The checksums of the loaded files were compared with the build before each run.

**Full volume:** on three ext4 volumes of 64 MB, a file is resized to 200 MB three times, which fails. Then 45 MB are written, the volume is mounted again, and the contents are compared.

**Small block groups:** five volumes (ext3, and ext4 without `flex_bg`, with and without a journal, one of them grown by `resize2fs`) are filled twice, and the contents are compared before and after the next mount.

| Checks right, x86_64 and x86_gcc2h (same numbers on both) | `main` with #2375 | With this change | With this change and #2342 |
|---|---|---|---|
| Full volume | 6 of 12 | 12 of 12 | 12 of 12 |
| Small block groups | 18 of 25 | 22 of 25 | 22 of 25 |
| Volumes without errors in `e2fsck -fn` | 2 of 8 | 8 of 8 | 8 of 8 |

- Without this change, the volumes could only be mounted read-only after the test in 7 of 8 cases. With it, this did not happen.
- The checks that are still wrong with this change are files with wrong contents after the next mount. This is another bug: freed directory blocks stay in the block cache and are written over new data later. Two of the three show it without this change, too. The third (one file on the grown volume) appears only with this change, as the files get other blocks. With a fix for it, which is not submitted yet, all 25 checks are right on both architectures.
- Without #2342, `e2fsck` still reports wrong counts of unused inodes on volumes with few inodes. That is a separate bug, too.
- The tests for failed writes (31 checks) and for sync (27 checks) pass with this change on both architectures.
- One of the 5 checks in the test for #2341 fails with and without this change, as #2341 is not in these builds.

Stress run, on both architectures: `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on ext4 and ext3 volumes. All 14 runs and all 42 checks of the volumes passed, but only in a build that had all open ext2 pull requests and fixes that are not submitted yet in it. There is no passing stress run with only this change on `main` yet.

Run on real hardware (laptop, x86_64): the same stress run, with a build that also had the other open ext2 changes and fixes that are not submitted yet in it. All 14 runs and all 42 checks passed, without a panic. Allocating blocks failed at least 27 times on the ext3 volume because it was full (syslog), so the code for failed transactions did run. `e2fsck -fn` found no errors on either volume afterwards. The tests for failed writes (31 checks) and for sync (27 checks) passed there, too. The tests with the full volume and the small block groups were not repeated on the laptop.

🤖 Generated with [Claude Code](https://claude.com/claude-code)



