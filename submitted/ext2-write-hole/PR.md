Writing into a hole of a file on an ext2, ext3 or ext4 volume could panic the kernel. Such a write is refused now on ext4 with `B_NOT_SUPPORTED`.

Needs #2337, #2338, #2339 and #2340 first. This is a draft until they are merged: without #2337, the data of a very long extent would be taken for a hole and dropped.

## What is wrong

The driver never allocates blocks for the existing part of a file. If there is a hole, which Linux makes for example, the data went into the file cache. When the page was written back, the kernel panicked with "sparse write attempt".

## What changes

- `write()` into a hole returns an error, and so does growing a file with `ftruncate()` if its last block is in a hole. The blocks around the hole can be written.
- Pages that were changed through a mapping cannot be refused this way. These changes are dropped with one message in the syslog until the next `fsync()`, and the next `fsync()` of the file returns an error. If the file system returned an error for the page itself, it would stay modified, be tried forever, and could finally block the writes to other files on the device.
- Swap, and volumes in a mounted image file, get the error directly.
- If the device writes less than asked for, an error is returned.

Allocating blocks for holes would be better, but is a much larger change.

## Limits

- Only files on ext4 volumes were tested.
- On volumes with 1 KB or 2 KB blocks, a write next to a hole is refused, too, if both are in the same 4 KB page. Changes through a mapping in such a page can be reported as lost though they were saved.
- `msync()` does not return the error. If the file was closed and is not in memory anymore, a later `fsync()` does not, either.

Each write to an existing part of a file looks up its range in the file map first. The speed of this was not measured.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run. No test made a device write less than asked for; that part was only checked by reading.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| `write()` into a hole | panic | refused | refused |
| Change a hole and the block after it through a mapping | panic | block saved, `fsync()` returns an error once | block saved, `fsync()` returns an error once |
| Grow a file that ends in a hole | not run | refused, size unchanged | refused, size unchanged |
| `O_NOCACHE` write into a hole | not run | refused | refused |
| Write a file on a volume in a mounted image file with holes | panic | the changes in holes are not saved; both volumes can be used and unmounted | the changes in holes are not saved; both volumes can be used and unmounted |

The table is from the version before the last push. Since then, the syslog message is only written for the first loss. That version passed the same tests, in a build with 18 other ext2 fixes (316 of 316 checks on each system). `main` without this change was not run with these tests.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm


