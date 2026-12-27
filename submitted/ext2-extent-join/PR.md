Appending to a file that ends in a hole could panic the kernel on an ext4 volume. The new blocks were added at the wrong place in the file.

## What is wrong

`ExtentStream::Enlarge()` joins new blocks with the last extent if they follow it on the disk. It did not check if they also follow it in the file. If there is a hole between them, the new blocks ended up at the start of the hole. The place where the data was to be written had no blocks then, and the kernel panicked with "sparse write attempt" when the data was written back.

Linux makes files that end in a hole, with `truncate -s` for example. The free space after the last block of the file also has to be the largest free range, as the allocator uses this one.

## What changes

The extents are only joined if they are adjacent in the file, too. Otherwise a new extent is added, as for blocks that are not adjacent on the disk. This is one more comparison for each allocation.

If such a file ends inside of a block, appending to it still panics with this change alone. #2344 refuses the write then.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The test appends 4 KB to each of 20 files that have one block of data and end in a hole. The data block of one of them is right before the largest free range. Then it mounts the volume again and compares the files.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Append to 20 files | panic: sparse write attempt | 20 of 20 right | 20 of 20 right |

`main` without this change was not run with this test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

