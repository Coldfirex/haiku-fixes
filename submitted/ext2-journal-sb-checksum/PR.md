After RenkuOS has written to an ext4 volume with metadata checksums, `e2fsck` can report "Journal superblock is corrupt" and refuse to check the volume without repairing it first.

## What is wrong

If an ext4 volume has metadata checksums, its journal normally uses checksum version 3. The super block of the journal then has a checksum of its own. The driver writes this super block when the volume is mounted, after log writes and at unmount, but it never updated the checksum:

- `_CheckFeatures()` turns the checksum on only if the journal has versions 2 and 3 at the same time. It has just refused such journals two lines earlier, so this never happens.
- `JournalSuperBlock::SetChecksum()` stored the checksum in `log_start` instead of `checksum`. This did no harm, because it was never called.

So the checksum was wrong while the volume was mounted, which is what a crash or a power cut leaves behind. It was also wrong after a clean unmount, once the log had been written a few times.

## What changes

`_SaveSuperBlock()` updates the checksum if the journal uses version 3, and `SetChecksum()` stores it in the right field. A checksum that is already wrong becomes right again the next time the volume is mounted for writing. How the log itself is read and written does not change. By reading the code, Linux would still not replay a log that RenkuOS wrote, because of a separate problem with its sequence numbers; that is the same on volumes without journal checksums. What does change is that `e2fsck` no longer stops at such a volume after a crash because of the wrong checksum, and Linux should not either (not tested). They treat it like a volume without journal checksums. After a power cut in the middle of writing metadata, a full `e2fsck -f` is therefore still a good idea, as it is for those volumes today.

The driver also does not verify this checksum when it mounts a volume, on `main` and with this change. That needs a decision about volumes whose checksum is only wrong because an older build wrote them, so it is left for a separate change.

The cost is one CRC-32C over 1 KiB for each write of the journal super block, only on journals with version 3. Other volumes are not affected.

## Revert plan

Revert the commit. Volumes written with it stay valid.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested on file system images, in VMs and on a laptop.

`main` (7be645aa65) without and with only this change was built and run on x86_64 and x86_gcc2h. The checksums of the loaded files were compared with the build before each run. The images were made on Linux with `mke2fs` and `debugfs`: 4 KiB blocks with and without the 64-bit feature, 1 KiB blocks, one journal without checksums, and one with a wrong checksum on purpose. The test calculates the checksum itself, on the mounted and on the unmounted image. The results were the same on both systems:

| | `main` | Fixed |
|---|---|---|
| One write, then sync and unmount: 35 checks | 7 wrong | all right |
| Five changes with a log write in between, then unmount: 36 checks | 21 wrong | all right |
| `e2fsck -fn` on copies of the image while mounted (like after a power cut) | 3 of 4 corrupt journal super block | 4 of 4 clean |
| `e2fsck -fn` after unmounting, five changes | 3 of 4 corrupt journal super block | 4 of 4 clean |
| Image that had a wrong checksum before, after mounting and unmounting | still corrupt | clean |
| `e2fsck -y` on the copies made while mounted, only replaying the log or as a full repair (x86_64 images) | 3 of 4 need the journal repaired, clean afterwards | nothing to repair, clean afterwards |

The image that is right on `main` is the one without journal checksums. All files had the right content after the next mount. The repaired copies from `main` and from the fixed build listed the same files. The copies were made after the metadata had been written, so they do not show a power cut in the middle of that.

Run on real hardware (laptop, x86_64): the checksum tests above were not repeated there, only a stress run. `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on an ext4 and an ext3 volume of 1 GiB: all 14 runs and all 42 checks of the volume passed, without a panic, and `e2fsck -fn` found no errors on either volume. The build was `main` (7be645aa65) with this change, the other open ext2 changes and fixes that are not submitted yet, so this change was not tested alone there. The checksums of the loaded files were compared with the build before the run. The volumes were image files on the laptop's internal drive.

The images were not mounted on Linux.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


