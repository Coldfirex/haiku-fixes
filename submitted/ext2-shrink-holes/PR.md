Shortening a file with a hole on an ext4 volume could remove blocks that the file should keep, without an error. Removing such a file never ended, and blocked the volume.

Needs #2337, #2340 and #2344 first.

This is a draft until these are merged.

## What is wrong

`ExtentStream::Shrink()` counted the blocks it removed, and compared this with the size of the file. It did not look at the position of the extents. With a hole, the file has fewer blocks than its size says:

- If the file is shortened, too many blocks are removed at its end.
- If the file is removed, all extents are gone before the count is reached. The loop then never ends, with the transaction still open.

The same happens with extents that were stored with a length of 0, see #2337.

## What changes

- The logical position of each extent decides what is removed, and only blocks that were really freed are counted.
- Extents with a length of 0 are dropped, but their blocks are not freed. This is logged, and `e2fsck` can free them. If the file should keep a part of such an extent, an error is returned and the extent is kept: it is the only record of where the data is, and `e2fsck` would remove it.

A file can end in a hole after this. Appending to such a file needs #2340 and #2344.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| 20 files with 10 blocks, a hole of 2, and 18 blocks, shortened to 5 blocks: right files after the next mount | 0 of 20 | 20 of 20 | 20 of 20 |
| Remove a file with a hole | does not end | removed | removed |
| Shorten a file to a size before an extent with a length of 0 | does not end | right, 5 of 5 blocks left | right, 5 of 5 blocks left |
| Shorten a file to a size inside such an extent | size changed, no error (`main` already returns an error here since a5d5642a6c0, by reading) | error, extent kept | error, extent kept |

`main` without this change (7be645aa65, x86_64) was tested with the first case, too: 0 of 20 files were right.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

