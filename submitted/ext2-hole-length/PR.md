Parts of a fragmented file with holes on an ext4 volume could be read as zeros, though the data is on the disk. No error was returned, so a copy of such a file is damaged, too. Linux makes such files: disk images and partly loaded downloads, for example.

## What is wrong

`ExtentStream::FindBlock()` returns the length of a hole together with it. The file map keeps this length, and does not ask again for the blocks in it. The length was wrong in two cases:

- The extents of a file with many of them are in several blocks of a tree. For a hole after the last extent of such a block, the rest of the file was returned. This is only right for the last one of these blocks. With 4 KB blocks, one has up to 340 extents.
- For more than 7 extents in a block, a binary search is used. It never checked if the first extent already starts after the offset. The length of a hole at the start of the file then went up to the second extent, and the data of the first one was missing.

## What changes

- The start of the next block of the tree is used as the end of the hole.
- The first extent is checked, too.

There is one more comparison for each level of the tree, and one after the search. No speed was measured.

Copies that were made with the bug are not repaired. The files on the ext4 volume are fine.

Merge #2334 before this or together with it: without it, changing a file overwrites its generation number on volumes with metadata checksums (`metadata_csum`). The checksums of extent blocks depend on that number, so a file that has such blocks cannot be read after the next mount.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, also used for writing). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

The first file has 1000 blocks of data with a hole after each, in three blocks of the extent tree. The second one starts with a hole and has 20 extents. Both were made with `mke2fs -d` on a volume with 4 KB blocks. One block of the first file is overwritten, and 8 KB are appended to it. Then the volume is mounted again and compared.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| Right data blocks, first file | 339 of 1000 | 1000 of 1000 | 1000 of 1000 |
| Right data blocks, second file | 19 of 20 (the first one was wrong) | 20 of 20 | 20 of 20 |
| Overwrite a block of the first file | panic: sparse write attempt | right after the next mount | right after the next mount |

`e2fsck -fn` found no errors in the image after this.

`main` without this change was not run with this test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

