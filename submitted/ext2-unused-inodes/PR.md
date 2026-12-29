After files were created on an ext4 volume, `e2fsck` could report them as "found in group's unused inodes area". The files were not damaged.

## What is wrong

The descriptor of a block group has the number of inodes at its end that were never used. When the first inode of an empty group was allocated, the comparison with this number underflowed, so the number was never changed for this group.

## What changes

- The comparison does not underflow anymore.
- When the inode bitmap of a group is initialized, the bits after the last inode are set, as `e2fsck` expects it.
- Errors of this initialization are returned. The allocator then tries another group.
- `BitmapBlock::_Update()` respects `force` for ranges inside one 32 bit word, too. Without this, the initialization fails in groups with fewer than 32 inodes, and as its errors are returned now, the allocator would skip all unused groups.

Volumes that already have a wrong number are not repaired; `e2fsck -p` did this in a test. The cost is one more bitmap update when a group is used for the first time.

## Revert plan

Revert both commits. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested on file system images, in VMs and on a laptop, including stress runs (below).

The build for the first test had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test creates 5000 files on a new volume, mounts it again, and removes half of them.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Files found after the next mount | 5000 of 5000 | 5000 of 5000 | 5000 of 5000 |
| `e2fsck -fn` after creating the files | "invalid unused inodes count" and other errors | no errors | no errors |

`main` without this change (7be645aa65, x86_64) was tested, too, with the same result as hrev60072+4281.

The second commit was added after the first approval. Its test uses all inodes of a new volume with 16 inodes per group, on both architectures, with the same results. All builds were `main` (7be645aa65) with #2375. The second and third also had #2341 and a fix for the free counts that is not submitted yet. The third also had two fixes for discarded blocks that are not submitted yet, so the second commit was not tested alone.

| | Files created | `e2fsck -fn` |
|---|---|---|
| `main` with #2375 | 116 of 116 | "invalid unused inodes count" and other errors |
| With the first commit | 4 of 116 | no errors |
| With both commits | 116 of 116 | no errors |

Stress run, both commits, in VMs on both architectures: `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on ext4 and ext3 volumes that were mounted again after each test. The build was `main` (7be645aa65) with this change, #2375, #2341 and other ext2 fixes that are not submitted yet. All 14 `stress-ng` runs and all 42 checks of the volume passed on each architecture, and `e2fsck -fn` found no errors on the volumes. This needs the other fixes: with only #2375 on `main`, the same run leaves damaged directories, and some tests fail because the volume runs out of space. This change does not fix that.

Run on real hardware (laptop, x86_64), both commits: the test with 16 inodes per group created 116 of 116 files and found all of them after the next mount, and `e2fsck -fn` found no errors. The same stress run was done there, too: `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on an ext4 and an ext3 volume of 1 GiB: all 14 runs and all 42 checks of the volume passed, without a panic, and `e2fsck -fn` found no errors on either volume. The build was `main` (7be645aa65) with this change, the other open ext2 changes and fixes that are not submitted yet, so this change was not tested alone there. The checksums of the loaded files were compared with the build before the run. The volumes were image files on the laptop's internal drive.

🤖 Generated with [Claude Code](https://claude.com/claude-code)



