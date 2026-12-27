A program that sets the size of a large file on an ext4 volume first, and then writes it, could panic the kernel. The length of the longest extents was stored as 0, so a part of the file looked like a hole.

## What is wrong

An extent can have up to 0x8000 blocks. `ExtentStream::Enlarge()` creates such extents if there is enough free space in a row, but `ext2_extent_entry::SetLength()` masked the length with 0x7fff, which makes it 0. With a block size of 4 KB, 128 MB of the file have no blocks then:

- They read as zeros.
- When data is written there, the kernel panics with "sparse write attempt".
- By reading the code, removing the file does not come to an end, as `Shrink()` relies on the lengths.

A file that grows by small writes does not get such an extent at once, and was fine in the test.

## What changes

The mask is removed. `Length()` already handles this value. No caller passes a larger one: `Enlarge()` checks the maximum before it joins two extents, and a block group does not have more than 0x8000 blocks with the supported block sizes. There is no cost.

Files that already have an extent with length 0 are not repaired. On volumes with 1 KB or 2 KB blocks, `BlockAllocator::Free()` has a different bug: it can leave the last block group of a long extent marked as used when the file is removed. #2341 fixes that.

Merge #2334 before this or together with it: without it, changing a file overwrites its generation number on volumes with metadata checksums (`metadata_csum`). The checksums of extent blocks depend on that number, so a file that has such blocks cannot be read after the next mount.

## Revert plan

Revert the commit. Files written with it stay valid, and nothing else depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and nine other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test sets the size of a file to 400 MB on a 1 GB volume with 4 KB blocks, writes it 1 MB at a time, mounts the volume again, and compares everything. Then it removes the file.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Size set first, then written | panic: sparse write attempt | 400 of 400 MB right | 400 of 400 MB right |
| File removed | not reached | yes, within 60 s | yes, within 60 s |

`e2fsck -fn` found no errors in the image after this.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

