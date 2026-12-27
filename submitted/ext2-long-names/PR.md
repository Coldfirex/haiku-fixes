On ext2, ext3 and ext4 volumes, a file with a name of 255 bytes could not be opened, renamed or removed. The same was true for the files that are stored after it in the same directory; in an indexed directory, only for those after it in the same block.

## What is wrong

`DirectoryIterator::FindEntry()` has a buffer for 255 bytes and the terminator, but passed a size of 255 to `Get()`. `Get()` returned `B_BUFFER_OVERFLOW` for a name with 255 bytes, and the search ended there.

`Inode::Create()` took this error for "not found". So opening such an existing file with `O_CREAT` added a second entry with the same name.

Renaming any other file also failed if the search for the new name met such a name. Opening a file that does not exist could return "Value too large for defined type" instead of "not found".

## What changes

The size of the buffer is passed. There is no cost.

Second entries that were already created this way are not removed. The first one of them is found then, which can be the older file; the other one is found after the first is removed or renamed.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, also used for writing). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 18 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test creates a file with a name of 255 bytes and another one after it in a new directory of an ext4 volume, and mounts the volume again.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Read both files | not found | right | right |
| Write to the second file again: entries in the directory | 3 | 2 | 2 |
| Rename the second file, remove both | "Value too large for defined type" | right | right |

All other tests of that build passed on both systems: 316 of 316 checks each. `e2fsck -fn` found no errors in 45 of the 46 images; the other one is damaged on purpose, for the test of another fix.

`main` without this change was not run with this test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
