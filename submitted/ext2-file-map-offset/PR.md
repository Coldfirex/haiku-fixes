Data that was appended to a file on an ext2, ext3 or ext4 volume could end up in the wrong place, and overwrite good data of the same file. No error was returned.

## What is wrong

`ext2_get_file_map()` returned the position of the start of the block, even if it was asked for an offset in the middle of one. The file map asks for such an offset after a file was truncated to a size that is no multiple of the block size, if it had cached the blocks behind that size before.

Data that is appended then goes to the start of the block. It replaces what was there, and is missing at its own place. As long as the file is in the file cache, it still looks right.

## What changes

The offset inside of the first block is added to the position, and taken off the length. This is a port of airos-works/haiku f93b28676f by jmgasper. There is no measurable cost to expect: two more integer operations per extent.

Files that were damaged before are not repaired.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test writes 8192 bytes to each of 20 files, reads them, truncates each file to a different size inside of the second block, and appends 1000 bytes. Every fifth file is synced before it is read. Then it compares the files, mounts the volume again, and compares them again. The volume is ext4 with 4 KB blocks.

| Right files | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Before the volume is mounted again | 20 of 20 | 20 of 20 | 20 of 20 |
| After | 16 of 20 | 20 of 20 | 20 of 20 |

`e2fsck -fn` found no errors in the images after this.

`main` without this change (7be645aa65, x86_64) was tested, too: 16 of 20 files were right after the next mount.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

