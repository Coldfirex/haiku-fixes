On ext2, ext3 and ext4 volumes, a symbolic link whose target is exactly 60 bytes long could not be read or followed.

## What is wrong

The target of a link is stored in the inode if it is shorter than 60 bytes, otherwise in a data block. `ext2_read_link()` took a target of exactly 60 bytes from the inode as well. It returned the block map (ext2, ext3) or the extent tree (ext4) instead of the path.

## What changes

`>` becomes `>=`. The other places in the driver already use this limit. There is no cost for other links; a link with 60 bytes is now read through the file cache, like longer ones.

## Revert plan

Revert the commit. It changes nothing on the disk.

## How this was tested

Change class: file system, read path. It was tested in VMs only so far, on file system images; a stress run and a run on real hardware are still open.

The tested build had this change and 18 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The images were made on Linux, with links of 59, 60 and 61 bytes. The test reads each link, and reads a file through it.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| ext2, ext4: links with 59 and 61 bytes | right | right | right |
| ext2, ext4: link with 60 bytes | wrong text, the file cannot be opened | right | right |

All other tests of that build passed on both systems: 316 of 316 checks each. `e2fsck -fn` found no errors in 45 of the 46 images; the other one is damaged on purpose, for the test of another fix.

`main` without this change was not run with this test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
