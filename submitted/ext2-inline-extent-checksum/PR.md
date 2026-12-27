On ext4 volumes with metadata checksums, the default of `mke2fs`, a very fragmented file could not be read anymore after the volume was mounted again. The checksum of the extents was written over the generation number of the inode.

## What is wrong

`Inode::SetExtentChecksum()` writes a checksum after the last extent. This is right for a block of extents, which has room for it. The first extents are stored in the inode, though, and they have no checksum of their own. The field after them is `i_generation`, so it was overwritten every time these extents changed.

The generation is part of the checksums of the extent blocks and the directory blocks. When it changes, all of these that are not written again afterwards are wrong:

- **Files:** a file that needs more than one block of extents (more than 340 extents with 4 KB blocks, 84 with 1 KB) fails to read with "Bad data".
- **Directories:** `e2fsck` reports "directory passes checks but fails checksum".

## What changes

`SetExtentChecksum()` does nothing for the extents in the inode. They were never checked anywhere, so nothing reads the value that was written there. There is no cost.

Files and directories that already have wrong checksums stay that way; `e2fsck` can repair directories.

## Revert plan

Revert the commit. Nothing else depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and seven other independent ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test lets two files grow in turn by 1 KB each on a volume with 1 KB blocks, so that every block is an extent of its own. Then it mounts the volume again and compares all blocks. The unfixed system is hrev60072+4281 (x86_64), which has the same code; it panicked at 1500 blocks because of another bug, for which there will be a separate pull request.

| Right blocks after mounting again | Unfixed | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| 2 files of 300 blocks | 0 of 600 | 600 of 600 | 600 of 600 |
| 2 files of 1500 blocks | not reached | 3000 of 3000 | 3000 of 3000 |
| 2 files of 8000 blocks | not reached | 16000 of 16000 | 16000 of 16000 |

`e2fsck -fn` found no errors in any of the 26 images that the fixed build left on each architecture. These include directories that grew to 17 blocks; one of these had 5 blocks with a wrong checksum before this fix.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

