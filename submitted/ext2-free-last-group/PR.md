Removing a file on an ext2, ext3 or ext4 volume could leave a whole block group marked as used. After that, the volume could only be mounted read-only until `e2fsck` repaired it.

## What is wrong

`BlockAllocator::Free()` frees a range that spans more than one block group group by group. If the range ended with the last block of a group, the length for this group was calculated as 0. Its blocks stayed marked as used, but were added to the free blocks of the volume.

An extent has up to 32768 blocks, which is one block group with 4 KB blocks. So with extents, this needs a volume with 1 KB or 2 KB blocks.

## What changes

The length is calculated correctly. There is no cost.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test removes a file of 20192 blocks on a volume with 1 KB blocks, made with `mke2fs -d`. It is one extent that ends with the last block of group 2. Then the volume is mounted again.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Volume after the next mount | read-only | writable | writable |
| `e2fsck -fn` | blocks 16385-24576 marked as used, free blocks count wrong | no errors | no errors |

`main` without this change (7be645aa65, x86_64) was tested, too, with the same result as hrev60072+4281.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

