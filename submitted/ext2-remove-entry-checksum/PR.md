If the last entry of a directory block was removed on an ext4 volume with metadata checksums, the checksum of the block was not updated. `e2fsck` then reports "directory passes checks but fails checksum" for the block.

## What is wrong

`DirectoryIterator::RemoveEntry()` clears the inode number of an entry that is the only one in its block, and returned without calling `SetDirEntryChecksum()`. The other paths of the function do call it.

This happens in directories with more than one block, when all files of a block are removed. The next change of the block sets the right checksum again.

## What changes

The checksum is set in this case, too.

Blocks that already have a wrong checksum are not repaired; `e2fsck` can do it.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 16 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test creates 600 files in each of two directories, removes all of them from the first one, and 590 from the second one.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Directory blocks with a wrong checksum in `e2fsck -fn` | 9 | 0 | 0 |

`main` (7be645aa65, x86_64) with other ext2 fixes, but without this one, had the same errors after 1500 files were removed from a directory.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
